/// Error with an i18n key and an optional technical detail.
library;

class WalletError implements Exception {
  WalletError(this.key, [this.detail]);

  /// i18n key, e.g. 'err_cancelled'.
  final String key;
  final String? detail;

  @override
  String toString() => 'WalletError($key${detail == null ? '' : ': $detail'})';
}
