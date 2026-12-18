import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mileagetracker/core/l10n/bidi.dart';
import 'package:mileagetracker/core/l10n/strings.dart';

/// Renders the same caption four ways in Arabic, so the bracket order can be
/// seen rather than argued about:
///
///   flutter test tool/bidi_probe_test.dart --update-goldens
Future<void> _loadFonts() async {
  for (final entry in {
    'Noto Sans': [
      'assets/fonts/noto/NotoSans-Regular.ttf',
      'assets/fonts/noto/NotoSans-Bold.ttf',
    ],
    'Almarai': [
      'assets/fonts/almarai/Almarai-Regular.ttf',
      'assets/fonts/almarai/Almarai-Bold.ttf',
    ],
  }.entries) {
    final loader = FontLoader(entry.key);
    for (final path in entry.value) {
      loader.addFont(rootBundle.load(path));
    }
    await loader.load();
  }
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('four ways to write the unit beside the label', (tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    const label = 'المسافة';
    const unit = 'ميل';
    final variants = <String>[
      '$label ($unit)',
      '$label ${bidiIsolated('($unit)')}',
      '$label ${bidiIsolated(unit)}',
      '$label · $unit',
      '$label\u200F (\u200F$unit\u200F)',
    ];

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: Strings.supported.map(Locale.new).toList(),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          backgroundColor: const Color(0xFFF7F4EE),
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < variants.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Text(
                        variants[i],
                        textDirection: TextDirection.rtl,
                        style: const TextStyle(
                          fontFamily: 'Almarai',
                          fontSize: 30,
                          color: Color(0xFF1F3A5F),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../test/shots/bidi_probe.png'),
    );
  });
}
