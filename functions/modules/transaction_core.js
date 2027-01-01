// functions/modules/transaction_core.js

const admin = require('firebase-admin');
if (admin.apps.length === 0) admin.initializeApp();

const db = admin.firestore();
const FieldValue = admin.firestore.FieldValue;

/**
 * CORE LEDGER UNIQUE (TOUS LES PAIEMENTS PASSENT ICI)
 */
exports.finalizeTransactionCore = async ({
    userId,
    factureId,
    amount,
    type, // ACHAT_MANUEL | ACHAT_CASH | ACHAT_MAXICASH | ACHAT_WALLET
    propertyId,
    isHybrid = false,
    metadata = {}
}) => {
    const factureRef = db.collection('factures').doc(factureId);
    const isValidProperty = Boolean(propertyId && propertyId !== 'SERVICE');
    const propertyRef = isValidProperty
        ? db.collection('proprietes').doc(propertyId)
        : null;

    const walletRef = db.collection('wallets').doc(userId);

    await db.runTransaction(async (t) => {
        // =====================================================
        // 1. PHASE DE LECTURE (TOUT DOIT ÊTRE ICI EN PREMIER)
        // =====================================================

        const factureDoc = await t.get(factureRef);
        if (!factureDoc.exists) {
            throw new Error("Facture introuvable.");
        }

        const factureData = factureDoc.data();
        if (factureData.paymentStatus === 'success') {
            throw new Error("Cette facture a déjà été validée et payée.");
        }

        let pendingPaymentRef = null;
        let pendingData = null;

        if (isValidProperty) {
            const pendingQuery = db.collection('pending_payments')
                .where('serviceId', '==', propertyId)
                .where('userId', '==', userId)
                .where('status', '==', 'awaiting_gateway')
                .limit(1);

            const pendingSnap = await t.get(pendingQuery);
            if (!pendingSnap.empty) {
                pendingPaymentRef = pendingSnap.docs[0].ref;
                pendingData = pendingSnap.docs[0].data();
            }
        }

        const walletDoc = await t.get(walletRef);

        // =====================================================
        // 2. PHASE D'ÉCRITURE (TOUT DOIT ÊTRE APRÈS)
        // =====================================================

        const d = metadata.walletDebits || (pendingData ? (pendingData.walletDebits || {
            dBalance: pendingData.fromWallet || pendingData.dBalance || 0,
            dBonus: pendingData.fromBonus || pendingData.dBonus || 0,
            dCashback: pendingData.fromCashback || pendingData.dCashback || 0,
            dCommission: pendingData.fromCommission || pendingData.dCommission || 0
        }) : null);

        const cleanBalance = d ? Number(Number(d.dBalance || 0).toFixed(2)) : 0;
        const cleanBonus = d ? Number(Number(d.dBonus || 0).toFixed(2)) : 0;
        const cleanCashback = d ? Number(Number(d.dCashback || 0).toFixed(2)) : 0;
        const cleanCommission = d ? Number(Number(d.dCommission || 0).toFixed(2)) : 0;

        // 1. FACTURE (statuts + ventilation wallet pour traçabilité/remboursement)
        const factureUpdate = {
            paymentStatus: 'success',
            etapeDossier: 'paye',
            datePaiement: FieldValue.serverTimestamp(),
            methodePaiementFinale: type
        };
        if (d) {
            factureUpdate.fromWallet = cleanBalance;
            factureUpdate.fromBonus = cleanBonus;
            factureUpdate.fromCashback = cleanCashback;
            factureUpdate.fromCommission = cleanCommission;
        }
        t.update(factureRef, factureUpdate);

        // 2. PROPRIETE
        if (propertyRef) {
            t.update(propertyRef, {
                status: 'reserved',
                reservedAt: FieldValue.serverTimestamp()
            });
        }

        // 3. WALLET (DÉBIT SÉCURISÉ & MISE À JOUR DU RELIQUAT / ANTI-FRAUDE)
        if (d && (cleanBalance > 0 || cleanBonus > 0 || cleanCashback > 0 || cleanCommission > 0 || d.reliquatRemboursement !== undefined)) {
            const walletUpdatePayload = {
                balance: FieldValue.increment(-cleanBalance),
                bonusBalance: FieldValue.increment(-cleanBonus),
                cashback_balance: FieldValue.increment(-cleanCashback),
                commission_balance: FieldValue.increment(-cleanCommission),
                last_update: FieldValue.serverTimestamp()
            };

            if (d.reliquatRemboursement !== undefined) {
                walletUpdatePayload.reliquatRemboursement = Number(Number(d.reliquatRemboursement).toFixed(2));
            }
            if (d.hasReinvested !== undefined) {
                walletUpdatePayload.hasReinvested = Boolean(d.hasReinvested);
            }

            if (!walletDoc.exists) {
                t.set(walletRef, {
                    balance: -cleanBalance,
                    bonusBalance: -cleanBonus,
                    cashback_balance: -cleanCashback,
                    commission_balance: -cleanCommission,
                    reliquatRemboursement: d.reliquatRemboursement !== undefined
                        ? Number(Number(d.reliquatRemboursement).toFixed(2))
                        : 0.0,
                    hasReinvested: d.hasReinvested !== undefined ? Boolean(d.hasReinvested) : false,
                    createdAt: FieldValue.serverTimestamp(),
                    last_update: FieldValue.serverTimestamp()
                });
            } else {
                t.update(walletRef, walletUpdatePayload);
            }
        }

        // 4. SYNCHRONISATION PENDING PAYMENT
        if (pendingPaymentRef) {
            t.update(pendingPaymentRef, {
                status: 'completed',
                processedAt: FieldValue.serverTimestamp(),
                factureReference: factureId
            });
        }

        // 5. LEDGER TRANSACTION UNIQUE
        const txRef = db.collection('transactions').doc();
        t.set(txRef, {
            userId,
            factureId,
            propertyId: isValidProperty ? propertyId : null,
            amount: Number(amount) || 0,
            type,
            isPositive: false,
            method: metadata.source || type,
            metadata,
            createdAt: FieldValue.serverTimestamp()
        });
    });

    return true;
};