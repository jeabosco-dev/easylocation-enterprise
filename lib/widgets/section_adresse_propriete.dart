import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:easylocation_mvp/models/property_model.dart';
import 'package:easylocation_mvp/services/config_service.dart';

class SectionAdressePropriete extends StatelessWidget {
  final Property property;
  const SectionAdressePropriete({super.key, required this.property});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final configService = context.watch<ConfigService>();
    final String companyName =
        (configService.companyInfo['name'] as String?)?.trim().isNotEmpty == true
            ? (configService.companyInfo['name'] as String).trim()
            : "EasyLocation Enterprise";

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Ligne 1 : Titre et Ville/Province alignés
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(children: [
                Icon(Icons.location_on, size: 16, color: primary),
                const SizedBox(width: 4),
                Text(
                  "Localisation",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: primary,
                    fontSize: 13,
                  ),
                ),
              ]),
              Text(
                "${property.ville}, ${property.province}",
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ],
          ),
          const Divider(height: 16),

          // Ligne 2 : Commune et Quartier condensés
          Text(
            "Commune : ${property.commune} • Quartier : ${property.quartier}",
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 4),

          // Ligne 3 : Avenue et N° communiqués lors de la visite
          Row(children: [
            Flexible(
              child: Text(
                "Avenue & N° : communiqués lors de la visite",
                style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.directions_car_filled, size: 13, color: primary),
          ]),
          const SizedBox(height: 8),

          // Ligne 4 : Avantage transport & préservation de la garantie
          Text(
            "Transport vers la propriété offert par $companyName — inutile de marcher vous-même à pied ou de dépenser votre transport, gardez ça pour votre garantie.",
            style: TextStyle(
              fontSize: 11,
              color: Colors.blueGrey.shade700,
              fontWeight: FontWeight.w500,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }
}