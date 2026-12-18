// ONE-TIME testnet setup (own workflow): TINP test points + XLM/TINP pool.
// Fresh random keys; the issuer is locked afterwards (fixed supply) and no
// key is kept. Prints the issuer and pool ids for config.dart.
@Tags(['setup'])
library;

import 'package:ankora/g_account.dart';
import 'package:ankora/pools.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stellar_flutter_sdk/stellar_flutter_sdk.dart';

void main() {
  test('create TINP and seed the XLM/TINP pool', () async {
    final sdk = StellarSDK.TESTNET;
    final net = Network.TESTNET;
    final ops = GOps();

    Future<void> submit(KeyPair src, List<Operation> list) async {
      final acc = await sdk.accounts.account(src.accountId);
      var b = TransactionBuilder(acc);
      for (final o in list) {
        b = b.addOperation(o);
      }
      final tx = b.build()..sign(src, net);
      final r = await sdk.submitTransaction(tx);
      expect(r.success, isTrue, reason: '${r.extras?.resultCodes?.transactionResultCode} ${r.extras?.resultCodes?.operationsResultCodes}');
    }

    final issuer = KeyPair.random();
    final dist = KeyPair.random();
    await ops.openTestAccount(issuer.accountId);
    await ops.openTestAccount(dist.accountId);
    // more XLM for the distributor: open helpers with Friendbot and merge them in
    for (var i = 0; i < 4; i++) {
      final h = KeyPair.random();
      await ops.openTestAccount(h.accountId);
      await submit(h, [AccountMergeOperationBuilder(dist.accountId).build()]);
    }
    final tinp = Asset.createNonNativeAsset('TINP', issuer.accountId);
    await submit(dist, [ChangeTrustOperationBuilder(tinp, ChangeTrustOperationBuilder.MAX_LIMIT).build()]);
    await submit(issuer, [PaymentOperationBuilder(dist.accountId, tinp, '10000000').build()]);

    final id = poolIdFor(Asset.NATIVE, tinp);
    await submit(dist, [
      ChangeTrustOperationBuilder(AssetTypePoolShare(assetA: Asset.NATIVE, assetB: tinp), ChangeTrustOperationBuilder.MAX_LIMIT).build(),
      LiquidityPoolDepositOperationBuilder(
        liquidityPoolId: id,
        maxAmountA: '40000',
        maxAmountB: '400000',
        minPrice: '0.0990000',
        maxPrice: '0.1010000',
      ).build(),
    ]);
    // lock the issuer: no more TINP can ever be made
    await submit(issuer, [SetOptionsOperationBuilder().setMasterKeyWeight(0).build()]);

    final pool = await PoolOps(sdk: sdk).load(tinp);
    print('TINP_ISSUER=${issuer.accountId}');
    print('TINP_POOL=$id reserves ${pool.reserveA} XLM / ${pool.reserveB} TINP, shares ${pool.totalShares}');
    expect(pool.reserveA, closeTo(40000, 1));

    // our pool-id formula must match Horizon's for an existing pool (XLM/USDC)
    final usdc = await PoolOps(sdk: sdk).load(Assets.usdc);
    print('USDC_POOL=${usdc.id} reserves ${usdc.reserveA} XLM / ${usdc.reserveB} USDC');
  });
}
