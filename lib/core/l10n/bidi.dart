/// Wraps a value in Unicode isolates so a run in the other direction keeps its
/// own order inside a sentence of the opposite direction.
String bidiIsolated(String text) {
  if (text.isEmpty) return text;
  return '\u2068$text\u2069';
}

final RegExp _numberRun = RegExp(r'\d+(?:[.,:/-]\d+)+');

/// Keeps a number run (12.4, 2026-01-01, 07:40) in written order inside Arabic.
String bidiNumbers(String text) {
  if (text.isEmpty) return text;
  return text.replaceAllMapped(_numberRun, (m) => '\u2066${m[0]}\u2069');
}
