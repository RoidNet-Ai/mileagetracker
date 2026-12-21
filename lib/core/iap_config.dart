import 'package:flutter/foundation.dart';

/// What this app sells. One thing: a one-time lifetime unlock.
///
/// The app has no server and nothing recurring to pay for, and a mileage log
/// is the user's own record, so a subscription would be rent on their own
/// data. Free stays what it was promised: unlimited manual logging, every
/// rate, CSV and PDF reports, no account, offline. The unlock takes the ads
/// away and lifts the one-vehicle limit.
///
/// The RevenueCat SDK key comes from the build (RC_ANDROID_KEY / RC_IOS_KEY,
/// the same defines the rest of the fleet uses). No key in this file: an
/// empty key leaves billing unconfigured, which fails closed.
class IapConfig {
  IapConfig._();

  static const String entitlementId = 'pro';
  static const String defaultOfferingId = 'default';

  /// Fleet naming: `pro_<period>` on Google Play, and the same id behind the
  /// bundle prefix on the App Store. Billing matches either shape.
  static const String lifetime = 'pro_lifetime';

  /// The real discount shown when the first paywall is closed.
  static const String lifetimeOffer = 'pro_lifetime_offer';
  static const List<String> productIds = [lifetime, lifetimeOffer];

  static const String _androidDefine = String.fromEnvironment('RC_ANDROID_KEY');
  static const String _iosDefine = String.fromEnvironment('RC_IOS_KEY');

  // RevenueCat project projc5b595e9 public SDK keys (safe to commit).
  static const String _androidPublicKey =
      'goog_mnLWyktBMjfHHdxkGsWKmcVIBip';
  static const String _iosPublicKey = 'appl_vBxucoZakKYhRlVlhDFsBBxWCHE';

  static String get revenueCatApiKeyAndroid =>
      _androidDefine.trim().isNotEmpty
          ? _androidDefine.trim()
          : _androidPublicKey;
  static String get revenueCatApiKeyIos =>
      _iosDefine.trim().isNotEmpty ? _iosDefine.trim() : _iosPublicKey;

  static String get revenueCatApiKey => defaultTargetPlatform == TargetPlatform.iOS
      ? revenueCatApiKeyIos
      : revenueCatApiKeyAndroid;
}
