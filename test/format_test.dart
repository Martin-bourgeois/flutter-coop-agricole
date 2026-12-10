import 'package:coop_agricole/screens/format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formatXof sépare les milliers', () {
    expect(formatXof(0), '0 F CFA');
    expect(formatXof(950), '950 F CFA');
    expect(formatXof(15000), '15 000 F CFA');
    expect(formatXof(1250000), '1 250 000 F CFA');
  });
}
