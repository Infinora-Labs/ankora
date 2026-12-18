// ONE-TIME: deploy the Stellar Asset Contract (SAC) for TINP on testnet, so
// smart wallets (C…) can hold and send TINP. Anyone may deploy a SAC; it has
// no admin power beyond the (locked) issuer.
@Tags(['setup'])
library;

import 'package:ankora/chain.dart';
import 'package:ankora/config.dart';
import 'package:ankora/g_account.dart';
import 'package:ankora/pools.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stellar_flutter_sdk/stellar_flutter_sdk.dart';

void main() {
  test('deploy TINP SAC', () async {
    final rpc = SorobanServer(AnkoraConfig.rpcUrl);
    final id = Assets.tinp.contractId(Network.TESTNET);
    try {
      final info = await ChainReader(rpc: rpc).tokenInfo(id);
      print('TINP_SAC=$id already deployed (${info.symbol})');
      return;
    } catch (_) {}
    final ops = GOps();
    final kp = KeyPair.random();
    await ops.openTestAccount(kp.accountId);
    final acc = await ops.load(kp.accountId);
    final tx = TransactionBuilder(acc!)
        .addOperation(InvokeHostFuncOpBuilder(DeploySACWithAssetHostFunction(Assets.tinp)).build())
        .build();
    final sim = await rpc.simulateTransaction(SimulateTransactionRequest(tx));
    expect(sim.resultError, isNull, reason: sim.resultError);
    tx.sorobanTransactionData = sim.transactionData;
    tx.addResourceFee(sim.minResourceFee ?? 0);
    tx.setSorobanAuth(sim.sorobanAuth);
    tx.sign(kp, Network.TESTNET);
    final sent = await rpc.sendTransaction(tx);
    final got = await rpc.pollTransaction(sent.hash!, maxAttempts: 60, sleepStrategy: (_) => const Duration(seconds: 1));
    expect(got.status, GetTransactionResponse.STATUS_SUCCESS);
    final info = await ChainReader(rpc: rpc).tokenInfo(id);
    print('TINP_SAC=$id deployed (${info.symbol}, ${info.decimals} decimals)');
    print('USDC_SAC=${Assets.usdc.contractId(Network.TESTNET)}');
  });
}
