// lib/widgets/wallet_status_card.dart

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/wallet_provider.dart';
import '../models/wallet_model.dart';
import '../screens/mon_portefeuille_page.dart';

class WalletStatusCard extends StatefulWidget {
  const WalletStatusCard({super.key});

  @override
  State<WalletStatusCard> createState() => _WalletStatusCardState();
}

class _WalletStatusCardState extends State<WalletStatusCard> {
  bool _isRetrying = false;

  Future<void> _retry(WalletProvider walletProvider) async {
    final String? uid =
        walletProvider.wallet?.userId ?? FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty || _isRetrying) return;

    setState(() => _isRetrying = true);
    try {
      await walletProvider.refreshAll(uid);
    } finally {
      if (mounted) {
        setState(() => _isRetrying = false);
      }
    }
  }

  Widget _buildFallbackCard(BuildContext context, WalletProvider walletProvider) {
    final String? uid = FirebaseAuth.instance.currentUser?.uid;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      child: InkWell(
        onTap: uid != null
            ? () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const MonPortefeuillePage(),
                  ),
                )
            : null,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.blueGrey.shade50,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.blueGrey.shade100),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.blueGrey.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.account_balance_wallet_outlined,
                  color: Colors.blueGrey,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Portefeuille temporairement indisponible",
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      uid == null
                          ? "Connectez-vous pour consulter votre solde."
                          : "Connexion instable ou synchronisation en cours.",
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
              if (uid != null) ...[
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: _isRetrying ? null : () => _retry(walletProvider),
                  icon: _isRetrying
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh, size: 16),
                  label: Text(
                    _isRetrying ? "..." : "Réessayer",
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final walletProvider = context.watch<WalletProvider>();
    final WalletModel? wallet = walletProvider.wallet;

    if (wallet == null) {
      return _buildFallbackCard(context, walletProvider);
    }

    bool isBailleur = wallet.accountType == 'bailleur';

    // ✅ Calculs corrects regroupant les poches rétirables vs non rétirables
    final double totalRetirable = wallet.realBalance + wallet.commissionBalance;
    final double totalNonRetirable =
        wallet.bonusBalance + wallet.cashbackBalance;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const MonPortefeuillePage()),
        ),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isBailleur
                  ? [Colors.green.shade900, Colors.green.shade700]
                  : [Colors.blue.shade900, Colors.blue.shade700],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: (isBailleur ? Colors.green : Colors.blue).withOpacity(0.3),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              _buildIconContainer(),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isBailleur
                          ? "SOLDE TOTAL DISPONIBLE"
                          : "MON PORTEFEUILLE",
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "${wallet.totalAvailable.toStringAsFixed(2)} \$",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _buildMiniLabel(
                            "Rétirable",
                            "${totalRetirable.toStringAsFixed(2)} \$",
                            Colors.greenAccent,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildMiniLabel(
                            "Avantages (Non rétirable)",
                            "${totalNonRetirable.toStringAsFixed(2)} \$",
                            Colors.orangeAccent,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _buildBadge(wallet),
                  const SizedBox(height: 25),
                  const Icon(
                    Icons.arrow_forward_ios,
                    color: Colors.white54,
                    size: 14,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIconContainer() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.15),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white24),
      ),
      child: const Icon(
        Icons.account_balance_wallet_rounded,
        color: Colors.white,
        size: 28,
      ),
    );
  }

  Widget _buildMiniLabel(String title, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(color: Colors.white54, fontSize: 9),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Widget _buildBadge(WalletModel wallet) {
    String badgeText;
    Color textColor;
    if (wallet.isRetirable) {
      badgeText = "RETIRABLE";
      textColor = Colors.green.shade900;
    } else if (wallet.bonusBalance > 0) {
      badgeText = "BONUS ACTIF";
      textColor = Colors.orange.shade800;
    } else {
      badgeText = "SOLDE";
      textColor = Colors.blue.shade900;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4)],
      ),
      child: Text(
        badgeText,
        style: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w900,
          fontSize: 10,
        ),
      ),
    );
  }
}