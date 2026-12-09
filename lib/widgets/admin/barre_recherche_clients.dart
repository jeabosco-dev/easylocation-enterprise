// lib/widgets/admin/barre_recherche_clients.dart

import 'package:flutter/material.dart';

class BarreRechercheClients extends StatefulWidget {
  final ValueChanged<String> onSearch;
  final VoidCallback? onClear;
  final String initialQuery;
  final String hintText;

  const BarreRechercheClients({
    super.key,
    required this.onSearch,
    this.onClear,
    this.initialQuery = "",
    this.hintText = "Rechercher (Nom, Téléphone, Email, Rôle)...",
  });

  @override
  State<BarreRechercheClients> createState() => _BarreRechercheClientsState();
}

class _BarreRechercheClientsState extends State<BarreRechercheClients> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialQuery);
  }

  @override
  void didUpdateWidget(covariant BarreRechercheClients oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Vide uniquement le champ si le parent a explicitement réinitialisé la requête
    if (widget.initialQuery.isEmpty &&
        oldWidget.initialQuery.isNotEmpty &&
        _controller.text.isNotEmpty) {
      _controller.clear();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submitSearch() {
    FocusScope.of(context).unfocus();
    widget.onSearch(_controller.text.trim().toLowerCase());
  }

  void _handleClear() {
    _controller.clear();
    setState(() {});
    widget.onSearch("");
    widget.onClear?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _controller,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _submitSearch(),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: widget.hintText,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _controller.text.isNotEmpty
                  ? IconButton(
                      tooltip: "Effacer la recherche",
                      icon: const Icon(Icons.clear),
                      onPressed: _handleClear,
                    )
                  : null,
              filled: true,
              fillColor: Colors.white,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        ElevatedButton.icon(
          onPressed: _submitSearch,
          icon: const Icon(Icons.search, size: 18),
          label: const Text("Rechercher"),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.blue[900],
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ],
    );
  }
}
