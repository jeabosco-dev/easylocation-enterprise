// lib/widgets/notification_bell_button.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/wallet_provider.dart';
import '../screens/mon_portefeuille_page.dart';

class NotificationBellButton extends StatelessWidget {
  final Color iconColor;
  final Color badgeColor;
  final double iconSize;
  final VoidCallback? onOpenWallet;

  const NotificationBellButton({
    super.key,
    this.iconColor = const Color(0xFF2475A9), // Bleu EasyLocation
    this.badgeColor = const Color(0xFFF47B20), // Orange EasyLocation
    this.iconSize = 26,
    this.onOpenWallet,
  });

  void _openNotificationsSheet(
    BuildContext context,
    WalletProvider walletProvider,
  ) {
    final requests = walletProvider.incomingRequests;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      "Alertes & Notifications",
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        if (onOpenWallet != null) {
                          onOpenWallet!();
                        } else {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const MonPortefeuillePage(),
                            ),
                          );
                        }
                      },
                      child: const Text("Portefeuille"),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (requests.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        "Aucune nouvelle alerte pour le moment.",
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  )
                else
                  ...requests.take(5).map(
                        (req) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor: badgeColor.withOpacity(0.14),
                            child: Icon(
                              Icons.notifications_active_rounded,
                              color: badgeColor,
                            ),
                          ),
                          title: Text(
                            "${req['senderName'] ?? 'Utilisateur'} : ${req['amount'] ?? ''} \$",
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            "Demande de paiement en attente",
                          ),
                          onTap: () {
                            Navigator.pop(sheetContext);
                            if (onOpenWallet != null) {
                              onOpenWallet!();
                            } else {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const MonPortefeuillePage(),
                                ),
                              );
                            }
                          },
                        ),
                      ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final walletProvider = context.watch<WalletProvider>();
    final int unreadCount = walletProvider.incomingRequests.length;

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          IconButton(
            icon: Icon(
              Icons.notifications_rounded,
              color: iconColor,
              size: iconSize,
            ),
            tooltip: 'Notifications',
            onPressed: () => _openNotificationsSheet(context, walletProvider),
          ),
          if (unreadCount > 0)
            Positioned(
              right: 8,
              top: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                decoration: BoxDecoration(
                  color: badgeColor,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  unreadCount > 9 ? '9+' : '$unreadCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}