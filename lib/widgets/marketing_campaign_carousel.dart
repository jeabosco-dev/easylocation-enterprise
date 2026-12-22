// lib/widgets/marketing_campaign_carousel.dart

import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/marketing_campaign_model.dart';

class MarketingCampaignCarousel extends StatefulWidget {
  final CampaignAudience audience;
  final double height;
  final double borderRadius;

  const MarketingCampaignCarousel({
    super.key,
    required this.audience,
    this.height = 142,
    this.borderRadius = 16,
  });

  @override
  State<MarketingCampaignCarousel> createState() =>
      _MarketingCampaignCarouselState();
}

class _MarketingCampaignCarouselState extends State<MarketingCampaignCarousel>
    with WidgetsBindingObserver {
  final PageController _pageController = PageController();
  Timer? _autoPlayTimer;
  int _currentIndex = 0;
  bool _isAppResumed = true;
  bool _isUserDragging = false;
  List<MarketingCampaignModel> _currentCampaigns = const [];

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _campaignsStream;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _campaignsStream = FirebaseFirestore.instance
        .collection(MarketingCampaignModel.collectionName)
        .where('status', isEqualTo: CampaignStatus.published.value)
        .snapshots();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopAutoPlay();
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isAppResumed = state == AppLifecycleState.resumed;
    if (_isAppResumed) {
      _scheduleNextSlide();
    } else {
      _stopAutoPlay();
    }
  }

  void _stopAutoPlay() {
    _autoPlayTimer?.cancel();
    _autoPlayTimer = null;
  }

  void _scheduleNextSlide() {
    _stopAutoPlay();
    if (!_isAppResumed || _isUserDragging || _currentCampaigns.length <= 1) {
      return;
    }

    final int safeIndex =
        _currentIndex.clamp(0, _currentCampaigns.length - 1).toInt();
    final int seconds = _currentCampaigns[safeIndex].displayDurationSeconds;

    _autoPlayTimer = Timer(Duration(seconds: seconds), () {
      if (!mounted || !_pageController.hasClients) return;
      final int nextIndex = (_currentIndex + 1) % _currentCampaigns.length;
      _pageController.animateToPage(
        nextIndex,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _campaignsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError || !snapshot.hasData) {
          return const SizedBox.shrink();
        }

        final now = MarketingCampaignModel.nowInLubumbashi();
        final List<MarketingCampaignModel> eligible = snapshot.data!.docs
            .map(MarketingCampaignModel.fromFirestore)
            .where((c) => c.isEligibleFor(widget.audience, now: now))
            .toList()
          ..sort((a, b) => b.priority.compareTo(a.priority));

        if (eligible.isEmpty) {
          _currentCampaigns = const [];
          _stopAutoPlay();
          return const SizedBox.shrink();
        }

        final bool listChanged = eligible.length != _currentCampaigns.length ||
            eligible.first.id != _currentCampaigns.first.id;
        _currentCampaigns = eligible;

        if (_currentIndex >= eligible.length) {
          _currentIndex = 0;
        }

        if (listChanged || _autoPlayTimer == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _scheduleNextSlide();
          });
        }

        final theme = Theme.of(context);

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: widget.height,
              width: double.infinity,
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (notification is ScrollStartNotification &&
                      notification.dragDetails != null) {
                    _isUserDragging = true;
                    _stopAutoPlay();
                  } else if (notification is ScrollEndNotification) {
                    _isUserDragging = false;
                    _scheduleNextSlide();
                  }
                  return false;
                },
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: eligible.length,
                  onPageChanged: (index) {
                    setState(() => _currentIndex = index);
                    _scheduleNextSlide();
                  },
                  itemBuilder: (context, index) {
                    final campaign = eligible[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.grey.shade200,
                          borderRadius:
                              BorderRadius.circular(widget.borderRadius),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ClipRRect(
                          borderRadius:
                              BorderRadius.circular(widget.borderRadius),
                          child: Image.network(
                            campaign.imageUrl,
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: double.infinity,
                            loadingBuilder: (context, child, progress) {
                              if (progress == null) return child;
                              return Container(
                                color: Colors.grey.shade200,
                                alignment: Alignment.center,
                                child: const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              );
                            },
                            errorBuilder: (context, error, stackTrace) {
                              return Container(
                                color: Colors.grey.shade100,
                                padding: const EdgeInsets.all(16),
                                alignment: Alignment.center,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.campaign_outlined,
                                      color: Colors.grey.shade500,
                                      size: 28,
                                    ),
                                    if (campaign.title.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        campaign.title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: Colors.grey.shade700,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            if (eligible.length > 1) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(eligible.length, (index) {
                  final bool isActive = index == _currentIndex;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: isActive ? 16 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: isActive
                          ? theme.colorScheme.primary
                          : Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  );
                }),
              ),
            ],
          ],
        );
      },
    );
  }
}
