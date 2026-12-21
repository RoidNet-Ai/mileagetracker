import 'package:flutter_test/flutter_test.dart';
import 'package:mileagetracker/core/ads/ad_config.dart';
import 'package:mileagetracker/core/billing.dart';

/// Ads and the unlock both fail closed. Nothing here may ever decide that a
/// missing id means "use a test id and ship it", and nothing may open paid
/// content just because the store did not answer.
void main() {
  const testPublisher = 'ca-app-pub-3940256099942544';

  test('an empty ad id is not usable', () {
    expect(AdConfig.isUsable(''), isFalse);
    expect(AdConfig.isUsable('   '), isFalse);
  });

  test('a malformed ad id is not usable', () {
    expect(AdConfig.isUsable('ca-app-pub-123'), isFalse);
    expect(AdConfig.isUsable('not-an-ad-id'), isFalse);
    expect(AdConfig.isUsable('ca-app-pub-1234567890123456/1234567890'), isTrue);
  });

  test("Google's test publisher never ships without a proof build", () {
    // proofMode is a compile-time flag and is off in this test run.
    expect(AdConfig.isUsable('$testPublisher/1234567890'), isFalse);
    expect(AdConfig.isUsable('$testPublisher~3347511713'), isFalse);
  });

  test('the pinned ids are this app\'s real AdMob records', () {
    // Live read-back 2026-12-21: Android ~9732881054, iOS ~9990388588,
    // five units each. A test-publisher fallback would earn nothing.
    expect(AdConfig.isConfigured, isTrue);
    expect(AdConfig.androidAppId, endsWith('~9732881054'));
    expect(AdConfig.iosAppId, endsWith('~9990388588'));
    for (final id in [
      AdConfig.androidBannerUnitId,
      AdConfig.androidInterstitialUnitId,
      AdConfig.androidAppOpenUnitId,
      AdConfig.androidNativeUnitId,
      AdConfig.androidRewardedUnitId,
      AdConfig.iosBannerUnitId,
      AdConfig.iosInterstitialUnitId,
      AdConfig.iosAppOpenUnitId,
      AdConfig.iosNativeUnitId,
      AdConfig.iosRewardedUnitId,
    ]) {
      expect(AdConfig.isReal(id), isTrue, reason: id);
      expect(id, isNot(startsWith(testPublisher)));
    }
  });

  test('the unlock gate is closed until the store says otherwise', () {
    expect(Billing.isPro.value, isFalse);
    expect(Billing.gating, isTrue);
    expect(Billing.freeVehicles, 1);
  });
}
