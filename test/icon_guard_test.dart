import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

// Regression guard (2026-12-21): build 3 shipped the default Flutter
// AppIcon set on iOS while Android had the real road icon, so App Store
// Connect showed the Flutter logo. Every iOS icon must be the approved
// road icon (store/art/icon_512.png), never the Flutter template icon.
void main() {
  const dir = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
  // FNV-1a 64 of the default Flutter 1024 marketing icon shipped in build 3.
  final defaultFlutter1024Fnv = BigInt.parse('3595753017437943552');

  BigInt fnv1a(List<int> bytes) {
    var hash = BigInt.parse('14695981039346656037');
    final prime = BigInt.parse('1099511628211');
    final mask = (BigInt.one << 64) - BigInt.one;
    for (final b in bytes) {
      hash = ((hash ^ BigInt.from(b)) * prime) & mask;
    }
    return hash;
  }

  (int, int, int) pngInfo(List<int> bytes) {
    expect(bytes.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10],
        reason: 'not a PNG');
    final data = ByteData.sublistView(Uint8List.fromList(bytes));
    return (data.getUint32(16), data.getUint32(20), bytes[25]);
  }

  test('iOS marketing icon is the real icon, not default Flutter', () {
    final file = File('$dir/Icon-App-1024x1024@1x.png');
    expect(file.existsSync(), isTrue);
    final bytes = file.readAsBytesSync();
    final (w, h, colorType) = pngInfo(bytes);
    expect((w, h), (1024, 1024));
    expect(colorType, isNot(anyOf(4, 6)), reason: 'marketing icon has alpha');
    expect(bytes.length, greaterThan(50000),
        reason: 'suspiciously small: default Flutter icon is ~11 KB');
    expect(fnv1a(bytes), isNot(defaultFlutter1024Fnv),
        reason: 'default Flutter icon must never ship again');
  });

  test('every AppIcon file exists at its declared pixel size', () {
    const expected = {
      'Icon-App-20x20@1x.png': 20,
      'Icon-App-20x20@2x.png': 40,
      'Icon-App-20x20@3x.png': 60,
      'Icon-App-29x29@1x.png': 29,
      'Icon-App-29x29@2x.png': 58,
      'Icon-App-29x29@3x.png': 87,
      'Icon-App-40x40@1x.png': 40,
      'Icon-App-40x40@2x.png': 80,
      'Icon-App-40x40@3x.png': 120,
      'Icon-App-60x60@2x.png': 120,
      'Icon-App-60x60@3x.png': 180,
      'Icon-App-76x76@1x.png': 76,
      'Icon-App-76x76@2x.png': 152,
      'Icon-App-83.5x83.5@2x.png': 167,
      'Icon-App-1024x1024@1x.png': 1024,
    };
    for (final e in expected.entries) {
      final file = File('$dir/${e.key}');
      expect(file.existsSync(), isTrue, reason: '${e.key} missing');
      final (w, h, _) = pngInfo(file.readAsBytesSync());
      expect((w, h), (e.value, e.value), reason: e.key);
    }
  });

  test('in-app icon asset is not empty and Android icon exists', () {
    expect(File('assets/icon/app_icon.png').lengthSync(),
        greaterThan(50000));
    expect(
        File('android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png')
            .lengthSync(),
        greaterThan(10000));
  });
}
