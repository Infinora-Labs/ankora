/// Horizon submit that survives a 504 timeout without resending.
library;

import 'package:stellar_flutter_sdk/stellar_flutter_sdk.dart';

import 'wallet_error.dart';

/// Submits through Horizon. On a 504 "submission timeout" (the network may
/// still include it) it does NOT resend: it checks the transaction hash for
/// up to 60 s and returns as soon as it is in a ledger.
Future<String> submitAndConfirm(StellarSDK sdk, Transaction tx, Network net) async {
  final hash = Util.bytesToHex(tx.hash(net));
  try {
    final r = await sdk.submitTransaction(tx);
    if (!r.success) {
      final c = r.extras?.resultCodes;
      throw WalletError('err_send', '${c?.transactionResultCode} ${c?.operationsResultCodes ?? ''}'.trim());
    }
    return r.hash ?? hash;
  } on SubmitTransactionTimeoutResponseException {
    for (var i = 0; i < 40; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      try {
        final t = await sdk.transactions.transaction(hash);
        if (t.successful) return hash;
        throw WalletError('err_send', 'failed on ledger · $hash');
      } on ErrorResponse catch (e) {
        if (e.code != 404) rethrow; // 404 = not in a ledger yet
      }
    }
    throw WalletError('err_pending', hash);
  }
}

