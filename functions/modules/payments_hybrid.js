const admin = require('firebase-admin');
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const crypto = require('crypto');

if (admin.apps.length === 0) { admin.initializeApp(); }

const getDb = () => admin.firestore();
const getFieldValue = () => admin.firestore.FieldValue;
const region = 'europe-west1';

// --- UTILITAIRE DE LECTURE DE LA LIMITE PROMOS (settings/app_config) ---
const getPromoLimitPercentage = async (db) => {
    const fallback = 0.25;
    try {
        const doc = await db.collection('settings').doc('app_config').get();
        if (!doc.exists) return fallback;
        const data = doc.data() || {};

        const raw =
            data.wallet_limits?.promo_limit_percentage ??
            data.wallet_limits?.promo_limit_percent ??
            data.promo_limit_percentage ??
            data.wallet_promo_limit_percent ??
            data.promo_limit_percent;

        if (raw === undefined || raw === null) return fallback;
        const num = parseFloat(raw);
        if (isNaN(num) || num < 0) return fallback;

        // Accepte soit un ratio (0.25) soit un pourcentage (25 -> 0.25)
        return num > 1 ? Math.min(1, num / 100) : Math.min(1, num);
    } catch (e) {
        console.warn('Lecture limite promos impossible, fallback 0.25:', e);
        return fallback;
    }
};

// --- UTILITAIRE DE CALCUL DE DÉBIT WALLET (Aligné sur CalculateurExpertise) ---
exports.calculateWalletDeduction = (walletData, requestedAmount, configLimitPercentage = 0.25, serviceFees = 0) => {
    const balance = parseFloat(walletData.balance) || 0;
    const bonus = (walletData.bonusExpiryDate && new Date() > walletData.bonusExpiryDate.toDate()) ? 0 : (parseFloat(walletData.bonusBalance) || 0);
    const cashback = parseFloat(walletData.cashback_balance) || 0;
    const commission = parseFloat(walletData.commission_balance) || 0;
    const totalPromos = bonus + cashback + commission;

    let restant = parseFloat(requestedAmount || 0);

    // ÉTAPE 1 : Consommation prioritaire et non plafonnée de la Balance principale (Remboursements)
    const dBalance = Math.min(balance, restant);
    restant -= dBalance;

    // ÉTAPE 2 : Consommation des sous-soldes promos en second (Soumis au pourcentage de configuration sur les frais de service)
    let dBonus = 0, dCashback = 0, dCommission = 0;
    if (restant > 0 && totalPromos > 0) {
        const baseLimite = serviceFees > 0 ? serviceFees : requestedAmount;
        const limitePromos = baseLimite * configLimitPercentage;
        let promosDisponibles = Math.min(totalPromos, limitePromos);
        let promosAFaire = Math.min(promosDisponibles, restant);

        // Ventilation interne des promos (Bonus -> Cashback -> Commission)
        dBonus = Math.min(bonus, promosAFaire);
        promosAFaire -= dBonus;

        dCashback = Math.min(cashback, promosAFaire);
        promosAFaire -= dCashback;

        dCommission = Math.min(commission, promosAFaire);
        promosAFaire -= dCommission;

        restant -= (dBonus + dCashback + dCommission);
    }

    return {
        dBalance,
        dBonus,
        dCashback,
        dCommission,
        totalDebited: parseFloat(requestedAmount || 0) - restant
    };
};

// --- FONCTION DE SÉCURITÉ AMÉLIORÉE ---
const checkWalletAccess = async (db, userId) => {
    const userDoc = await db.collection('utilisateurs').doc(userId).get();
    if (!userDoc.exists) throw new HttpsError('not-found', 'Utilisateur introuvable.');

    const walletDoc = await db.collection('wallets').doc(userId).get();
    if (!walletDoc.exists) throw new HttpsError('not-found', 'Portefeuille inexistant.');

    const walletData = walletDoc.data();
    if (walletData.status !== 'active') throw new HttpsError('permission-denied', 'Wallet suspendu.');

    const userData = userDoc.data();
    const roles = userData.roles || [];

    const authorizedRoles = ['locataire', 'bailleur', 'super_admin', 'SUPER_ADMIN', 'operations', 'agent'];
    const isAuthorized = roles.some(r => authorizedRoles.includes(r));

    if (!isAuthorized) {
        throw new HttpsError('permission-denied', 'Votre compte n\'est pas habilité pour des transactions financières.');
    }

    return { walletData, userData };
};

// --- 1. PAIEMENT HYBRIDE ---
exports.initiateHybridPayment = onCall({ region: region }, async (request) => {
    const db = getDb();
    if (!request.auth) throw new HttpsError('unauthenticated', 'Connectez-vous.');
    const userId = request.auth.uid;

    const { walletData: w } = await checkWalletAccess(db, userId);
    const { serviceId, serviceType, walletAmountRequested, totalAmountToPay, montantRemise, serviceFees, metadata } = request.data;

    if (!serviceId) throw new HttpsError('invalid-argument', 'Le serviceId est manquant.');

    let amountTotal = parseFloat(totalAmountToPay || 0);
    if (amountTotal <= 0) {
        const propertyDoc = await db.collection('proprietes').doc(serviceId).get();
        if (!propertyDoc.exists) throw new HttpsError('not-found', 'Propriété introuvable.');
        amountTotal = parseFloat(propertyDoc.data().price || 0);
    }

    const safeMontantRemise = parseFloat(montantRemise || 0);

    // Récupération de la base exacte des frais de service (transmise depuis Flutter ou metadata)
    const baseServiceFees = parseFloat(serviceFees || metadata?.partLocataire || 0);

    // Lecture dynamique de la limite promos configurée côté admin
    const promoLimitPercentage = await getPromoLimitPercentage(db);

    // APPEL DU CALCULATEUR AVEC LA BASE DES FRAIS DE SERVICE POUR LE PLAFOND PROMOS
    const deduction = exports.calculateWalletDeduction(w, parseFloat(walletAmountRequested || amountTotal), promoLimitPercentage, baseServiceFees);

    let reliquatPasserelle = amountTotal - deduction.totalDebited - safeMontantRemise;
    reliquatPasserelle = Math.max(0, Math.round(reliquatPasserelle * 100) / 100);

    const hybridRef = `HYB-${crypto.randomBytes(4).toString('hex').toUpperCase()}`;
    const factureReference = metadata?.factureReference || metadata?.factureId || null;

    await db.collection('pending_payments').doc(hybridRef).set({
        userId,
        serviceId,
        serviceType: serviceType || 'standard',
        factureReference,
        amountTotal,
        montantRemise: safeMontantRemise,
        remiseLocataireUSD: parseFloat(metadata?.remiseLocataireUSD || 0),
        avanceBailleurUSD: parseFloat(metadata?.avanceBailleurUSD || 0),
        fromWallet: deduction.dBalance,
        fromBonus: deduction.dBonus,
        fromCashback: deduction.dCashback,
        fromCommission: deduction.dCommission,
        amountToPayGateway: reliquatPasserelle,
        isHybrid: deduction.totalDebited > 0 || safeMontantRemise > 0,
        status: "awaiting_gateway",
        metadata: metadata || {},
        createdAt: getFieldValue().serverTimestamp()
    });

    return {
        status: reliquatPasserelle <= 0 ? "INTERNAL_PAYMENT_COMPLETED" : "REQUIRES_EXTERNAL_PAYMENT",
        amountToPayGateway: reliquatPasserelle,
        paymentReference: hybridRef
    };
});

// --- 2. PAIEMENT 100% CASH (STANDARD - ALIGNÉ FactureModel) ---
exports.initiateStandardPayment = onCall({ region: region }, async (request) => {
    const db = getDb();
    if (!request.auth) throw new HttpsError('unauthenticated', 'Connectez-vous.');
    const { bienId, refBien, montantTotal, montantWallet } = request.data;
    await checkWalletAccess(db, request.auth.uid);

    const total = parseFloat(montantTotal || 0);
    const walletPart = parseFloat(montantWallet || 0);
    const externePart = Math.max(0, total - walletPart);

    const factureRef = db.collection('factures').doc();
    await db.runTransaction(async (t) => {
        t.set(factureRef, {
            id: factureRef.id,
            clientId: request.auth.uid,
            propertyId: bienId,
            refMaison: refBien || '',
            methodePaiement: 'cash',
            paymentStatus: 'pending',
            etapeDossier: 'nouveau',
            totalUSD: total,
            totalNetUSD: total,
            montantExterne: externePart,
            montantWallet: walletPart,
            dateCreation: getFieldValue().serverTimestamp()
        });

        if (bienId && bienId !== 'SERVICE') {
            const propRef = db.collection('proprietes').doc(bienId);
            const propSnap = await t.get(propRef);
            if (propSnap.exists) {
                t.update(propRef, {
                    status: 'en_attente_cash',
                    updatedAt: getFieldValue().serverTimestamp()
                });
            }
        }
    });
    return { factureId: factureRef.id };
});

// --- 3. TRANSFERT P2P SÉCURISÉ ---
exports.transferCredits = onCall({ region: region }, async (request) => {
    const db = getDb();
    if (!request.auth) throw new HttpsError('unauthenticated', 'Vous devez être connecté.');
    const senderUid = request.auth.uid;
    const { receiverPhone, amount } = request.data;

    const transferAmount = parseFloat(amount);
    if (isNaN(transferAmount) || transferAmount <= 0) {
        throw new HttpsError('invalid-argument', 'Montant invalide.');
    }

    const senderAuth = await checkWalletAccess(db, senderUid);
    const senderName = senderAuth.userData.displayName || senderAuth.userData.nom || "Expéditeur";

    return await db.runTransaction(async (transaction) => {
        const indexRef = db.collection('phone_index').doc(receiverPhone);
        const indexSnap = await transaction.get(indexRef);
        if (!indexSnap.exists) throw new HttpsError('not-found', 'Destinataire introuvable.');

        const receiverUid = indexSnap.data().uid;
        if (senderUid === receiverUid) throw new HttpsError('invalid-argument', 'Impossible de transférer vers soi-même.');

        const receiverUserDoc = await transaction.get(db.collection('utilisateurs').doc(receiverUid));
        const receiverData = receiverUserDoc.exists ? receiverUserDoc.data() : {};
        const receiverName = receiverData.displayName || receiverData.nom || "Destinataire";

        const senderWalletRef = db.collection('wallets').doc(senderUid);
        const senderSnap = await transaction.get(senderWalletRef);
        const receiverWalletRef = db.collection('wallets').doc(receiverUid);
        await transaction.get(receiverWalletRef);

        const walletData = senderSnap.data() || {};
        const deduction = exports.calculateWalletDeduction(walletData, transferAmount);

        if (deduction.totalDebited < transferAmount) throw new HttpsError('failed-precondition', 'Solde insuffisant.');

        transaction.update(senderWalletRef, {
            balance: getFieldValue().increment(-deduction.dBalance),
            bonusBalance: getFieldValue().increment(-deduction.dBonus),
            cashback_balance: getFieldValue().increment(-deduction.dCashback),
            commission_balance: getFieldValue().increment(-deduction.dCommission),
            last_update: getFieldValue().serverTimestamp()
        });

        transaction.set(receiverWalletRef, {
            balance: getFieldValue().increment(deduction.dBalance),
            bonusBalance: getFieldValue().increment(deduction.dBonus),
            cashback_balance: getFieldValue().increment(deduction.dCashback),
            commission_balance: getFieldValue().increment(deduction.dCommission),
            last_update: getFieldValue().serverTimestamp()
        }, { merge: true });

        const participants = [senderUid, receiverUid];

        const txSenderRef = db.collection('transactions').doc();
        transaction.set(txSenderRef, {
            walletId: senderUid, userId: senderUid, title: "Transfert P2P", amount: transferAmount,
            isPositive: false, type: 'p2p_transfer', date: getFieldValue().serverTimestamp(),
            senderId: senderUid, senderName: senderName,
            receiverId: receiverUid, receiverName: receiverName,
            participants: participants
        });

        const txReceiverRef = db.collection('transactions').doc();
        transaction.set(txReceiverRef, {
            walletId: receiverUid, userId: receiverUid, title: "Transfert P2P", amount: transferAmount,
            isPositive: true, type: 'p2p_transfer', date: getFieldValue().serverTimestamp(),
            senderId: senderUid, senderName: senderName,
            receiverId: receiverUid, receiverName: receiverName,
            participants: participants
        });

        return { success: true, message: "Transfert effectué avec succès." };
    });
});

// --- 4. FINALISATION & REMBOURSEMENT ---
exports.finalizeHybridTransaction = async (transactionId) => {
    const db = getDb();
    const pendingRef = db.collection('pending_payments').doc(transactionId);
    try {
        return await db.runTransaction(async (transaction) => {
            const doc = await transaction.get(pendingRef);
            if (!doc.exists || doc.data().status !== 'awaiting_gateway') return false;
            const data = doc.data();

            // --- GESTION DU RELIQUAT ET DU TÉMOIN DE SÉCURITÉ LORS D'UN RÉINVESTISSEMENT ---
            const walletRef = db.collection('wallets').doc(data.userId);
            const walletDoc = await transaction.get(walletRef);
            const currentWalletData = walletDoc.exists ? walletDoc.data() : {};
            const currentReliquat = parseFloat(currentWalletData.reliquatRemboursement || 0);

            // Le reliquat diminue de la même valeur que la balance principale débitée (planché à 0)
            const nouveauReliquat = Math.max(0, currentReliquat - parseFloat(data.fromWallet || 0));

            // 🛡️ Si la balance principale a participé à ce paiement, on valide officiellement le réinvestissement !
            const aUtiliseSonRemboursement = parseFloat(data.fromWallet || 0) > 0;
            const nouveauHasReinvested = aUtiliseSonRemboursement ? true : (currentWalletData.hasReinvested || false);

            transaction.update(walletRef, {
                balance: getFieldValue().increment(-data.fromWallet),
                reliquatRemboursement: nouveauReliquat, // 👈 Mise à jour du reliquat après réinvestissement
                hasReinvested: nouveauHasReinvested, // 🛡️ 👈 Activation du témoin de réinvestissement anti-fraude
                bonusBalance: getFieldValue().increment(-data.fromBonus),
                cashback_balance: getFieldValue().increment(-data.fromCashback),
                commission_balance: getFieldValue().increment(-data.fromCommission),
                last_update: getFieldValue().serverTimestamp()
            });
            transaction.update(pendingRef, { status: "completed", completedAt: getFieldValue().serverTimestamp() });

            if (data.factureReference) {
                const factureRef = db.collection('factures').doc(data.factureReference);
                transaction.update(factureRef, {
                    fromWallet: data.fromWallet || 0,
                    fromBonus: data.fromBonus || 0,
                    fromCashback: data.fromCashback || 0,
                    fromCommission: data.fromCommission || 0
                });
            }

            const txRef = db.collection('transactions').doc();
            transaction.set(txRef, {
                walletId: data.userId,
                userId: data.userId,
                participants: [data.userId],
                title: data.isHybrid ? "Achat Hybride" : "Achat Externe",
                amount: data.amountToPayGateway ?? data.amountTotal,
                amountGateway: data.amountToPayGateway,
                amountWallet: (data.fromWallet || 0) + (data.fromBonus || 0) + (data.fromCashback || 0) + (data.fromCommission || 0),
                amountTotal: data.amountTotal,
                isPositive: false,
                type: data.isHybrid ? "ACHAT_HYBRIDE" : "ACHAT_EXTERNE",
                serviceId: data.serviceId,
                date: getFieldValue().serverTimestamp()
            });

            if (data.serviceType && data.serviceType.toUpperCase().includes('VIP')) {
                const expiryDate = new Date();
                expiryDate.setDate(expiryDate.getDate() + 30);
                transaction.update(db.collection('utilisateurs').doc(data.userId), {
                    "statusVIP": "active",
                    "dateExpirationVIP": admin.firestore.Timestamp.fromDate(expiryDate)
                });
            }
            return true;
        });
    } catch (error) { console.error(error); return false; }
};

exports.annulerReservationEtRembourser = onCall({ region: region }, async (request) => {
    const transactionId = request.data?.transactionId;

    if (!transactionId) {
        throw new HttpsError('invalid-argument', 'transactionId manquant.');
    }

    const db = getDb();
    const factureRef = db.collection('factures').doc(transactionId);

    return await db.runTransaction(async (t) => {
        const factureSnap = await t.get(factureRef);
        if (!factureSnap.exists) throw new HttpsError('not-found', 'Facture non trouvée.');

        const facture = factureSnap.data();

        if (facture.remboursementEffectue === true) {
            throw new HttpsError(
                "failed-precondition",
                "Déjà remboursé."
            );
        }

        const userId = facture.clientId;

        let fromWallet = parseFloat(facture.fromWallet || 0);
        let fromBonus = parseFloat(facture.fromBonus || 0);
        let fromCashback = parseFloat(facture.fromCashback || 0);
        let fromCommission = parseFloat(facture.fromCommission || 0);

        const montantExterne = parseFloat(facture.montantExterne || 0);

        const pendingSnap = await t.get(db.collection('pending_payments')
            .where('factureReference', '==', transactionId));

        if (!pendingSnap.empty && fromWallet === 0 && fromBonus === 0 && fromCashback === 0 && fromCommission === 0) {
            const pData = pendingSnap.docs[0].data();
            fromWallet = parseFloat(pData.fromWallet || 0);
            fromBonus = parseFloat(pData.fromBonus || 0);
            fromCashback = parseFloat(pData.fromCashback || 0);
            fromCommission = parseFloat(pData.fromCommission || 0);
        }

        if (fromWallet === 0 && fromBonus === 0 && fromCashback === 0 && fromCommission === 0) {
            fromCommission = parseFloat(facture.montantWallet || 0);
            fromWallet = parseFloat(facture.montantExterne || 0);
        }

        const balanceARembourser = fromWallet + montantExterne;
        const totalRemboursement = balanceARembourser + fromBonus + fromCashback + fromCommission;

        t.update(db.collection('wallets').doc(userId), {
            balance: getFieldValue().increment(balanceARembourser),
            reliquatRemboursement: getFieldValue().increment(balanceARembourser), // 👈 Suivi du reliquat
            hasReinvested: false, // 🛡️ 👈 Réinitialisation du témoin à false lors d'un nouveau remboursement brut
            bonusBalance: getFieldValue().increment(fromBonus),
            cashback_balance: getFieldValue().increment(fromCashback),
            commission_balance: getFieldValue().increment(fromCommission),
            last_update: getFieldValue().serverTimestamp()
        });

        t.update(factureRef, {
            remboursementEffectue: true,
            paymentStatus: 'refunded',
            etapeDossier: 'annule',
            dateRemboursement: getFieldValue().serverTimestamp(),
        });

        if (!pendingSnap.empty) {
            t.update(pendingSnap.docs[0].ref, { status: "refunded" });
        }

        const txRef = db.collection('transactions').doc();
        t.set(txRef, {
            walletId: userId,
            userId: userId,
            participants: [userId],
            title: "Remboursement Annulation",
            amount: totalRemboursement,
            isPositive: true,
            type: "remboursement",
            remboursement: true,
            date: getFieldValue().serverTimestamp()
        });

        return { status: "success" };
    });
});

// --- 5. TRANSFERT DE CRÉDITS DEPUIS UN PARTENAIRE ---
exports.sendCreditsFromPartner = onCall({ region: region }, async (request) => {
    const db = getDb();
    if (!request.auth) throw new HttpsError('unauthenticated', 'Connectez-vous.');

    const { partnerId, receiverPhone, amount } = request.data;
    const transferAmount = parseFloat(amount);

    if (!partnerId || !receiverPhone || isNaN(transferAmount) || transferAmount <= 0) {
        throw new HttpsError('invalid-argument', 'Paramètres manquants ou invalides.');
    }

    const partnerDoc = await db.collection('partenaires').doc(partnerId).get();
    if (!partnerDoc.exists) throw new HttpsError('not-found', 'Partenaire introuvable.');

    return await db.runTransaction(async (transaction) => {
        const indexRef = db.collection('phone_index').doc(receiverPhone);
        const indexSnap = await transaction.get(indexRef);
        if (!indexSnap.exists) throw new HttpsError('not-found', 'Destinataire introuvable.');

        const receiverUid = indexSnap.data().uid;
        const receiverWalletRef = db.collection('wallets').doc(receiverUid);

        transaction.update(receiverWalletRef, {
            balance: getFieldValue().increment(transferAmount),
            last_update: getFieldValue().serverTimestamp()
        });

        const txRef = db.collection('transactions').doc();
        transaction.set(txRef, {
            walletId: receiverUid,
            userId: receiverUid,
            participants: [receiverUid],
            title: "Crédit partenaire reçu",
            amount: transferAmount,
            isPositive: true,
            type: 'partner_credit',
            partnerId: partnerId,
            date: getFieldValue().serverTimestamp()
        });

        return { success: true, message: "Crédits transférés avec succès." };
    });
});