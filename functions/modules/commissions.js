const { admin, db, getFieldValue } = require('./admin');
const region = 'europe-west1';
const { onDocumentUpdated } = require('firebase-functions/v2/firestore');

function extractReferrerId(data) {
    if (!data || typeof data !== 'object') return '';
    return String(
        data.referral?.referrerId ||
        data.referrerId ||
        data.referrer_id ||
        data.referral?.id ||
        ''
    ).trim();
}

async function logCommissionBlock(reason, payload) {
    try {
        await db.collection('audit_commissions').add({
            type: 'ANTI_FRAUDE_CLOTURE',
            statut: 'bloque',
            motif: reason,
            date: getFieldValue().serverTimestamp(),
            ...payload
        });
    } catch (e) {
        console.error('⚠️ Erreur log anti-fraude commissions:', e);
    }
}

async function isCycleC2C(referrerId, filleulId) {
    if (!referrerId || referrerId.startsWith('PART-')) return false;
    const parrainDoc = await db.collection('utilisateurs').doc(referrerId).get();
    if (!parrainDoc.exists) return false;
    const parrainReferrerId = extractReferrerId(parrainDoc.data());
    return Boolean(parrainReferrerId && parrainReferrerId === filleulId);
}

/**
 * TRIGGER PARRAINAGE & RECOMPENSES COMMISSION
 * - Cas 1 (Locataire) : basé sur la base nette (totalNetUSD - commissionBailleur)
 * - Cas 2 (Bailleur)  : basé sur commissionBailleur
 * - Limité strictement à la 1re facture clôturée et validée pour chaque rôle
 *   via des marqueurs persistants sur le profil utilisateur (utilisateurs/{uid}).
 */
exports.onFactureClotureeReward = onDocumentUpdated({
    document: 'factures/{factureId}',
    region: region
}, async (event) => {
    const newData = event.data.after.data();
    const oldData = event.data.before.data();

    const estCloture = newData.etapeDossier === 'cloture' && oldData.etapeDossier !== 'cloture';
    const estValide = newData.confirmationLocataire === 'valide';

    if (!estCloture || !estValide) return;

    const locataireId = newData.clientId || newData.userId || newData.locataireId;
    const bailleurId = newData.bailleurId || newData.proprietaireId || newData.ownerId || newData.landlordId;
    const factureIdClair = newData.id || event.params.factureId;

    // Rien à faire si les deux verrous facture sont déjà posés
    if (newData.bonusApplied && newData.bonusBailleurApplied) return;

    try {
        // 1. Récupération de la configuration globale
        const configDoc = await db.collection('settings').doc('app_config').get();
        const configData = configDoc.exists ? configDoc.data() : {};
        const refConfig = configData.referral_config || {};

        if (refConfig.is_active === false) {
            console.log("⚠️ Programme de parrainage désactivé dans app_config.");
            return;
        }

        // Taux en pourcentage
        const referrerRate = refConfig.referrer_rate ?? refConfig.referrer_reward ?? 0.0;
        const refereeRate = refConfig.referee_rate ?? refConfig.referee_reward ?? 0.0;

        // Assiette locataire : Base Nette = totalNetUSD - commissionBailleur
        const totalNet = Number(newData.totalNetUSD) || 0;
        const comBailleur = Number(newData.commissionBailleur) || 0;
        const baseNetteLocataire = Math.max(0, totalNet - comBailleur);
        const assietteLocataire = baseNetteLocataire > 0
            ? baseNetteLocataire
            : (Number(newData.commissionUSD) || Number(newData.fraisService) || 0.0);

        // Assiette bailleur : directement commissionBailleur
        const assietteBailleur = Math.max(0, comBailleur);

        const batch = db.batch();
        let hasUpdates = false;
        const factureUpdates = {};

        // ====================================================================
        // CAS 1 : PARRAINAGE LOCATAIRE (A a parrainé B locataire)
        // ====================================================================
        if (locataireId && !newData.bonusApplied) {
            const locataireRef = db.collection('utilisateurs').doc(locataireId);
            const locataireDoc = await locataireRef.get();
            const locataireData = locataireDoc.exists ? locataireDoc.data() : {};

            const referrerId = extractReferrerId(locataireData);
            const dejaRecompenseLocataire = locataireData.referral?.locataireRewardPaid === true;

            if (referrerId && referrerId === locataireId) {
                await logCommissionBlock('self_referral_locataire', {
                    facture_id: factureIdClair,
                    user_id: locataireId,
                    referrer_id: referrerId
                });
            } else if (referrerId && !dejaRecompenseLocataire && assietteLocataire > 0) {
                const cycleDetected = await isCycleC2C(referrerId, locataireId);
                if (cycleDetected) {
                    await logCommissionBlock('cycle_detected_locataire', {
                        facture_id: factureIdClair,
                        user_id: locataireId,
                        referrer_id: referrerId
                    });
                } else {
                    const bonusParrain = (assietteLocataire * referrerRate) / 100;
                    const bonusFilleul = (assietteLocataire * refereeRate) / 100;

                    // A. Traitement du Parrain du locataire
                    if (bonusParrain > 0) {
                        const parrainWalletRef = db.collection('wallets').doc(referrerId);

                        batch.set(parrainWalletRef, {
                            'commission_balance': admin.firestore.FieldValue.increment(bonusParrain),
                            'last_update': getFieldValue().serverTimestamp()
                        }, { merge: true });

                        batch.set(parrainWalletRef.collection('operations').doc(), {
                            amount: bonusParrain,
                            type: "PARRAINAGE_REWARD",
                            roleFilleul: "locataire",
                            factureId: factureIdClair,
                            filleulId: locataireId,
                            assietteCalcul: assietteLocataire,
                            timestamp: getFieldValue().serverTimestamp()
                        });

                        batch.set(db.collection('transactions').doc(), {
                            walletId: referrerId,
                            userId: referrerId,
                            participants: [referrerId, locataireId],
                            title: "Bonus Parrainage (Locataire)",
                            amount: bonusParrain,
                            isPositive: true,
                            type: "depot",
                            status: "success",
                            referenceFacture: factureIdClair,
                            date: getFieldValue().serverTimestamp(),
                            description: `Gain de parrainage suite à la première réservation validée par le filleul locataire`
                        });
                        hasUpdates = true;
                    }

                    // B. Traitement du Filleul locataire
                    if (bonusFilleul > 0) {
                        const filleulWalletRef = db.collection('wallets').doc(locataireId);

                        batch.set(filleulWalletRef, {
                            'commission_balance': admin.firestore.FieldValue.increment(bonusFilleul),
                            'last_update': getFieldValue().serverTimestamp()
                        }, { merge: true });

                        batch.set(filleulWalletRef.collection('operations').doc(), {
                            amount: bonusFilleul,
                            type: "PARRAINAGE_BONUS_FILLEUL",
                            roleFilleul: "locataire",
                            factureId: factureIdClair,
                            parrainId: referrerId,
                            assietteCalcul: assietteLocataire,
                            timestamp: getFieldValue().serverTimestamp()
                        });

                        batch.set(db.collection('transactions').doc(), {
                            walletId: locataireId,
                            userId: locataireId,
                            participants: [locataireId, referrerId],
                            title: "Bonus d'Invitation",
                            amount: bonusFilleul,
                            isPositive: true,
                            type: "depot",
                            status: "success",
                            referenceFacture: factureIdClair,
                            date: getFieldValue().serverTimestamp(),
                            description: `Bonus de bienvenue suite à votre première réservation parrainée`
                        });
                        hasUpdates = true;
                    }

                    if (bonusParrain > 0 || bonusFilleul > 0) {
                        // Marqueur persistant : empêche un second paiement sur une future réservation du même locataire
                        batch.set(locataireRef, {
                            referral: {
                                locataireRewardPaid: true,
                                locataireRewardPaidAt: getFieldValue().serverTimestamp(),
                                locataireRewardFactureId: factureIdClair
                            }
                        }, { merge: true });

                        factureUpdates.bonusApplied = true;
                        console.log(`✅ [PARRAINAGE LOCATAIRE] Facture ${factureIdClair} : Parrain ${referrerId} (+${bonusParrain.toFixed(2)}$) & Filleul ${locataireId} (+${bonusFilleul.toFixed(2)}$)`);
                    }
                }
            } else if (dejaRecompenseLocataire) {
                console.log(`ℹ️ [PARRAINAGE LOCATAIRE] Déjà versé précédemment pour ${locataireId}, ignoré.`);
            }
        }

        // ====================================================================
        // CAS 2 : PARRAINAGE BAILLEUR (A a parrainé B bailleur)
        // ====================================================================
        if (bailleurId && !newData.bonusBailleurApplied) {
            const bailleurRef = db.collection('utilisateurs').doc(bailleurId);
            const bailleurDoc = await bailleurRef.get();
            const bailleurData = bailleurDoc.exists ? bailleurDoc.data() : {};

            const bailleurReferrerId = extractReferrerId(bailleurData);
            const dejaRecompenseBailleur = bailleurData.referral?.bailleurRewardPaid === true;

            if (bailleurReferrerId && bailleurReferrerId === bailleurId) {
                await logCommissionBlock('self_referral_bailleur', {
                    facture_id: factureIdClair,
                    user_id: bailleurId,
                    referrer_id: bailleurReferrerId
                });
            } else if (bailleurReferrerId && !dejaRecompenseBailleur && assietteBailleur > 0) {
                const cycleDetected = await isCycleC2C(bailleurReferrerId, bailleurId);
                if (cycleDetected) {
                    await logCommissionBlock('cycle_detected_bailleur', {
                        facture_id: factureIdClair,
                        user_id: bailleurId,
                        referrer_id: bailleurReferrerId
                    });
                } else {
                    const bonusParrainBailleur = (assietteBailleur * referrerRate) / 100;
                    const bonusFilleulBailleur = (assietteBailleur * refereeRate) / 100;

                    // A. Traitement du Parrain du bailleur
                    if (bonusParrainBailleur > 0) {
                        const parrainBailleurWalletRef = db.collection('wallets').doc(bailleurReferrerId);

                        batch.set(parrainBailleurWalletRef, {
                            'commission_balance': admin.firestore.FieldValue.increment(bonusParrainBailleur),
                            'last_update': getFieldValue().serverTimestamp()
                        }, { merge: true });

                        batch.set(parrainBailleurWalletRef.collection('operations').doc(), {
                            amount: bonusParrainBailleur,
                            type: "PARRAINAGE_BAILLEUR_REWARD",
                            roleFilleul: "bailleur",
                            factureId: factureIdClair,
                            filleulBailleurId: bailleurId,
                            locataireId: locataireId || null,
                            assietteCalcul: assietteBailleur,
                            timestamp: getFieldValue().serverTimestamp()
                        });

                        batch.set(db.collection('transactions').doc(), {
                            walletId: bailleurReferrerId,
                            userId: bailleurReferrerId,
                            participants: [bailleurReferrerId, bailleurId],
                            title: "Bonus Parrainage (Bailleur)",
                            amount: bonusParrainBailleur,
                            isPositive: true,
                            type: "depot",
                            status: "success",
                            referenceFacture: factureIdClair,
                            date: getFieldValue().serverTimestamp(),
                            description: `Gain de parrainage suite à la première location clôturée du filleul bailleur`
                        });
                        hasUpdates = true;
                    }

                    // B. Traitement du Filleul bailleur
                    if (bonusFilleulBailleur > 0) {
                        const filleulBailleurWalletRef = db.collection('wallets').doc(bailleurId);

                        batch.set(filleulBailleurWalletRef, {
                            'commission_balance': admin.firestore.FieldValue.increment(bonusFilleulBailleur),
                            'last_update': getFieldValue().serverTimestamp()
                        }, { merge: true });

                        batch.set(filleulBailleurWalletRef.collection('operations').doc(), {
                            amount: bonusFilleulBailleur,
                            type: "PARRAINAGE_BONUS_FILLEUL_BAILLEUR",
                            roleFilleul: "bailleur",
                            factureId: factureIdClair,
                            parrainId: bailleurReferrerId,
                            assietteCalcul: assietteBailleur,
                            timestamp: getFieldValue().serverTimestamp()
                        });

                        batch.set(db.collection('transactions').doc(), {
                            walletId: bailleurId,
                            userId: bailleurId,
                            participants: [bailleurId, bailleurReferrerId],
                            title: "Bonus d'Invitation (Bailleur)",
                            amount: bonusFilleulBailleur,
                            isPositive: true,
                            type: "depot",
                            status: "success",
                            referenceFacture: factureIdClair,
                            date: getFieldValue().serverTimestamp(),
                            description: `Bonus de bienvenue suite à la première location clôturée sur votre bien`
                        });
                        hasUpdates = true;
                    }

                    if (bonusParrainBailleur > 0 || bonusFilleulBailleur > 0) {
                        // Marqueur persistant : empêche un second paiement sur une future location du même bailleur
                        batch.set(bailleurRef, {
                            referral: {
                                bailleurRewardPaid: true,
                                bailleurRewardPaidAt: getFieldValue().serverTimestamp(),
                                bailleurRewardFactureId: factureIdClair
                            }
                        }, { merge: true });

                        factureUpdates.bonusBailleurApplied = true;
                        console.log(`✅ [PARRAINAGE BAILLEUR] Facture ${factureIdClair} : Parrain ${bailleurReferrerId} (+${bonusParrainBailleur.toFixed(2)}$) & Filleul ${bailleurId} (+${bonusFilleulBailleur.toFixed(2)}$)`);
                    }
                }
            } else if (dejaRecompenseBailleur) {
                console.log(`ℹ️ [PARRAINAGE BAILLEUR] Déjà versé précédemment pour ${bailleurId}, ignoré.`);
            }
        }

        if (hasUpdates) {
            batch.update(event.data.after.ref, factureUpdates);
            await batch.commit();
        }
    } catch (error) {
        console.error("💥 Erreur bonus clôture:", error);
    }
});