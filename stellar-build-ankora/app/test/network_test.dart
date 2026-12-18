// Real Stellar TESTNET check of the G-account code (run in CI with
// `flutter test --tags network`; skipped by the normal unit-test run).
// Uses fresh random test keys every time; nothing secret.
@Tags(['network'])
library;

import 'package:ankora/chain.dart';
import 'package:ankora/config.dart';
import 'package:ankora/g_account.dart';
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

    final q = await ops.quote(xlmToUsdc: true, amount: '10');
    print('SWAP QUOTE 10 XLM → USDC: ${q ?? 'no path on testnet right now'}');
    if (q != null) {
      sw = Stopwatch()..start();
      await ops.swap(key: device, account: a.accountId, xlmToUsdc: true, amount: '10');
      print('TIMING swap: ${sw.elapsedMilliseconds} ms');
      final bal = await ops.balances(a.accountId);
      print('After swap: ${bal.xlm} XLM, ${bal.usdc} USDC');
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
    // debug: raw getEvents variants
    final latest = (await reader.rpc.getLatestLedger()).sequence ?? 0;
    final tr = XdrSCVal.forSymbol('transfer').toBase64EncodedXdrString();
    final me = XdrSCVal.forAddressStrKey(AnkoraConfig.webauthnVerifier).toBase64EncodedXdrString();
    for (final v in <String, List<String>?>{
      'none': null,
      '4seg': [tr, '*', me, '*'],
      '3seg': [tr, '*', me],
      'dstar': [tr, '*', me, '**'],
    }.entries) {
      try {
        final r = await reader.rpc.getEvents(GetEventsRequest(
          startLedger: latest - 200,
          filters: [EventFilter(type: 'contract', contractIds: [AnkoraConfig.nativeToken], topics: v.value == null ? null : [TopicFilter(v.value!)])],
          paginationOptions: PaginationOptions(limit: 100),
        ));
        final evs = r.events ?? [];
        print('EVENTS ${v.key}: err=${r.error?.message} count=${evs.length} sampleTopics=${evs.isEmpty ? '-' : evs.last.topic.length}');
      } catch (e) {
        print('EVENTS ${v.key}: exception $e');
      }
    }
    for (final back in [110000, 17000, 2000]) {
      try {
        final r = await reader.rpc.getEvents(GetEventsRequest(startLedger: latest - back, filters: [EventFilter(type: 'contract', contractIds: [AnkoraConfig.nativeToken], topics: [TopicFilter([tr, '*', me, '*'])])], paginationOptions: PaginationOptions(limit: 5)));
        print('WINDOW $back: err=${r.error?.message} count=${r.events?.length}');
      } catch (e) {
        print('WINDOW $back: exception $e');
      }
    }
    final ch = await cHistory(reader.rpc, AnkoraConfig.webauthnVerifier);
    print('C HISTORY (verifier contract): ${ch.length} items, newest: ${ch.isEmpty ? '-' : '${ch.first.kind.name} ${ch.first.amount} from ${ch.first.other}'}');
    expect(ch.any((h) => h.kind == TxKind.received && h.other == a.accountId), isTrue);

    var sw = Stopwatch()..start();
    final bal = await reader.balance(AnkoraConfig.nativeToken, a.accountId);
    print('TIMING read balance: ${sw.elapsedMilliseconds} ms (${bal} stroops)');

    final usdc = ChainReader.usdcContract();
    final info = await reader.tokenInfo(usdc);
    print('TOKEN $usdc → ${info.symbol} / ${info.decimals} decimals');
    expect(info.decimals, 7);

    final p = await Prices.fetch();
    print('PRICES: ${p == null ? 'unavailable' : 'XLM ₹${p.xlmInr} \$${p.xlmUsd}, USDC ₹${p.usdcInr}'}');
  });
}
