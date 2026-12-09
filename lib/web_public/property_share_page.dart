// lib/web_public/property_share_page.dart

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Page Web publique affichée lorsqu'on clique sur un lien de propriété sans avoir l'app
class WebPublicPropertyPage extends StatelessWidget {
  final String propertyId;
  const WebPublicPropertyPage({super.key, required this.propertyId});

  Future<void> _ouvrirUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    const playStoreUrl =
        "https://play.google.com/store/apps/details?id=com.easylocation.app";
    const webAppUrl = "https://app.easylocationrdc.com";

    return Scaffold(
      appBar: AppBar(
        title: const Text("EasyLocation - Propriété"),
        backgroundColor: const Color(0xFF1E5D8F),
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 600),
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.home_work_rounded,
                  size: 80, color: Color(0xFF1E5D8F)),
              const SizedBox(height: 20),
              const Text(
                "Découvrez cette propriété sur EasyLocation",
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                propertyId.isNotEmpty
                    ? "Référence du bien : $propertyId"
                    : "Bien immobilier",
                style: const TextStyle(fontSize: 16, color: Colors.grey),
              ),
              const SizedBox(height: 24),
              const Text(
                "Utilisateurs iPhone (iOS) & Ordinateurs : ouvrez directement la version Web sans téléchargement, ou installez l'application Android.",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15),
              ),
              const SizedBox(height: 32),
              ElevatedButton.icon(
                onPressed: () => _ouvrirUrl(webAppUrl),
                icon: const Icon(Icons.language),
                label: const Text("Ouvrir la version Web (iOS & PC)"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1E5D8F),
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                  textStyle: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () => _ouvrirUrl(playStoreUrl),
                icon: const Icon(Icons.download),
                label: const Text("Télécharger l'application (Play Store)"),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF1E5D8F),
                  side: const BorderSide(color: Color(0xFF1E5D8F)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                  textStyle: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
