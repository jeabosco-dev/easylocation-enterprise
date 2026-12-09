import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class AppUpdateSettingsWidget extends StatefulWidget {
  const AppUpdateSettingsWidget({super.key});

  @override
  State<AppUpdateSettingsWidget> createState() =>
      _AppUpdateSettingsWidgetState();
}

class _AppUpdateSettingsWidgetState extends State<AppUpdateSettingsWidget> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final _formKey = GlobalKey<FormState>();

  final TextEditingController _minRequiredController =
      TextEditingController(text: '39');
  final TextEditingController _recommendedController =
      TextEditingController(text: '39');
  final TextEditingController _latestController =
      TextEditingController(text: '39');
  final TextEditingController _titleController = TextEditingController(
    text: 'Mise à jour EasyLocation disponible',
  );
  final TextEditingController _messageController = TextEditingController(
    text: 'Une nouvelle version d\'EasyLocation est disponible.',
  );

  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadUpdateConfig();
  }

  @override
  void dispose() {
    _minRequiredController.dispose();
    _recommendedController.dispose();
    _latestController.dispose();
    _titleController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _loadUpdateConfig() async {
    try {
      final DocumentSnapshot<Map<String, dynamic>> doc = await FirebaseFirestore
          .instance
          .collection('settings')
          .doc('app_config')
          .get();

      final Map<String, dynamic>? appUpdate =
          doc.data()?['app_update'] as Map<String, dynamic>?;

      if (appUpdate != null && mounted) {
        setState(() {
          _minRequiredController.text =
              (appUpdate['min_required_build'] ?? 39).toString();
          _recommendedController.text =
              (appUpdate['recommended_build'] ?? 39).toString();
          _latestController.text = (appUpdate['latest_build'] ?? 39).toString();
          _titleController.text = (appUpdate['update_title'] ??
                  'Mise à jour EasyLocation disponible')
              .toString();
          _messageController.text = (appUpdate['update_message'] ??
                  'Une nouvelle version d\'EasyLocation est disponible. Vérifiez votre connexion (le téléchargement consomme des données mobiles).')
              .toString();
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur chargement politique de version : $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _saveUpdateConfig() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);

    try {
      final int minRequired =
          int.tryParse(_minRequiredController.text.trim()) ?? 39;
      final int recommended =
          int.tryParse(_recommendedController.text.trim()) ?? minRequired;
      final int latest =
          int.tryParse(_latestController.text.trim()) ?? recommended;

      await _firestore.collection('settings').doc('app_config').set({
        'app_update': {
          'min_required_build': minRequired,
          'recommended_build': recommended,
          'latest_build': latest,
          'update_title': _titleController.text.trim(),
          'update_message': _messageController.text.trim(),
        },
        'last_updated': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Politique de mise à jour enregistrée.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur d’enregistrement : $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  int? _validateBuildNumber(String? value) {
    final parsed = int.tryParse((value ?? '').trim());
    if (parsed == null || parsed < 1) {
      return null;
    }
    return parsed;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Form(
            key: _formKey,
            child: Card(
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Gestion des Mises à Jour (Build Android)',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Définissez les seuils de version dans Firestore (settings/app_config -> app_update).',
                      style: TextStyle(color: Colors.grey),
                    ),
                    const Divider(height: 28),
                    Wrap(
                      spacing: 16,
                      runSpacing: 16,
                      children: [
                        SizedBox(
                          width: 210,
                          child: TextFormField(
                            controller: _minRequiredController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Min requis (Critique)',
                              prefixIcon: Icon(Icons.block),
                              border: OutlineInputBorder(),
                            ),
                            validator: (v) => _validateBuildNumber(v) == null
                                ? 'Entier >= 1 requis'
                                : null,
                          ),
                        ),
                        SizedBox(
                          width: 210,
                          child: TextFormField(
                            controller: _recommendedController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Recommandé (Important)',
                              prefixIcon: Icon(Icons.priority_high),
                              border: OutlineInputBorder(),
                            ),
                            validator: (v) => _validateBuildNumber(v) == null
                                ? 'Entier >= 1 requis'
                                : null,
                          ),
                        ),
                        SizedBox(
                          width: 210,
                          child: TextFormField(
                            controller: _latestController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Dernier build (Ordinaire)',
                              prefixIcon: Icon(Icons.system_update),
                              border: OutlineInputBorder(),
                            ),
                            validator: (v) => _validateBuildNumber(v) == null
                                ? 'Entier >= 1 requis'
                                : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _titleController,
                      decoration: const InputDecoration(
                        labelText: 'Titre de la boîte de dialogue',
                        prefixIcon: Icon(Icons.title),
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Titre requis'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _messageController,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Message affiché à l’utilisateur',
                        prefixIcon: Icon(Icons.message),
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Message requis'
                          : null,
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: _isSaving ? null : _saveUpdateConfig,
                        icon: const Icon(Icons.save),
                        label: Text(
                          _isSaving
                              ? 'ENREGISTREMENT...'
                              : 'ENREGISTRER LA POLITIQUE DE MISE À JOUR',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
