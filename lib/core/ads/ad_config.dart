import 'package:flutter/foundation.dart';

/// The AdMob identifiers this app is wired to, pinned in code.
///
/// Real ids only: a build that fell back to Google's test publisher looks
/// wired, serves nothing and earns nothing. These are this app's own manual
/// AdMob records (Android + iOS, five units each), read back live on
/// 2026-12-21. They are not yet linked to a store listing (AdMob
/// appApprovalState ACTION_REQUIRED), so fill may be limited until they are
/// linked after publication; the ids themselves are real.
class AdConfig {
  AdConfig._();

  static const String testPublisher = 'ca-app-pub-3940256099942544';

  // App records: mileagetracker (manual, unlinked).
  static const String androidAppId = 'ca-app-pub-1953373847953177~9732881054';
  static const String iosAppId = 'ca-app-pub-1953373847953177~9990388588';

  static const String androidBannerUnitId =
      'ca-app-pub-1953373847953177/3616551929';
  static const String iosBannerUnitId =
      'ca-app-pub-1953373847953177/4209091633';
  static const String androidRewardedUnitId =
      'ca-app-pub-1953373847953177/5793636040';
  static const String iosRewardedUnitId =
      'ca-app-pub-1953373847953177/4234985670';
  static const String androidInterstitialUnitId =
      'ca-app-pub-1953373847953177/3113475690';
  static const String iosInterstitialUnitId =
      'ca-app-pub-1953373847953177/2951850280';
  static const String androidAppOpenUnitId =
      'ca-app-pub-1953373847953177/7120682667';
  static const String iosAppOpenUnitId =
      'ca-app-pub-1953373847953177/4097410999';
  static const String androidNativeUnitId =
      'ca-app-pub-1953373847953177/1972297767';
  static const String iosNativeUnitId =
      'ca-app-pub-1953373847953177/5719971081';

  /// Non-personalized ads only. This app never tracks, never asks ATT.
  static bool nonPersonalized = true;

  static bool get isIos => defaultTargetPlatform == TargetPlatform.iOS;
  static String get appId => isIos ? iosAppId : androidAppId;
  static String get bannerUnitId =>
      isIos ? iosBannerUnitId : androidBannerUnitId;
  static String get rewardedUnitId =>
      isIos ? iosRewardedUnitId : androidRewardedUnitId;
  static String get interstitialUnitId =>
      isIos ? iosInterstitialUnitId : androidInterstitialUnitId;
  static String get appOpenUnitId =>
      isIos ? iosAppOpenUnitId : androidAppOpenUnitId;
  static String get nativeUnitId =>
      isIos ? iosNativeUnitId : androidNativeUnitId;

  /// Capture builds run with ads off: a store screenshot may not carry an ad.
  static const bool captureMode =
      bool.fromEnvironment('CAPTURE_MODE') && !kReleaseMode;

  static bool get isConfigured =>
      !captureMode &&
      isReal(androidAppId) &&
      isReal(iosAppId) &&
      isReal(androidBannerUnitId) &&
      isReal(iosBannerUnitId) &&
      isReal(androidRewardedUnitId) &&
      isReal(iosRewardedUnitId) &&
      isReal(androidInterstitialUnitId) &&
      isReal(iosInterstitialUnitId) &&
      isReal(androidAppOpenUnitId) &&
      isReal(iosAppOpenUnitId) &&
      isReal(androidNativeUnitId) &&
      isReal(iosNativeUnitId);

  static final RegExp _shape = RegExp(r'^ca-app-pub-\d{16}[~/]\d+$');

  static bool isReal(String id) =>
      _shape.hasMatch(id) && !id.startsWith(testPublisher);

  /// Kept for existing callers/tests.
  static bool isUsable(String id) => isReal(id);
  static const bool proofMode = false;
}
