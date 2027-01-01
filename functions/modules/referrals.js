/**
 * MODULE : COMMISSIONS PARTENAIRES B2B (Legacy Contrats)
 * Chemin : functions/modules/referrals.js
 * Description : Gère uniquement les commissions des partenaires B2B inscrits dans 'partenaires/{id}'.
 *               Le parrainage C2C (parrain & filleul) est géré exclusivement par commissions.js (onFactureClotureeReward).
 *               Le cashback de fidélité est géré exclusivement par contracts.js (onFactureValidated).
 */

const { onDocumentUpdated } = require("firebase-functions/v2/firestore");
const admin = require('firebase-admin');

// Initialisation sécurisée
if (admin.apps.length === 0) {
    admin.initializeApp();
}

const db = admin.firestore();
const getFieldValue = () => admin.firestore.FieldValue;

/**
 * TRIGGER : Lorsqu'un contrat passe en statut 'actif'.
 * Traite uniquement les partenaires B2B (collection 'partenaires').
 */
exports.onContractFinalizedRewardPartner = onDocumentUpdated("contrats/{contratId}", async (event) => {
    const newData = event.data.after.data();
    const previousData = event.data.before.data();

    // 1. Déclenchement uniquement si le statut passe à 'actif'
    if (newData.statut === 'actif' && previousData.statut !== 'actif') {
        const locataireId = newData.locataireId;
        const bailleurId = newData.bailleurId;
        const partnerIdLocataire = newData.partnerId; // Partenaire B2B lié au locataire/contrat

        try {
            // Récupération de la configuration globale pour les taux par défaut (%)
            const configDoc = await db.collection('settings').doc('app_config').get();
            const configData = configDoc.exists ? configDoc.data() : {};
            const referralConfig = configData.referral_config || {};

            // Vérification si le programme est actif
            if (referralConfig.is_active !== true) {
                console.log("ℹ️ Le programme de parrainage/partenaires est actuellement suspendu dans la configuration.");
                return;
            }

            // Taux par défaut en décimal (ex: 5.0 -> 0.05)
            const defaultReferrerRate = Number(referralConfig.referrer_rate ?? referralConfig.referrer_reward ?? 5.0) / 100;

            // --- LOGIQUE A : COMMISSION B2B SUR LA PART LOCATAIRE ---
            if (partnerIdLocataire && locataireId) {
                const previousLocContracts = await db.collection('contrats')
                    .where('locataireId', '==', locataireId)
                    .where('statut', 'in', ['actif', 'cloture'])
                    .get();

                if (previousLocContracts.size <= 1) {
                    const assietteLoc = Number(newData.commissionLocataire || 0);
                    await verserCommissionB2B(
                        partnerIdLocataire,
                        assietteLoc,
                        locataireId,
                        event.params.contratId,
                        "ACQUISITION_LOCATAIRE",
                        defaultReferrerRate
                    );
                } else {
                    console.log(`ℹ️ SKIP : Locataire ${locataireId} déjà client.`);
                }
            }

            // --- LOGIQUE B : COMMISSION B2B SUR LA PART BAILLEUR ---
            if (bailleurId) {
                const bailleurDoc = await db.collection('utilisateurs').doc(bailleurId).get();
                const bailleurUserData = bailleurDoc.exists ? bailleurDoc.data() : {};
                const parrainBailleurId =
                    bailleurUserData.referrerId ||
                    bailleurUserData.referrer_id ||
                    (bailleurUserData.referral ? bailleurUserData.referral.referrerId || bailleurUserData.referral.id : null);

                if (parrainBailleurId) {
                    const previousBailleurContracts = await db.collection('contrats')
                        .where('bailleurId', '==', bailleurId)
                        .where('statut', 'in', ['actif', 'cloture'])
                        .get();

                    if (previousBailleurContracts.size <= 1) {
                        const assietteBai = Number(newData.commissionBailleur || 0);
                        await verserCommissionB2B(
                            parrainBailleurId,
                            assietteBai,
                            bailleurId,
                            event.params.contratId,
                            "ACQUISITION_BAILLEUR",
                            defaultReferrerRate
                        );
                    } else {
                        console.log(`ℹ️ SKIP : Bailleur ${bailleurId} déjà actif par le passé.`);
                    }
                }
            }

            // NOTE : La LOGIQUE C (Bonus filleul C2C) a été volontairement retirée.
            // Elle est désormais gérée exclusivement par commissions.js (onFactureClotureeReward)
            // afin d'éviter tout double paiement sur les wallets utilisateurs.

        } catch (error) {
            console.error("❌ ERREUR lors du traitement des commissions partenaires B2B :", error);
        }
    }
});

/**
 * Fonction interne pour traiter le versement B2B (collection 'partenaires') et l'audit.
 */
async function verserCommissionB2B(partnerId, montantAssiette, sourceId, contratId, type, globalRate) {
    const partnerRef = db.collection('partenaires').doc(partnerId);
    const partnerDoc = await partnerRef.get();

    // Si ce n'est pas un partenaire B2B enregistré dans 'partenaires', on ignore
    // (les parrains C2C classiques sont récompensés dans commissions.js)
    if (!partnerDoc.exists || montantAssiette <= 0) return;

    const partnerData = partnerDoc.data();

    // Double verrou de sécurité aligné sur partners.js
    if (partnerData.is_active === false || partnerData.status !== 'active') {
        console.log(`ℹ️ Partenaire ${partnerId} inactif ou suspendu (Status: ${partnerData.status}).`);
        return;
    }

    const rawPartnerRate = partnerData.commission_rate;
    const ratePercentage = (rawPartnerRate !== undefined && rawPartnerRate !== null)
        ? Number(rawPartnerRate) / 100
        : globalRate;

    const commissionFinale = montantAssiette * ratePercentage;

    if (commissionFinale > 0) {
        // 1. Mise à jour atomique du solde du partenaire B2B
        await partnerRef.update({
            solde_commission: getFieldValue().increment(commissionFinale),
            total_conversions: getFieldValue().increment(1),
            last_activity: getFieldValue().serverTimestamp()
        });

        // 2. Création de l'audit pour la comptabilité EasyLocation
        await db.collection('audit_commissions').add({
            partner_id: partnerId,
            contrat_id: contratId,
            source_user_id: sourceId,
            montant_assiette: montantAssiette,
            commission_gagnee: commissionFinale,
            taux_applique: ratePercentage,
            date: getFieldValue().serverTimestamp(),
            type: type,
            statut: "valide"
        });

        console.log(`✅ SUCCESS [${type}] : ${commissionFinale} USD (${ratePercentage * 100}%) versés pour le partenaire B2B ${partnerId}`);
    }
}