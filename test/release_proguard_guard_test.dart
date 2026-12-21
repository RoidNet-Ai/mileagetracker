import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Release R8 must keep the reflective WorkManager/Room surface, or the
/// app dies on open before Dart starts (run 50802312515).
void main() {
  test('proguard keeps WorkManager, Room and RevenueCat', () {
    final rules = File('android/app/proguard-rules.pro').readAsStringSync();
    expect(rules, contains('-keep class androidx.work.**'));
    expect(rules, contains('androidx.room.RoomDatabase'));
    expect(rules, contains('-keep class com.revenuecat.**'));
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('proguard-rules.pro'));
  });
}
