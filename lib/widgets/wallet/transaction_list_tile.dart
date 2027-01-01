// lib/widgets/wallet/transaction_list_tile.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/transaction_model.dart';

class TransactionListTile extends StatelessWidget {
  final TransactionModel transaction;
  final String currentUserId; // Nécessaire pour déterminer le contexte

  const TransactionListTile({
    super.key,
    required this.transaction,
    required this.currentUserId,
  });

  @override
  Widget build(BuildContext context) {
    final bool isPositive = transaction.isPositive;
    final String dateStr =
        DateFormat('dd MMM yyyy, HH:mm').format(transaction.date);

    // Logique P2P : Vérifie si l'utilisateur courant est le destinataire
    final isIncoming = transaction.receiverId == currentUserId;
    final bool isReferralMilestone = transaction.isReferralMilestone;

    String getSubtitleText() {
      if (transaction.senderId != null && transaction.receiverId != null) {
        return isIncoming
            ? "Reçu de ${transaction.senderName ?? 'Inconnu'}"
            : "Envoyé à ${transaction.receiverName ?? 'Inconnu'}";
      }

      if (isReferralMilestone) {
        final desc = transaction.description?.trim();
        if (desc != null && desc.isNotEmpty) {
          return "$desc • $dateStr";
        }
        return "Commission palier parrainage • $dateStr";
      }

      return dateStr;
    }

    final Color iconBgColor = isReferralMilestone
        ? Colors.purple.shade50
        : (isPositive ? Colors.green.shade50 : Colors.red.shade50);

    final Color iconColor = isReferralMilestone
        ? Colors.purple.shade700
        : (isPositive ? Colors.green : Colors.red);

    final IconData iconData = isReferralMilestone
        ? Icons.emoji_events_rounded
        : (isPositive ? Icons.arrow_downward : Icons.arrow_upward);

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: iconBgColor,
        child: Icon(
          iconData,
          color: iconColor,
          size: 20,
        ),
      ),
      title: Text(
        isReferralMilestone && transaction.title.trim().isEmpty
            ? "Commission palier parrainage"
            : transaction.title,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
      ),
      subtitle: Text(
        getSubtitleText(),
        style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
      ),
      trailing: Text(
        "${isPositive ? '+' : '-'} ${transaction.amount.toStringAsFixed(2)} \$",
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: isPositive ? Colors.green : Colors.red,
        ),
      ),
    );
  }
}