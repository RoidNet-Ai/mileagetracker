import 'package:flutter_test/flutter_test.dart';
import 'package:mileagetracker/core/l10n/strings.dart';

/// Play policy: before the runtime prompt, the prominent disclosure must say
/// location is accessed in the background even when the app is closed or not
/// in use, and why. The switch text once only mentioned battery, so the
/// background-location declaration could not be honestly completed.
void main() {
  test('tracking disclosure states background location, app closed', () {
    final required = <String, List<String>>{
      'en': ['location in the background', 'app is closed or not in use'],
      'ar': ['موقعك في الخلفية', 'مغلقًا أو غير مستخدم'],
      'tr': ['arka planda', 'kapalı veya kullanılmıyorken'],
      'de': ['Standort im Hintergrund', 'geschlossen ist oder nicht verwendet'],
    };
    for (final entry in required.entries) {
      final text = Strings(entry.key).t('trackingCost');
      for (final phrase in entry.value) {
        expect(text.contains(phrase), isTrue,
            reason: '${entry.key} trackingCost missing "$phrase": $text');
      }
    }
  });
}
