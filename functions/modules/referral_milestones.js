// functions/modules/referral_milestones.js

const { onDocumentWritten } = require("firebase-functions/v2/firestore");
const admin = require("firebase-admin");

if (admin.apps.length === 0) {
  admin.initializeApp();
}

const db = admin.firestore();
const FieldValue = admin.firestore.FieldValue;

const DEFAULT_MILESTONE_SIZE = 10;
const DEFAULT_MILESTONE_REWARD_USD = 1.0;

function extractReferrerId(data) {
  if (!data || typeof data !== "object") return "";
  return String(
    data.referrerId ||
      data.referrer_id ||
      data.referral?.referrerId ||
      data.referral?.id ||
      ""
  ).trim();
}

async function logFraudBlock(reason, payload) {
  try {
    await db.collection("audit_commissions").add({
      type: "ANTI_FRAUDE_PALIER",
      statut: "bloque",
      motif: reason,
      date: FieldValue.serverTimestamp(),
      ...payload,
    });
  } catch (e) {
    console.error("⚠️ Erreur écriture log anti-fraude:", e);
  }
}

/**
 * Rémunère par tranche de N filleuls inscrits (C2C et B2B), piloté par settings/app_config.referral_milestones_config.
 * Utilise onDocumentWritten pour capter aussi les comptes créés puis vérifiés (isVerified: true).
 */
exports.onUserReferralMilestone = onDocumentWritten(
  {
    document: "utilisateurs/{userId}",
    region: "europe-west1",
  },
  async (event) => {
    const beforeSnap = event.data?.before;
    const afterSnap = event.data?.after;
    if (!afterSnap || !afterSnap.exists) return;

    const userId = event.params.userId;
    const beforeData = beforeSnap && beforeSnap.exists ? beforeSnap.data() || {} : {};
    const userData = afterSnap.data() || {};

    // Garde-fous de base
    if (userData.isBlocked === true) return;
    if (userData.isVerified !== true) return;

    // Règle 5 : Un seul parrain à vie (on fige le parrain initial s'il existait déjà avant mise à jour)
    const lockedBeforeReferrer = extractReferrerId(beforeData);
    const currentReferrer = extractReferrerId(userData);
    const referrerId = lockedBeforeReferrer || currentReferrer;

    if (!referrerId) return;

    // Règle 1 : Auto-parrainage rejeté
    if (referrerId === userId) {
      await logFraudBlock("self_referral", {
        user_id: userId,
        referrer_id: referrerId,
      });
      return;
    }

    // Lecture de la configuration dynamique des paliers
    const configDoc = await db.collection("settings").doc("app_config").get();
    const milestonesConfig = configDoc.exists
      ? configDoc.data()?.referral_milestones_config || {}
      : {};

    if (milestonesConfig.is_active !== true) return;

    const parsedSize = Number(milestonesConfig.milestone_size);
    const milestoneSize =
      Number.isFinite(parsedSize) && parsedSize > 0
        ? Math.floor(parsedSize)
        : DEFAULT_MILESTONE_SIZE;

    const parsedReward = Number(milestonesConfig.reward_usd);
    const milestoneRewardUsd =
      Number.isFinite(parsedReward) && parsedReward >= 0
        ? parsedReward
        : DEFAULT_MILESTONE_REWARD_USD;

    const isPartner = referrerId.startsWith("PART-");
    const targetRef = isPartner
      ? db.collection("partenaires").doc(referrerId)
      : db.collection("utilisateurs").doc(referrerId);

    const eventLockRef = db.collection("referral_milestone_events").doc(userId);
    const partnerFilleulRef = isPartner
      ? db.collection("partenaires").doc(referrerId).collection("filleuls").doc(userId)
      : null;

    // Règle 4 : Vérification phone_index (téléphone déjà vérifié / déjà inscrit)
    const rawPhone = String(userData.telephone || "").trim();
    let isPhoneAlreadyRegisteredByOther = false;
    if (rawPhone) {
      try {
        const phoneDoc = await db.collection("phone_index").doc(rawPhone).get();
        if (phoneDoc.exists) {
          const pData = phoneDoc.data() || {};
          if (pData.uid && pData.uid !== userId) {
            isPhoneAlreadyRegisteredByOther = true;
          }
          if (pData.referralRewarded === true || pData.alreadyExisted === true) {
            isPhoneAlreadyRegisteredByOther = true;
          }
        }
      } catch (e) {
        console.error("⚠️ Erreur lecture phone_index:", e);
      }
    }

    let fraudLogToWrite = null;

    await db.runTransaction(async (t) => {
      // Règle 3 : Déduplication stricte par filleul (doublon)
      const existingLock = await t.get(eventLockRef);
      if (existingLock.exists) {
        const lockData = existingLock.data() || {};
        if (lockData.referrerId && lockData.referrerId !== referrerId) {
          fraudLogToWrite = {
            reason: "duplicate_referrer_mismatch",
            payload: {
              user_id: userId,
              locked_referrer_id: lockData.referrerId,
              attempted_referrer_id: referrerId,
            },
          };
        }
        return;
      }

      if (partnerFilleulRef) {
        const partnerFilleulSnap = await t.get(partnerFilleulRef);
        if (partnerFilleulSnap.exists) {
          const pfData = partnerFilleulSnap.data() || {};
          if (pfData.countedInMilestone === true) {
            return;
          }
        }
      }

      const targetDoc = await t.get(targetRef);
      if (!targetDoc.exists) return;

      const targetData = targetDoc.data() || {};

      // Règle 2 : Boucle / cycle (A <-> B) pour les parrains C2C
      if (!isPartner) {
        const referrerOfReferrer = extractReferrerId(targetData);
        if (referrerOfReferrer && referrerOfReferrer === userId) {
          fraudLogToWrite = {
            reason: "cycle_detected",
            payload: {
              user_id: userId,
              referrer_id: referrerId,
              referrer_of_referrer: referrerOfReferrer,
            },
          };
          return;
        }
      }

      // Règle 4 : Pas de récompense de parrainage si le numéro existait déjà ailleurs
      if (isPhoneAlreadyRegisteredByOther) {
        fraudLogToWrite = {
          reason: "phone_already_registered",
          payload: {
            user_id: userId,
            referrer_id: referrerId,
            telephone: rawPhone,
          },
        };
        t.set(eventLockRef, {
          filleulId: userId,
          referrerId,
          isPartner,
          milestoneSize,
          counted: false,
          blockedReason: "phone_already_registered",
          countedAt: FieldValue.serverTimestamp(),
        });
        return;
      }

      // Base de comptage : referral_signup_count, ou stats_comptes si déjà présent
      const currentCount = Number(
        targetData.referral_signup_count ?? targetData.stats_comptes ?? 0
      );
      const paidMilestones = Number(targetData.referral_milestone_paid || 0);

      const nextCount = currentCount + 1;
      const reachedMilestones = Math.floor(nextCount / milestoneSize);
      const milestonesToPay = Math.max(0, reachedMilestones - paidMilestones);

      // Verrouiller l'inscription de ce filleul
      t.set(eventLockRef, {
        filleulId: userId,
        referrerId,
        isPartner,
        milestoneSize,
        counted: true,
        countedAt: FieldValue.serverTimestamp(),
      });

      if (partnerFilleulRef) {
        t.set(
          partnerFilleulRef,
          {
            uid: userId,
            countedInMilestone: true,
            countedAt: FieldValue.serverTimestamp(),
          },
          { merge: true }
        );
      }

      const targetUpdates = {
        referral_signup_count: nextCount,
        stats_comptes: FieldValue.increment(1),
        last_activity: FieldValue.serverTimestamp(),
      };

      if (milestonesToPay > 0 && milestoneRewardUsd > 0) {
        const rewardUsd = Number((milestonesToPay * milestoneRewardUsd).toFixed(2));
        targetUpdates.referral_milestone_paid = reachedMilestones;
        targetUpdates.referral_milestone_reward_usd = FieldValue.increment(rewardUsd);

        if (isPartner) {
          targetUpdates.solde_commission = FieldValue.increment(rewardUsd);
        } else {
          const walletRef = db.collection("wallets").doc(referrerId);
          t.set(
            walletRef,
            {
              commission_balance: FieldValue.increment(rewardUsd),
              last_update: FieldValue.serverTimestamp(),
            },
            { merge: true }
          );

          for (let m = paidMilestones + 1; m <= reachedMilestones; m++) {
            const opRef = walletRef.collection("operations").doc(`milestone_${m}`);
            t.set(
              opRef,
              {
                amount: milestoneRewardUsd,
                currency: "USD",
                type: "PALIER_INSCRITS",
                milestone: m,
                milestoneSize,
                threshold: m * milestoneSize,
                triggerUserId: userId,
                timestamp: FieldValue.serverTimestamp(),
              },
              { merge: true }
            );
          }

          // Historique visible dans la collection globale 'transactions'
          const txGlobalRef = db.collection("transactions").doc();
          t.set(txGlobalRef, {
            walletId: referrerId,
            userId: referrerId,
            participants: [referrerId],
            title: "Commission palier parrainage",
            amount: rewardUsd,
            isPositive: true,
            type: "referral_milestone",
            status: "success",
            milestoneSize,
            reachedMilestones,
            milestonesPaid: milestonesToPay,
            triggerUserId: userId,
            date: FieldValue.serverTimestamp(),
            description: `Commission pour ${milestonesToPay} palier(s) de ${milestoneSize} filleuls`,
          });
        }

        const auditRef = db.collection("audit_commissions").doc();
        t.set(auditRef, {
          partner_id: referrerId,
          target_type: isPartner ? "B2B" : "C2C",
          type: "PALIER_INSCRITS",
          milestone_size: milestoneSize,
          reward_per_milestone_usd: milestoneRewardUsd,
          tranches_payees: milestonesToPay,
          palier_atteint: reachedMilestones,
          montant_gagne: rewardUsd,
          devise: "USD",
          trigger_user_id: userId,
          statut: "valide",
          date: FieldValue.serverTimestamp(),
        });
      }

      t.set(targetRef, targetUpdates, { merge: true });
    });

    if (fraudLogToWrite) {
      await logFraudBlock(fraudLogToWrite.reason, fraudLogToWrite.payload);
    }
  }
);