import 'package:ankora/amounts.dart';
import 'package:ankora/i18n.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formatStroops', () {
    expect(formatStroops(BigInt.from(10000000)), '1');
    expect(formatStroops(BigInt.from(123456789)), '12.3456789');
    expect(formatStroops(BigInt.from(5000000)), '0.5');
    expect(formatStroops(BigInt.zero), '0');
  });

  test('toStroops', () {
    expect(toStroops('1.5'), BigInt.from(15000000));
    expect(toStroops('10'), BigInt.from(100000000));
    expect(toStroops('0.0000001'), BigInt.one);
  });

  test('checkAmount', () {
    expect(checkAmount(''), 'amount_empty');
    expect(checkAmount('abc'), 'amount_bad');
    expect(checkAmount('-1'), 'amount_bad');
    expect(checkAmount('1.12345678'), 'amount_decimals');
    expect(checkAmount('0'), 'amount_zero');
    expect(checkAmount('5', available: BigInt.from(10000000)), 'amount_more');
    expect(checkAmount('0.5', available: BigInt.from(10000000)), isNull);
  });

  test('every error key has Hindi and English', () {
    for (final k in ['amount_empty', 'amount_bad', 'amount_decimals', 'amount_zero', 'amount_more',
        'err_address', 'err_self', 'err_cancelled', 'err_passkey', 'err_no_wallet', 'err_send', 'err_network', 'err_no_account']) {
      expect(L10n('hi').t(k), isNot(k));
      expect(L10n('en').t(k), isNot(k));
    }
  });
}
