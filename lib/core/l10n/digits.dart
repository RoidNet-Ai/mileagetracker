/// Latin digits (0-9) in every language, Arabic included. Content that arrives
/// with Arabic-Indic digits is rewritten, so no screen and no exported report
/// ever shows them. The table is written as escapes on purpose: the guard test
/// fails on an Arabic-Indic digit anywhere in lib/, this file included.
const List<String> arabicIndicDigits = [
  '\u0660',
  '\u0661',
  '\u0662',
  '\u0663',
  '\u0664',
  '\u0665',
  '\u0666',
  '\u0667',
  '\u0668',
  '\u0669',
];

/// Rewrites Arabic-Indic digits and the Arabic decimal separator to Latin.
String latinDigits(String text) {
  if (text.isEmpty) return text;
  final buffer = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    final idx = arabicIndicDigits.indexOf(char);
    if (idx >= 0) {
      buffer.write('$idx');
    } else if (char == '\u066B') {
      buffer.write('.');
    } else if (char == '\u066C') {
      buffer.write(',');
    } else {
      buffer.write(char);
    }
  }
  return buffer.toString();
}

/// A number a person typed, on whatever keyboard their phone was set to.
///
/// An Arabic keyboard offers ٤٥٬٥ and a Turkish or German one offers 45,5;
/// both are the same reading. Without this, the digits are shown in the field
/// and the value behind them is null, which is the quietest way to lose a
/// number: the driver sees what they typed and the log stores nothing.
double? parseDecimal(String text) {
  final cleaned = latinDigits(text)
      .replaceAll('\u00A0', '')
      .replaceAll(' ', '')
      .replaceAll(',', '.');
  return double.tryParse(cleaned);
}
