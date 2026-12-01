import 'package:fieldsync/core/l10n/bidi.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('isolated wraps in first-strong isolate', () {
    expect('Kuzey Market A.Ş.'.isolated, '\u2068Kuzey Market A.Ş.\u2069');
  });

  test('isolatedLtr forces left-to-right', () {
    expect('+90 212 555'.isolatedLtr, '\u2066+90 212 555\u2069');
  });
}
