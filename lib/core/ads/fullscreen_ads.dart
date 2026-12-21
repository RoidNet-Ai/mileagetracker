import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../billing.dart';
import 'ad_config.dart';
import 'ads_init.dart';

/// Interstitial and app-open placements, frequency-capped and pro-free.
///
/// Interstitial: only at a safe natural break (a trip just saved), every
/// 3 minutes, never on launch or on a button tap.
/// App open: only on a warm resume after at least 30 seconds in the
/// background, never on cold start, 4-hour expiry, and a 30-second
/// cooldown after any other fullscreen ad. Pro users get neither.
class FullscreenAds {
  FullscreenAds._();

  static InterstitialAd? _interstitial;
  static AppOpenAd? _appOpen;
  static DateTime? _appOpenLoadedAt;
  static DateTime? _lastInterstitialShownAt;
  static bool _showing = false;

  static bool get _eligible =>
      !kIsWeb && AdConfig.isConfigured && AdsInit.adsReady.value && !Billing.adsOff;

  static AdRequest get _request =>
      AdRequest(nonPersonalizedAds: true);

  static void preload() {
    if (!_eligible) return;
    _loadInterstitial();
    _loadAppOpen();
  }

  static void _loadInterstitial() {
    if (_interstitial != null || !_eligible) return;
    InterstitialAd.load(
      adUnitId: AdConfig.interstitialUnitId,
      request: _request,
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) { _interstitial = ad; debugPrint('${AdsInit.logTag}: interstitial loaded'); },
        onAdFailedToLoad: (error) => debugPrint(
            '${AdsInit.logTag}: interstitial load failed ${error.code}'),
      ),
    );
  }

  static void _loadAppOpen() {
    if (_appOpen != null || !_eligible) return;
    AppOpenAd.load(
      adUnitId: AdConfig.appOpenUnitId,
      request: _request,
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) {
          debugPrint('${AdsInit.logTag}: appOpen loaded');
          _appOpen = ad;
          _appOpenLoadedAt = DateTime.now();
        },
        onAdFailedToLoad: (error) => debugPrint(
            '${AdsInit.logTag}: appOpen load failed ${error.code}'),
      ),
    );
  }

  /// A safe natural break: a trip was just saved.
  static void maybeShowInterstitial() {
    if (!_eligible || _showing) return;
    final last = _lastInterstitialShownAt;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(minutes: 3)) {
      return;
    }
    final ad = _interstitial;
    if (ad == null) {
      _loadInterstitial();
      return;
    }
    _interstitial = null;
    _showing = true;
    _lastInterstitialShownAt = DateTime.now();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        AdsInit.lastFullscreenDismissedAt = DateTime.now();
        _showing = false;
        ad.dispose();
        _loadInterstitial();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        _showing = false;
        ad.dispose();
        _loadInterstitial();
      },
    );
    debugPrint('${AdsInit.logTag}: interstitial showing');
    ad.show();
  }

  /// Warm resume only; [backgroundFor] is how long the app was away.
  static void maybeShowAppOpen(Duration backgroundFor) {
    if (!_eligible || _showing) return;
    if (backgroundFor < const Duration(seconds: 30)) return;
    final dismissed = AdsInit.lastFullscreenDismissedAt;
    if (dismissed != null &&
        DateTime.now().difference(dismissed) < const Duration(seconds: 30)) {
      return;
    }
    final ad = _appOpen;
    final loadedAt = _appOpenLoadedAt;
    if (ad == null || loadedAt == null) {
      _loadAppOpen();
      return;
    }
    if (DateTime.now().difference(loadedAt) > const Duration(hours: 4)) {
      ad.dispose();
      _appOpen = null;
      _loadAppOpen();
      return;
    }
    _appOpen = null;
    _showing = true;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        AdsInit.lastFullscreenDismissedAt = DateTime.now();
        _showing = false;
        ad.dispose();
        _loadAppOpen();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        _showing = false;
        ad.dispose();
        _loadAppOpen();
      },
    );
    debugPrint('${AdsInit.logTag}: appOpen showing');
    ad.show();
  }
}
