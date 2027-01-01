// lib/widgets/section_images_propriete.dart

import 'package:flutter/material.dart';
import 'package:easylocation_mvp/models/property_model.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'package:easylocation_mvp/services/config_service.dart';

class SectionImagesPropriete extends StatefulWidget {
  final Property property;

  const SectionImagesPropriete({super.key, required this.property});

  @override
  State<SectionImagesPropriete> createState() => _SectionImagesProprieteState();
}

class _SectionImagesProprieteState extends State<SectionImagesPropriete> {
  int _currentImageIndex = 0;
  final PageController _pageController = PageController();
  final Set<String> _precachedKeys = {};

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  /// Clé de cache stable : retire le query string (ex. token Firebase Storage)
  /// pour éviter de re-télécharger la même photo si le token change.
  String _stableCacheKey(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) return url;
    return '${uri.scheme}://${uri.host}${uri.path}';
  }

  void _precacheNeighbors(BuildContext context, List<String> urls, int index) {
    final candidates = <int>[index + 1, index - 1];
    for (final i in candidates) {
      if (i < 0 || i >= urls.length) continue;
      final url = urls[i];
      final key = _stableCacheKey(url);
      if (_precachedKeys.contains(key)) continue;
      _precachedKeys.add(key);

      final provider = ResizeImage.resizeIfNeeded(
        900,
        null,
        CachedNetworkImageProvider(url, cacheKey: key),
      );
      precacheImage(provider, context).catchError((_) {});
    }
  }

  String _getImageLabel(String url) {
    final p = widget.property;
    if (url == p.mainImageUrl) return "Vue principale";
    if (p.chambresImageUrls.isNotEmpty && p.chambresImageUrls.contains(url)) {
      if (p.chambresImageUrls.length == 1) return "Chambre";
      return "Chambre ${p.chambresImageUrls.indexOf(url) + 1}";
    }
    if (p.specificImageUrls.isNotEmpty &&
        p.specificImageUrls.containsValue(url)) {
      try {
        String key = p.specificImageUrls.entries
            .firstWhere((entry) => entry.value == url)
            .key;
        switch (key) {
          case 'salonImage':
            return "Salon";
          case 'cuisineImage':
            return "Cuisine";
          case 'toiletteParentaleImage':
            return "Toilette Parentale";
          case 'toiletteInterneCommuneImage':
            return "Toilette Interne Commune";
          case 'toiletteExterneImage':
            return "Toilette Externe";
          case 'garageImage':
            return "Garage";
          case 'depotImage':
            return "Dépôt";
          case 'courRecreationImage':
            return "Cour de récréation";
          default:
            return "Aperçu";
        }
      } catch (e) {
        return "Aperçu";
      }
    }
    return "Aperçu";
  }

  @override
  Widget build(BuildContext context) {
    final config = Provider.of<ConfigService>(context);
    final String companyName = config.companyInfo['name'] ?? "EasyLocation";
    final String companyTel = config.companyInfo['tel'] ?? "";

    final List<String> allImages = [
      if (widget.property.mainImageUrl != null &&
          widget.property.mainImageUrl!.isNotEmpty)
        widget.property.mainImageUrl!,
      ...widget.property.imageUrls
    ].where((url) => url.isNotEmpty && url.startsWith('http')).toSet().toList();

    if (allImages.isEmpty) return _buildPlaceholder();

    // Sécurisation de l'index pour éviter les exceptions en cas de changement de liste
    final safeIndex = _currentImageIndex.clamp(0, allImages.length - 1);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _precacheNeighbors(context, allImages, safeIndex);
      }
    });

    return Column(
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              height: 280,
              width: double.infinity,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15.0),
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: allImages.length,
                  onPageChanged: (index) {
                    setState(() => _currentImageIndex = index);
                    _precacheNeighbors(context, allImages, index);
                  },
                  itemBuilder: (context, index) {
                    final url = allImages[index];
                    final key = _stableCacheKey(url);
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        CachedNetworkImage(
                          imageUrl: url,
                          cacheKey: key,
                          fit: BoxFit.cover,
                          memCacheWidth: 900,
                          maxWidthDiskCache: 1200,
                          placeholder: (context, url) => Container(
                            color: Colors.grey[100],
                            child: const Center(
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                          errorWidget: (context, url, error) =>
                              _buildErrorWidget(),
                        ),
                        _buildWatermark(companyName, companyTel),
                      ],
                    );
                  },
                ),
              ),
            ),

            // Label dynamique (Haut Gauche) - Sécurisé avec safeIndex
            Positioned(
              top: 15,
              left: 15,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _getImageLabel(allImages[safeIndex]),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),

            // Compteur de photos (Haut Droite)
            if (allImages.length > 1)
              Positioned(
                top: 15,
                right: 15,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black45,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    "${_currentImageIndex + 1} / ${allImages.length}",
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                  ),
                ),
              ),

            // Indicateur de points (Bas)
            if (allImages.length > 1)
              Positioned(
                bottom: 12,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(allImages.length, (index) {
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      height: 6,
                      width: _currentImageIndex == index ? 16 : 6,
                      decoration: BoxDecoration(
                        color: Colors.white
                            .withOpacity(_currentImageIndex == index ? 1.0 : 0.5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    );
                  }),
                ),
              ),
          ],
        ),

        // Galerie de miniatures
        if (allImages.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: SizedBox(
              height: 55,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: allImages.length,
                itemBuilder: (context, index) {
                  bool isSelected = _currentImageIndex == index;
                  final url = allImages[index];
                  final key = _stableCacheKey(url);
                  return GestureDetector(
                    onTap: () => _pageController.animateToPage(
                      index,
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOut,
                    ),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.only(right: 8),
                      width: 55,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isSelected
                              ? Theme.of(context).primaryColor
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: CachedNetworkImage(
                          imageUrl: url,
                          cacheKey: key,
                          fit: BoxFit.cover,
                          memCacheWidth: 150,
                          maxWidthDiskCache: 240,
                          errorWidget: (context, url, error) =>
                              const Icon(Icons.error, size: 20),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPlaceholder() {
    return Container(
      height: 250,
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.grey[200],
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.image_not_supported_outlined, size: 50, color: Colors.grey),
          SizedBox(height: 10),
          Text("Aucune photo disponible", style: TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildErrorWidget() {
    return Container(
      color: Colors.grey[300],
      child: const Center(
        child: Icon(Icons.broken_image_outlined, color: Colors.grey, size: 40),
      ),
    );
  }

  Widget _buildWatermark(String name, String phone) {
    return Center(
      child: IgnorePointer(
        child: Opacity(
          opacity: 0.15,
          child: RotationTransition(
            turns: const AlwaysStoppedAnimation(-35 / 360),
            child: Text(
              "$name\n$phone",
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
                shadows: [
                  Shadow(
                    blurRadius: 2.0,
                    color: Colors.black26,
                    offset: Offset(1, 1),
                  )
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}