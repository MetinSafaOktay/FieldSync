/// Bidirectional text helpers for user-provided content.
///
/// Customer names, addresses and titles can be in any script. Shown inside an
/// Arabic (RTL) screen, a Latin string such as "Kuzey Market A.Ş." would have
/// its trailing punctuation moved to the wrong end. Isolating the string lets
/// it pick its own direction while alignment still follows the screen.
extension BidiIsolation on String {
  /// Direction detected from the first strong character (FSI … PDI).
  String get isolated => '\u2068$this\u2069';

  /// Always left-to-right, e.g. phone numbers and emails (LRI … PDI).
  String get isolatedLtr => '\u2066$this\u2069';
}
