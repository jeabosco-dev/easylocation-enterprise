// functions/modules/manual_payments.js
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const admin = require('firebase-admin');
const { finalizeTransactionCore } = require('./transaction_core');
const { calculateWalletDeduction } = require('./payments_hybrid');

exports.finalizeManualPayment = onCall({ region: 'europe-west1' }, async (request) => {
    if (!request.auth) {
        throw new HttpsError('unauthenticated', 'Not logged in');
    }

    // Sécurité serveur : l'identité de l'administrateur est extraite du jeton d'authentification
    const verifiedAdminId = request.auth.uid;

    const { factureId, userId, amount, propertyId, ok, sourcePaiement, motif } = request.data;
    if (!factureId || !userId) {
        throw new HttpsError('invalid-argument', 'factureId et userId sont requis.');
    }

    const db = admin.firestore();
    const safeAmount = Number(amount) || 0;
    const isValidProperty = Boolean(propertyId && propertyId !== 'SERVICE');

    // ==========================================
    // 1. CAS DU REJET (ok === false)
    // ==========================================
    if (!ok) {
        await db.runTransaction(async (t) => {
            const factureRef = db.collection('factures').doc(factureId);

            // ÉTAPE 1 : TOUTES LES LECTURES EN PREMIER
            const factureSnap = await t.get(factureRef);
            let pendingSnap = null;
            let propSnap = null;

            if (isValidProperty) {
                const propertyRef = db.collection('proprietes').doc(propertyId);
                [propSnap, pendingSnap] = await Promise.all([
                    t.get(propertyRef),
                    t.get(
                        db.collection('pending_payments')
                            .where('serviceId', '==', propertyId)
                            .where('userId', '==', userId)
                            .where('status', '==', 'awaiting_gateway')
                            .limit(1)
                    )
                ]);
            }

            // ÉTAPE 2 : TOUTES LES ÉCRITURES ENSUITE
            if (factureSnap.exists) {
                t.update(factureRef, {
                    paymentStatus: 'failed',
                    etapeDossier: 'rejete',
                    motifRejet: motif || null,
                    agentValidationId: verifiedAdminId,
                    dateActionAdmin: admin.firestore.FieldValue.serverTimestamp(),
                    dateAnnulation: admin.firestore.FieldValue.serverTimestamp()
                });
            }

            if (isValidProperty) {
                if (propSnap && propSnap.exists) {
                    t.update(db.collection('proprietes').doc(propertyId), {
                        status: 'disponible',
                        reservedAt: admin.firestore.FieldValue.delete()
                    });
                }

                if (pendingSnap && !pendingSnap.empty) {
                    t.update(pendingSnap.docs[0].ref, {
                        status: 'cancelled',
                        processedAt: admin.firestore.FieldValue.serverTimestamp()
                    });
                }
            }

            const txRef = db.collection('transactions').doc();
            t.set(txRef, {
                userId,
                factureId,
                propertyId: isValidProperty ? propertyId : null,
                amount: safeAmount,
                type: sourcePaiement === 'MANUEL' ? 'ACHAT_MANUEL_REJECTED' : 'ACHAT_CASH_REJECTED',
                isPositive: false,
                method: sourcePaiement || 'CASH',
                metadata: {
                    adminId: verifiedAdminId,
                    motif: motif || null
                },
                createdAt: admin.firestore.FieldValue.serverTimestamp()
            });
        });

        return { status: 'rejected' };
    }

    // ==========================================
    // 2. CAS DE CONFIRMATION (ok === true)
    // ==========================================
    const [walletDoc, factureDoc] = await Promise.all([
        db.collection('wallets').doc(userId).get(),
        db.collection('factures').doc(factureId).get()
    ]);

    if (!walletDoc.exists) throw new HttpsError('not-found', 'Wallet inexistant');
    if (!factureDoc.exists) throw new HttpsError('not-found', 'Facture inexistante');

    const walletData = walletDoc.data();
    const factureData = factureDoc.data();
    const montantWalletPrevu = Number(factureData.montantWallet || 0);

    let walletDebits = null;
    if (montantWalletPrevu > 0) {
        const baseServiceFees = Number(factureData.partLocataire || 0);
        walletDebits = calculateWalletDeduction(walletData, montantWalletPrevu, 0.25, baseServiceFees);
    }

    // --- CALCUL DU NOUVEAU RELIQUAT ET DU TÉMOIN DE RÉINVESTISSEMENT ---
    const currentReliquat = Number(walletData.reliquatRemboursement || 0);
    const dBal = walletDebits ? Number(walletDebits.dBalance || walletDebits.fromWallet || 0) : 0;

    const nouveauReliquat = Math.max(0, Math.round((currentReliquat - dBal) * 100) / 100);
    const aUtiliseSonRemboursement = dBal > 0;
    const nouveauHasReinvested = aUtiliseSonRemboursement ? true : Boolean(walletData.hasReinvested);

    if (walletDebits) {
        walletDebits.reliquatRemboursement = Number(nouveauReliquat.toFixed(2));
        walletDebits.hasReinvested = Boolean(nouveauHasReinvested);
    } else if (currentReliquat > 0) {
        walletDebits = {
            dBalance: 0,
            dBonus: 0,
            dCashback: 0,
            dCommission: 0,
            reliquatRemboursement: Number(nouveauReliquat.toFixed(2)),
            hasReinvested: Boolean(nouveauHasReinvested)
        };
    }

    const isManuel = sourcePaiement === 'MANUEL';
    const paymentType = isManuel ? 'ACHAT_MANUEL' : 'ACHAT_CASH';
    const finalAmount = safeAmount > 0
        ? safeAmount
        : Number(factureData.totalNetUSD ?? factureData.totalUSD ?? factureData.montantTotal ?? 0);

    await finalizeTransactionCore({
        userId,
        factureId,
        amount: finalAmount,
        type: paymentType,
        methodePaiementFinale: paymentType,
        propertyId: isValidProperty ? propertyId : null,
        isHybrid: false,
        metadata: {
            adminId: verifiedAdminId,
            motif: motif || null,
            source: sourcePaiement || 'CASH',
            walletDebits: walletDebits
        }
    });

    return { status: 'success' };
});