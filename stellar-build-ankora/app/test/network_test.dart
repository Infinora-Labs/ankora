// Real Stellar TESTNET check of the G-account code (run in CI with
// `flutter test --tags network`; skipped by the normal unit-test run).
// Uses fresh random test keys every time; nothing secret.
@Tags(['network'])
library;

import 'package:ankora/chain.dart';
import 'package:ankora/config.dart';
import 'package:ankora/g_account.dart';
import 'package:ankora/pools.dart';
import 'package:ankora/wallet_error.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stellar_flutter_sdk/stellar_flutter_sdk.dart';

double xlm(GBalances b) => double.parse(b.xlm);

void main() {
  final ops = GOps();

  test('G: open, backup signer, G→G, G→C, C-token→G, recover, swap quote', () async {
    final a = KeyPair.random(), b = KeyPair.random(), backup = KeyPair.random();
    await ops.openTestAccount(a.accountId);
    await ops.openTestAccount(b.accountId);
    await ops.setSigner(key: a, account: a.accountId, signerId: backup.accountId);

    var sw = Stopwatch()..start();
    await ops.sendXlm(key: a, from: a.accountId, to: b.accountId, amount: '5');
    print('TIMING G→G classic payment: ${sw.elapsedMilliseconds} ms');

    sw = Stopwatch()..start();
    await ops.sendXlm(key: a, from: a.accountId, to: AnkoraConfig.webauthnVerifier, amount: '1');
    print('TIMING G→C token transfer: ${sw.elapsedMilliseconds} ms');

    final before = xlm(await ops.balances(b.accountId));
    sw = Stopwatch()..start();
    await ops.sacTransfer(key: a, from: a.accountId, to: b.accountId, stroops: BigInt.from(20000000));
    print('TIMING token transfer to a G address: ${sw.elapsedMilliseconds} ms');
    final after = xlm(await ops.balances(b.accountId));
    expect(after - before, closeTo(2, 0.0001), reason: 'XLM token sent to a G address lands in its balance');

    // Lost phone: backup key moves control to a new device key.
    final device = KeyPair.random();
    final found = await ops.recover(backup: backup, newDevice: device);
    expect(found, a.accountId);
    await ops.sendXlm(key: device, from: a.accountId, to: b.accountId, amount: '1');
    await expectLater(
      ops.sendXlm(key: a, from: a.accountId, to: b.accountId, amount: '1'),
      throwsA(anything),
      reason: 'the old phone key is switched off',
    );
    print('RECOVERY OK: new device key works, old key refused');

    final q = await ops.quote(from: Assets.xlm, to: Assets.usdc, amount: '10');
    print('SWAP QUOTE 10 XLM → USDC: ${q?.receive ?? 'no path on testnet right now'}');
    if (q != null) {
      sw = Stopwatch()..start();
      await GOps(treasury: '').swap(key: device, account: a.accountId, from: Assets.xlm, to: Assets.usdc, amount: '10');
      print('TIMING swap: ${sw.elapsedMilliseconds} ms');
      final bal = await ops.balances(a.accountId);
      print('After swap: ${bal.xlm} XLM, ${bal.usdc} USDC');

      // Ankora fee to a treasury in the same transaction (0.5 % here).
      final t = KeyPair.random();
      await ops.openTestAccount(t.accountId);
      final feeOps = GOps(treasury: t.accountId, feeBps: 50);
      final fq = await feeOps.quote(from: Assets.xlm, to: Assets.usdc, amount: '10');
      print('FEE QUOTE: fee ${fq?.fee} XLM, swapped ${fq?.swapped}, receive ${fq?.receive}');
      final before = double.parse((await ops.balances(t.accountId)).xlm);
      await feeOps.swap(key: device, account: a.accountId, from: Assets.xlm, to: Assets.usdc, amount: '10');
      final after = double.parse((await ops.balances(t.accountId)).xlm);
      print('TREASURY got ${(after - before).toStringAsFixed(7)} XLM');
      expect(after - before, closeTo(0.05, 0.0000001));

      // TINP pool: XLM → TINP (adds the trustline), then TINP → XLM (fee from XLM received)
      sw = Stopwatch()..start();
      await feeOps.swap(key: device, account: a.accountId, from: Assets.xlm, to: Assets.tinp, amount: '20');
      final tb = await ops.balances(a.accountId);
      print('TIMING swap XLM→TINP: ${sw.elapsedMilliseconds} ms, got ${tb.tinp} TINP');
      final t1 = double.parse((await ops.balances(t.accountId)).xlm);
      final tq = await feeOps.quote(from: Assets.tinp, to: Assets.xlm, amount: '50');
      print('QUOTE 50 TINP → ${tq?.receive} XLM (fee ${tq?.fee} XLM)');
      await feeOps.swap(key: device, account: a.accountId, from: Assets.tinp, to: Assets.xlm, amount: '50');
      final t2 = double.parse((await ops.balances(t.accountId)).xlm);
      print('TREASURY got ${(t2 - t1).toStringAsFixed(7)} XLM from TINP→XLM');
      expect(t2 - t1, greaterThan(0));

      // send TINP G→G: blocked without trustline, works after it
      final r2 = KeyPair.random();
      await ops.openTestAccount(r2.accountId);
      await expectLater(
        ops.sendAsset(key: device, from: a.accountId, to: r2.accountId, asset: Assets.tinp, amount: '5'),
        throwsA(isA<WalletError>().having((e) => e.key, 'key', 'err_no_trust')),
      );
      await ops.ensureTrust(key: r2, account: r2.accountId, asset: Assets.tinp);
      await ops.sendAsset(key: device, from: a.accountId, to: r2.accountId, asset: Assets.tinp, amount: '5');
      print('SEND TINP G→G OK: ${(await ops.balances(r2.accountId)).tinp} TINP');
      final hist = await gHistory(ops.sdk, a.accountId);
      print('HISTORY with memo join: ${hist.length} items, kinds ${hist.map((h) => h.kind.name).toSet()}');

      // pool deposit + withdraw from the G account
      final pops = PoolOps(sdk: ops.sdk);
      var pool = await pops.load(Assets.tinp);
      await pops.deposit(key: device, account: a.accountId, pool: pool, xlm: '2');
      pool = await pops.load(Assets.tinp);
      final pos = await pops.position(a.accountId, pool);
      print('POOL position: ${pos.shares} shares = ${pos.valueA} XLM + ${pos.valueB} TINP');
      expect(pos.valueA, closeTo(2, 0.05));
      await pops.withdraw(key: device, account: a.accountId, pool: pool, percent: 100);
      final pos2 = await pops.position(a.accountId, await pops.load(Assets.tinp));
      print('POOL after withdraw: ${pos2.shares} shares');
      expect(pos2.shares, 0);

      // "Move to smart wallet": send ALL spendable XLM (after Stellar's reserve) G → C
      final gb = await ops.balances(a.accountId);
      print('RESERVE: balance ${gb.xlm}, locked ${gb.reserve}, spendable ${gb.spendableXlm}');
      await ops.sendXlm(key: device, from: a.accountId, to: AnkoraConfig.webauthnVerifier, amount: gb.spendableXlm);
      final left = await ops.balances(a.accountId);
      print('MOVE ALL OK: left ${left.xlm} XLM (reserve ${left.reserve})');
    }
  });

  test('history (G via Horizon, C via RPC events), token info, prices', () async {
    final a = KeyPair.random(), b = KeyPair.random();
    await ops.openTestAccount(a.accountId);
    await ops.openTestAccount(b.accountId);
    await ops.sendXlm(key: a, from: a.accountId, to: b.accountId, amount: '3');
    await ops.sendXlm(key: a, from: a.accountId, to: AnkoraConfig.webauthnVerifier, amount: '1');

    final gh = await gHistory(ops.sdk, a.accountId);
    print('G HISTORY: ${gh.length} items: ${gh.map((h) => '${h.kind.name} ${h.amount} ${h.asset} ${h.hash.substring(0, 8)}').join(' | ')}');
    expect(gh.any((h) => h.kind == TxKind.sent && h.amount.startsWith('3')), isTrue);
    expect(gh.every((h) => h.hash.length == 64), isTrue, reason: 'full hashes');

    final reader = ChainReader();
    final ch = await cHistory(reader.rpc, AnkoraConfig.webauthnVerifier);
    print('C HISTORY (verifier contract): ${ch.length} items, newest: ${ch.isEmpty ? '-' : '${ch.first.kind.name} ${ch.first.amount} from ${ch.first.other}'}');
    expect(ch.isNotEmpty && ch.first.kind == TxKind.received && ch.first.other == a.accountId, isTrue, reason: 'newest first');

    var sw = Stopwatch()..start();
    final bal = await reader.balance(AnkoraConfig.nativeToken, a.accountId);
    print('TIMING read balance: ${sw.elapsedMilliseconds} ms (${bal} stroops)');

    final usdc = ChainReader.usdcContract();
    final info = await reader.tokenInfo(usdc);
    print('TOKEN $usdc → ${info.symbol} / ${info.decimals} decimals');
    expect(info.decimals, 7);

    final p = await Prices.fetch();
    print('PRICES: ${p == null ? 'unavailable' : 'XLM ₹${p.xlmInr} USD ${p.xlmUsd} EUR ${p.xlmIn('EUR')} JPY ${p.xlmIn('JPY')} 24h ${p.xlmChange('INR')}%, USDC ₹${p.usdcInr}'}');
  });
}
