import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import '../billing.dart';
import 'ad_config.dart';
import 'ads_init.dart';

/// The app's banner, at the bottom of the main screen.
///
/// It collapses to nothing until an ad has actually loaded, so a build with
/// ads off, no consent, no fill or no network leaves no empty box behind. Only
/// the Banner placement is used.
class BannerAdBar extends StatefulWidget {
  const BannerAdBar({super.key});

  @override
  State<BannerAdBar> createState() => _BannerAdBarState();
}

class _BannerAdBarState extends State<BannerAdBar> {
  BannerAd? _ad;
  bool _loaded = false;
  bool _requested = false;
  Timer? _retry;

  Future<void> _load() async {
    if (_requested || !mounted || kIsWeb || Billing.adsOff) return;
    _requested = true;
    try {
      // A fixed 320x50 banner, not an anchored adaptive one. The adaptive size
      // comes from a platform call made before the request, and a device run that
      // drew no ad also logged nothing at all after ready: exactly what a call
      // that hangs or throws there looks like from the outside. A fixed size has
      // nothing to hang on.
      const chosen = AdSize.banner;
      final ad = BannerAd(
        adUnitId: AdConfig.bannerUnitId,
        size: chosen,
        request: AdRequest(nonPersonalizedAds: true),
        listener: BannerAdListener(
          onAdLoaded: (_) {
            debugPrint(
              '${AdsInit.logTag}: banner loaded ${_ad?.size.width}x${_ad?.size.height}',
            );
            if (mounted) setState(() => _loaded = true);
          },
          onAdFailedToLoad: (ad, error) {
            debugPrint(
              '${AdsInit.logTag}: banner ${error.code} ${error.message}',
            );
            ad.dispose();
            if (mounted && _loaded) setState(() => _loaded = false);
            _ad = null;
            _requested = false;
            // One quiet retry: a transient no-fill must not leave the
            // placement dead for the whole session.
            _retry?.cancel();
            _retry = Timer(const Duration(seconds: 30), () {
              if (mounted && !_loaded) _load();
            });
          },
        ),
      );
      _ad = ad;
      debugPrint(
        '${AdsInit.logTag}: banner requesting ${AdConfig.bannerUnitId}',
      );
      await ad.load();
    } catch (e) {
      debugPrint('${AdsInit.logTag}: banner load threw $e');
    }
  }

  @override
  void dispose() {
    _retry?.cancel();
    _ad?.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // Awaited, not listened for: the device run showed the flag going true
    // while the banner sat at nothing, so the banner waits on a Future.
    AdsInit.whenReady().then((_) {
      if (mounted) _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (!_loaded || ad == null || Billing.adsOff) {
      return const SizedBox.shrink();
    }
    // Centred above the bottom navigation bar (the shell places this
    // widget over the NavigationBar, never under it).
    return Semantics(
      label: 'banner-ad',
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.only(top: 2, bottom: 2),
        child: SizedBox(
          width: ad.size.width.toDouble(),
          height: ad.size.height.toDouble(),
          child: AdWidget(ad: ad),
        ),
      ),
    );
  }
}
