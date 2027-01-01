// lib/widgets/admin/campaign_editor_dialog.dart

import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../../models/marketing_campaign_model.dart';

class CampaignEditorDialog extends StatefulWidget {
  final CollectionReference collection;
  final MarketingCampaignModel? existing;
  final DateTime Function() nowLubumbashi;
  final DateTime Function(DateTime) lubumbashiToUtc;

  const CampaignEditorDialog({
    super.key,
    required this.collection,
    this.existing,
    required this.nowLubumbashi,
    required this.lubumbashiToUtc,
  });

  @override
  State<CampaignEditorDialog> createState() => _CampaignEditorDialogState();
}

class _CampaignEditorDialogState extends State<CampaignEditorDialog> {
  static const int _maxWidthPx = 1600;
  static const int _skipCompressBelowBytes = 450 * 1024;
  static const int _maxUploadBytes = 1500 * 1024;

  late final TextEditingController _nameCtrl;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _priorityCtrl;
  late final TextEditingController _durationCtrl;

  late CampaignAudience _audience;
  late CampaignStatus _status;
  late DateTime _startAt;
  late DateTime _endAt;

  String _imageUrl = '';
  Uint8List? _pickedBytes;
  String _pickedExt = 'jpg';
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameCtrl = TextEditingController(text: existing?.name ?? '');
    _titleCtrl = TextEditingController(text: existing?.title ?? '');
    _descCtrl = TextEditingController(text: existing?.description ?? '');
    _priorityCtrl =
        TextEditingController(text: (existing?.priority ?? 10).toString());
    _durationCtrl = TextEditingController(
      text: (existing?.displayDurationSeconds ?? 5).toString(),
    );

    _audience = existing?.audience ?? CampaignAudience.all;
    _status = existing?.status ?? CampaignStatus.draft;
    _startAt = existing?.startAt ?? widget.nowLubumbashi();
    _endAt =
        existing?.endAt ?? widget.nowLubumbashi().add(const Duration(days: 7));
    _imageUrl = existing?.imageUrl ?? '';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _priorityCtrl.dispose();
    _durationCtrl.dispose();
    super.dispose();
  }

  String _normalizeExt(String ext) {
    final clean = ext.toLowerCase().replaceAll('.', '').trim();
    if (clean == 'jpeg') return 'jpg';
    if (const {'jpg', 'png', 'webp', 'gif'}.contains(clean)) return clean;
    return 'jpg';
  }

  String _mimeTypeFromExt(String ext) {
    switch (_normalizeExt(ext)) {
      case 'jpg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      default:
        return 'image/jpeg';
    }
  }

  Future<({Uint8List bytes, String ext})> _compressForUpload(
    Uint8List rawBytes,
    String ext,
  ) async {
    final normalized = _normalizeExt(ext);
    if (normalized == 'gif' || rawBytes.length <= _skipCompressBelowBytes) {
      return (bytes: rawBytes, ext: normalized);
    }

    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) {
      return (bytes: rawBytes, ext: normalized);
    }

    final resized = decoded.width > _maxWidthPx
        ? img.copyResize(decoded, width: _maxWidthPx)
        : decoded;

    final hasAlpha = resized.hasAlpha;
    final encoded = hasAlpha
        ? Uint8List.fromList(img.encodePng(resized, level: 6))
        : Uint8List.fromList(img.encodeJpg(resized, quality: 80));

    final outputExt = hasAlpha ? 'png' : 'jpg';
    if (encoded.length >= rawBytes.length) {
      return (bytes: rawBytes, ext: normalized);
    }
    return (bytes: encoded, ext: outputExt);
  }

  Future<void> _pickImage() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    if (file.bytes == null) return;
    setState(() {
      _pickedBytes = file.bytes;
      _pickedExt = _normalizeExt(file.extension ?? 'jpg');
    });
  }

  Future<void> _pickDate(bool isStart) async {
    final initial = isStart ? _startAt : _endAt;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2025, 1, 1),
      lastDate: DateTime(2032, 12, 31),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startAt = DateTime(picked.year, picked.month, picked.day, 0, 0);
      } else {
        _endAt = DateTime(picked.year, picked.month, picked.day, 23, 59);
      }
    });
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    final title = _titleCtrl.text.trim();
    if (name.isEmpty || title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nom interne et titre requis.')),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final existing = widget.existing;
      final docRef = existing != null
          ? widget.collection.doc(existing.id)
          : widget.collection.doc();

      String finalImageUrl = _imageUrl;
      if (_pickedBytes != null) {
        final user = FirebaseAuth.instance.currentUser;
        if (user == null) {
          throw Exception('Aucun utilisateur Firebase Auth connecté.');
        }

        final compressed = await _compressForUpload(_pickedBytes!, _pickedExt);
        if (compressed.bytes.length > _maxUploadBytes) {
          throw Exception(
            'Image trop lourde (${(compressed.bytes.length / 1024).toStringAsFixed(0)} Ko). Max 1,5 Mo.',
          );
        }

        final safeExt = _normalizeExt(compressed.ext);
        final storageRef = FirebaseStorage.instance.ref().child(
              'marketing_campaigns/${docRef.id}_${DateTime.now().millisecondsSinceEpoch}.$safeExt',
            );

        await storageRef.putData(
          compressed.bytes,
          SettableMetadata(contentType: _mimeTypeFromExt(safeExt)),
        );
        finalImageUrl = await storageRef.getDownloadURL();
      }

      final int duration =
          (int.tryParse(_durationCtrl.text.trim()) ?? 5).clamp(3, 15);
      final int priority = int.tryParse(_priorityCtrl.text.trim()) ?? 0;

      final payload = {
        'name': name,
        'title': title,
        'description': _descCtrl.text.trim(),
        'imageUrl': finalImageUrl,
        'audience': _audience.value,
        'status': _status.value,
        'startAt': Timestamp.fromDate(widget.lubumbashiToUtc(_startAt)),
        'endAt': Timestamp.fromDate(widget.lubumbashiToUtc(_endAt)),
        'displayDurationSeconds': duration,
        'priority': priority,
        'updatedAt': FieldValue.serverTimestamp(),
        if (existing == null) 'createdAt': FieldValue.serverTimestamp(),
      };

      if (existing == null) {
        await docRef.set(payload);
      } else {
        await docRef.update(payload);
      }

      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur sauvegarde : $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existing == null
            ? 'Nouvelle campagne marketing'
            : 'Modifier la campagne',
      ),
      content: SizedBox(
        width: 540,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Nom interne'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _titleCtrl,
                decoration:
                    const InputDecoration(labelText: 'Titre commercial'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _descCtrl,
                decoration:
                    const InputDecoration(labelText: 'Description (optionnel)'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<CampaignAudience>(
                      value: _audience,
                      decoration: const InputDecoration(labelText: 'Audience'),
                      items: CampaignAudience.values
                          .map(
                            (a) => DropdownMenuItem(
                              value: a,
                              child: Text(a.value),
                            ),
                          )
                          .toList(),
                      onChanged: (v) =>
                          setState(() => _audience = v ?? _audience),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<CampaignStatus>(
                      value: _status,
                      decoration: const InputDecoration(labelText: 'Statut'),
                      items: CampaignStatus.values
                          .map(
                            (s) => DropdownMenuItem(
                              value: s,
                              child: Text(s.value),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _status = v ?? _status),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(true),
                      icon: const Icon(Icons.calendar_today, size: 16),
                      label: Text(
                        'Début : ${_startAt.day}/${_startAt.month}/${_startAt.year}',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(false),
                      icon: const Icon(Icons.event, size: 16),
                      label: Text(
                        'Fin : ${_endAt.day}/${_endAt.month}/${_endAt.year}',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _durationCtrl,
                      keyboardType: TextInputType.number,
                      decoration:
                          const InputDecoration(labelText: 'Durée (3-15 s)'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _priorityCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Priorité'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  ElevatedButton.icon(
                    onPressed: _isSaving ? null : _pickImage,
                    icon: const Icon(Icons.upload),
                    label: const Text('Téléverser visuel'),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _pickedBytes != null
                          ? 'Nouvelle image prête (${(_pickedBytes!.length / 1024).toStringAsFixed(0)} Ko)'
                          : (_imageUrl.isNotEmpty
                              ? 'Image actuelle conservée'
                              : 'Aucune image sélectionnée'),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        ElevatedButton(
          onPressed: _isSaving ? null : _save,
          child: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Enregistrer'),
        ),
      ],
    );
  }
}