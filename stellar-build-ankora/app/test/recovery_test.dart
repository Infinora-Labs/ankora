import 'package:ankora/recovery_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('groupKey makes blocks of 4, 4 blocks per line', () {
    expect(groupKey('ABCDEFGH'), 'ABCD EFGH');
    expect(groupKey('ABCDEFGHIJKLMNOPQR'), 'ABCD EFGH IJKL MNOP\nQR');
  });
}
