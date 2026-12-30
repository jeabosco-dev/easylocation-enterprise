// lib/widgets/section_bon_a_savoir_propriete.dart

import 'package:flutter/material.dart';

class SectionBonASavoirPropriete extends StatelessWidget {
  final Map<String, dynamic> data;

  const SectionBonASavoirPropriete({
    super.key,
    required this.data,
  });

  @override
  Widget build(BuildContext context) {
    final rawTags = data['bonASavoir'];
    final tags = rawTags is List
        ? rawTags
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : <String>[];
    final note = (data['bonASavoirNote'] ?? '').toString().trim();

    if (tags.isEmpty && note.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF2475A9).withOpacity(0.06),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF2475A9).withOpacity(0.25)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.info_outline, size: 18, color: Color(0xFF2475A9)),
                  SizedBox(width: 8),
                  Text(
                    'Bon à savoir',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2475A9),
                    ),
                  ),
                ],
              ),
              if (tags.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: tags
                      .map(
                        (tag) => Chip(
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                          backgroundColor: Colors.white,
                          side: BorderSide(
                            color: const Color(0xFF2475A9).withOpacity(0.3),
                          ),
                          label: Text(tag, style: const TextStyle(fontSize: 12)),
                        ),
                      )
                      .toList(),
                ),
              ],
              if (note.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  note,
                  style: const TextStyle(fontSize: 13, height: 1.4),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}