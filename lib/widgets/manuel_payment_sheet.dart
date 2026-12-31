// lib/widgets/manuel_payment_sheet.dart

import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import '../models/facture_model.dart';
import '../models/payment_target.dart';
import '../services/config_service.dart';
import '../services/payment_service.dart';
import 'package:easylocation_mvp/constants/all_constants.dart';

class ManuelPaymentSheet extends StatefulWidget {
  final String? propertyId;
  final FactureModel facture;
  final double montantFinal; // Reste à payer après déduction wallet
  final String devise;
  final String? docId;
  final double portionWallet;
  final PaymentTarget target;

  const ManuelPaymentSheet({
    super.key,
    this.propertyId,
    required this.facture,
    required this.montantFinal,
    required this.devise,
    this.portionWallet = 0.0,
    this.docId,
    this.target = PaymentTarget.location,
  });

  @override
  State<ManuelPaymentSheet> createState() => _ManuelPaymentSheetState();
}

class _ManuelPaymentSheetState extends State<ManuelPaymentSheet> {
  XFile? _pickedImage;
  Uint8List? _imageBytes;
  bool _isUploading = false;
  final String _userId = FirebaseAuth.instance.currentUser?.uid ?? "unknown";

  // --- ACTIONS ---

  void _copyToClipboard(String number, String provider) {
    Clipboard.setData(ClipboardData(text: number));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Numéro $provider copié !"),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 1),
        ),
      );
    }
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 60,
      maxWidth: 1080,
    );
    if (pickedFile != null) {
      final bytes = await pickedFile.readAsBytes();
      if (!mounted) return;
      setState(() {
        _pickedImage = pickedFile;
        _imageBytes = bytes;
      });
    }
  }

  Future<void> _envoyerPreuve() async {
    if (_pickedImage == null || _imageBytes == null) return;
    setState(() => _isUploading = true);

    try {
      // 1. Upload de l'image (compatible Android, iOS, Web et Desktop)
      final rawExt = _pickedImage!.name.contains('.')
          ? _pickedImage!.name.split('.').last.toLowerCase()
          : 'jpg';
      final ext = (rawExt == 'png' || rawExt == 'webp') ? rawExt : 'jpg';
      final mimeType = ext == 'png'
          ? 'image/png'
          : ext == 'webp'
              ? 'image/webp'
              : 'image/jpeg';

      final String fileName =
          'preuves/$_userId/${DateTime.now().millisecondsSinceEpoch}.$ext';
      final Reference storageRef = FirebaseStorage.instance.ref().child(fileName);
      await storageRef.putData(
        _imageBytes!,
        SettableMetadata(contentType: mimeType),
      );
      final String downloadUrl = await storageRef.getDownloadURL();

      // 2. Préparation des données de mise à jour
      final Map<String, dynamic> updateData = {
        FactureFields.urlPreuve: downloadUrl,
        FactureFields.paymentStatus: FactureFields.statusPending,
        FactureFields.methodePaiement: 'manuel (mobile money)',
        'montantWallet': widget.portionWallet,
        'montantExterne': widget.montantFinal,
        'devisePaiement': widget.devise,
        'dateUpdate': FieldValue.serverTimestamp(),
        // --- AJOUT DES CHAMPS DU BAILLEUR ---
        'nomBailleur': widget.facture.nomBailleur,
        'telBailleur': widget.facture.telBailleur,
        'categorieEligible': widget.facture.categorieEligible,
        'serviceEligible': widget.facture.serviceEligible,
        // ------------------------------------
      };

      // ✅ SÉCURITÉ : Si c'est un service ou si l'ID est 'SERVICE', on force propertyId à null
      // pour éviter que PaymentService ne cherche à mettre à jour une fausse propriété immobilière.
      final String? sanitizedPropertyId =
          (widget.propertyId == null ||
                  widget.propertyId == 'SERVICE' ||
                  widget.facture.propertyId == 'SERVICE')
              ? null
              : widget.propertyId;

      // 3. Appel du service unifié
      await PaymentService.processPaymentUpdate(
        docId: widget.docId ?? '',
        collectionTarget: widget.target == PaymentTarget.location
            ? FirestoreCollections.factures
            : FirestoreCollections.services,
        paymentMethod: 'manuel',
        propertyId: sanitizedPropertyId,
        updateData: updateData,
        isNewCreation: widget.docId == null,
        newFactureData:
            widget.target == PaymentTarget.location ? widget.facture.toMap() : null,
      );

      if (mounted) {
        Navigator.pop(context);
        _showSuccessDialog();
      }
    } catch (e) {
      debugPrint("🚨 Erreur lors de l'exécution du paiement manuel: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Erreur : $e"), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = Provider.of<ConfigService>(context);
    final accounts = config.paymentAccounts;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(height: 15),
                Text(
                  widget.target == PaymentTarget.location
                      ? "Paiement Frais de service / Avance garantie"
                      : "Paiement de Service",
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const Divider(),
                const SizedBox(height: 15),

                _buildInstructionStep(
                  "1",
                  "Envoyez exactement ${widget.montantFinal.toStringAsFixed(2)} ${widget.devise}",
                ),

                if (widget.portionWallet > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 32, top: 4),
                    child: Text(
                      "(Votre Wallet couvre déjà ${widget.portionWallet.toStringAsFixed(2)} ${widget.devise})",
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.green,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),

                Container(
                  margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.orange.shade200),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline, color: Colors.orange.shade900, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          "Pensez à inclure les frais d'envoi pour que nous recevions le montant net.",
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.orange.shade900,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 10),

                ...accounts.entries.map((entry) {
                  String network = entry.key;
                  String number = entry.value['number'] ?? "";
                  String name = entry.value['name'] ?? "";

                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.blue.shade100),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                network.toUpperCase(),
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blue.shade900,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                number,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              Text(
                                name,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.copy, size: 20, color: Color(0xFF0D47A1)),
                          onPressed: () => _copyToClipboard(number, network),
                          tooltip: "Copier",
                        ),
                      ],
                    ),
                  );
                }),

                const SizedBox(height: 15),
                _buildInstructionStep("2", "Capturez le SMS de confirmation."),
                const SizedBox(height: 15),
                _buildInstructionStep("3", "Chargez la capture d'écran :"),
                const SizedBox(height: 10),

                GestureDetector(
                  onTap: _pickImage,
                  child: Container(
                    height: 150,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(
                        color: _imageBytes == null
                            ? Colors.grey.shade300
                            : Colors.green.shade400,
                        width: 2,
                      ),
                    ),
                    child: _imageBytes == null
                        ? const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.cloud_upload_outlined, size: 40, color: Colors.grey),
                              Text(
                                "Cliquer pour choisir l'image",
                                style: TextStyle(color: Colors.grey, fontSize: 12),
                              ),
                            ],
                          )
                        : ClipRRect(
                            borderRadius: BorderRadius.circular(13),
                            child: Image.memory(_imageBytes!, fit: BoxFit.contain),
                          ),
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 55,
                  child: ElevatedButton(
                    onPressed: (_imageBytes == null || _isUploading) ? null : _envoyerPreuve,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0D47A1),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: _isUploading
                        ? const CircularProgressIndicator(color: Colors.white)
                        : const Text(
                            "VALIDER MON PAIEMENT",
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green, size: 28),
            SizedBox(width: 10),
            Text("Demande envoyée"),
          ],
        ),
        content: Text(
          widget.target == PaymentTarget.service
              ? "Votre demande de service a été transmise.\n\nUn administrateur va valider votre transaction sous peu."
              : "Votre preuve de paiement a été transmise.\n\nUn administrateur va valider votre transaction sous peu.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).popUntil((r) => r.isFirst),
            child: const Text("OK"),
          ),
        ],
      ),
    );
  }

  Widget _buildInstructionStep(String step, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 10,
          backgroundColor: const Color(0xFF0D47A1),
          child: Text(step, style: const TextStyle(fontSize: 10, color: Colors.white)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}