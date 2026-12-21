import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import '../billing.dart';
import 'ad_config.dart';
import 'ads_init.dart';

/// A native ad inside the trips list, rendered by the app's
/// own platform factory ('listTile': Android ListTileNativeAdFactory and iOS
/// ListTileNativeAdFactory, both with a real MediaView for the main
/// image/video asset and a visible Ad badge in the layout itself).
/// Collapses to nothing until loaded, on failure, or for Pro users.
class NativeAdCard extends StatefulWidget {
  const NativeAdCard({super.key});

  @override
  State<NativeAdCard> createState() => _NativeAdCardState();
}

class _NativeAdCardState extends State<NativeAdCard> {
  NativeAd? _ad;
  bool _loaded = false;
  bool _requested = false;
  int _retries = 0;

  void _load() {
    if (_requested || !mounted || kIsWeb || Billing.adsOff) return;
    _requested = true;
    final ad = NativeAd(
      adUnitId: AdConfig.nativeUnitId,
      factoryId: 'listTile',
      request: AdRequest(nonPersonalizedAds: true),
      listener: NativeAdListener(
        onAdLoaded: (_) {
          debugPrint('${AdsInit.logTag}: native loaded');
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, error) {
          debugPrint(
              '${AdsInit.logTag}: native ${error.code} ${error.message}');
          ad.dispose();
          if (mounted && _retries < 5) {
            _retries++;
            _requested = false;
            Future.delayed(Duration(seconds: 10 * _retries), () {
              if (mounted) _load();
            });
          }
        },
      ),
    );
    _ad = ad;
    debugPrint('${AdsInit.logTag}: native requesting ${AdConfig.nativeUnitId}');
    ad.load();
  }

  @override
  void initState() {
    super.initState();
    AdsInit.whenReady().then((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (!_loaded || ad == null || Billing.adsOff) return const SizedBox.shrink();
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 14),
      child: SizedBox(height: 300, child: AdWidget(ad: ad)),
    );
  }
}
