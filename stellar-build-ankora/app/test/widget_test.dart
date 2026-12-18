// Keeps `flutter create` from generating its default counter test.
import 'package:ankora/i18n.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Hindi and English app names', () {
    expect(L10n('hi').t('app'), 'अंकोरा');
    expect(L10n('en').t('app'), 'Ankora');
  });

  test('v0.3 strings exist in both languages', () {
    for (final k in ['c_title', 'g_title', 'g_create', 'g_move', 'receive', 'swap', 'swap_btn', 'err_no_path', 'secs', 'max', 'paste']) {
      expect(L10n('hi').t(k), isNot(k));
      expect(L10n('en').t(k), isNot(k));
    }
  });
}
