// Keeps `flutter create` from generating its default counter test.
import 'package:ankora/i18n.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Hindi and English app names', () {
    expect(L10n('hi').t('app'), 'अंकोरा');
    expect(L10n('en').t('app'), 'Ankora');
  });
}
