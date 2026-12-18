/// v0.4 — read-only chain helpers (no keys, no prompts), so CI can test them:
/// token balances and names, live market prices, and transaction history.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:stellar_flutter_sdk/stellar_flutter_sdk.dart';

import 'config.dart';
import 'wallet_error.dart';

/// A Soroban token (SEP-41 / Stellar Asset Contract) shown in the wallet.
class TokenInfo {
  TokenInfo(this.contract, this.symbol, this.decimals);
  final String contract;
  final String symbol;
  final int decimals;

  Map<String, Object> toJson() => {'c': contract, 's': symbol, 'd': decimals};
  static TokenInfo fromJson(Map<String, dynamic> j) => TokenInfo(j['c'] as String, j['s'] as String, j['d'] as int);
}

class ChainReader {
  ChainReader({SorobanServer? rpc}) : rpc = rpc ?? SorobanServer(AnkoraConfig.rpcUrl);

  final SorobanServer rpc;

  /// Simulates a read-only contract call. The source is the all-zero key
  /// (no account needed), so this costs one RPC round trip.
  Future<XdrSCVal?> read(String contract, String fn, List<XdrSCVal> args) async {
    final src = Account(SACClient.READ_ONLY_SOURCE_ACCOUNT_ID, BigInt.zero);
    final f = XdrHostFunction.forInvokingContractWithArgs(
      XdrInvokeContractArgs(XdrSCAddress.forContractId(contract), fn, args),
    );
    final tx = TransactionBuilder(src).addOperation(InvokeHostFunctionOperation(HostFunction.fromXdr(f))).build();
    final sim = await rpc.simulateTransaction(SimulateTransactionRequest(tx));
    if (sim.error != null || sim.resultError != null) {
      throw WalletError('err_network', sim.resultError ?? sim.error?.message);
    }
    return sim.results?.first.resultValue;
  }

  static BigInt i128(XdrSCVal? v) {
    final p = v?.i128;
    if (p == null) return BigInt.zero;
    return (p.hi.int64 << 64) + p.lo.uint64;
  }

  /// Balance of [holder] (G… or C…) in the token's base units.
  Future<BigInt> balance(String token, String holder) async =>
      i128(await read(token, 'balance', <XdrSCVal>[XdrSCVal.forAddressStrKey(holder)]));

  /// Name and decimals of a token contract; throws if it is not a token.
  Future<TokenInfo> tokenInfo(String contract) async {
    final s = (await read(contract, 'symbol', const <XdrSCVal>[]))?.toNative();
    final d = (await read(contract, 'decimals', const <XdrSCVal>[]))?.toNative();
    if (s is! String || d is! int) throw WalletError('err_not_token');
    return TokenInfo(contract, s, d);
  }

  /// Testnet USDC as a Soroban token (its Stellar Asset Contract).
  static String usdcContract() =>
      Asset.createNonNativeAsset(AnkoraConfig.usdcCode, AnkoraConfig.usdcIssuer).contractId(Network.TESTNET);
}

// ---------------------------------------------------------------------------
// Live market prices (public CoinGecko API, no key). Mainnet market prices —
// testnet coins themselves are worth nothing.
// ---------------------------------------------------------------------------

class Prices {
  Prices(this.xlmInr, this.xlmUsd, this.usdcInr);
  final double xlmInr;
  final double xlmUsd;
  final double usdcInr;

  static Future<Prices?> fetch({http.Client? client}) async {
    final c = client ?? http.Client();
    try {
      final r = await c
          .get(Uri.parse('https://api.coingecko.com/api/v3/simple/price?ids=stellar,usd-coin&vs_currencies=inr,usd'))
          .timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return null;
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      final x = j['stellar'] as Map<String, dynamic>;
      final u = j['usd-coin'] as Map<String, dynamic>;
      return Prices((x['inr'] as num).toDouble(), (x['usd'] as num).toDouble(), (u['inr'] as num).toDouble());
    } catch (_) {
      return null;
    } finally {
      if (client == null) c.close();
    }
  }
}

// ---------------------------------------------------------------------------
// History
// ---------------------------------------------------------------------------

enum TxKind { sent, received, swap, opened, other }

class HistoryItem {
  HistoryItem({
    required this.kind,
    required this.amount,
    required this.asset,
    required this.hash,
    required this.time,
    this.other,
    this.extra,
  });

  final TxKind kind;
  final String amount;
  final String asset;
  final String hash; // full transaction hash
  final String time; // ISO text from the network
  final String? other; // counterparty address
  final String? extra; // e.g. "10 XLM → 22.3 USDC"
}

String _assetName(String type, String? code) => type == 'native' ? 'XLM' : (code ?? '?');

/// G account: last payments, swaps and token transfers (Horizon).
Future<List<HistoryItem>> gHistory(StellarSDK sdk, String account, {int limit = 40}) async {
  final page = await sdk.payments.forAccount(account).order(RequestBuilderOrder.DESC).limit(limit).execute();
  final out = <HistoryItem>[];
  for (final op in page.records) {
    if (op is PaymentOperationResponse) {
      final sent = op.from == account;
      out.add(HistoryItem(
        kind: sent ? TxKind.sent : TxKind.received,
        amount: op.amount,
        asset: _assetName(op.assetType, op.assetCode),
        hash: op.transactionHash,
        time: op.createdAt,
        other: sent ? op.to : op.from,
      ));
    } else if (op is PathPaymentStrictSendOperationResponse) {
      final self = op.from == op.to;
      out.add(HistoryItem(
        kind: self ? TxKind.swap : (op.from == account ? TxKind.sent : TxKind.received),
        amount: op.amount,
        asset: _assetName(op.assetType, op.assetCode),
        hash: op.transactionHash,
        time: op.createdAt,
        other: self ? null : (op.from == account ? op.to : op.from),
        extra: '${op.sourceAmount} ${_assetName(op.sourceAssetType, op.sourceAssetCode)} → ${op.amount} ${_assetName(op.assetType, op.assetCode)}',
      ));
    } else if (op is CreateAccountOperationResponse) {
      final mine = op.account == account;
      out.add(HistoryItem(
        kind: mine ? TxKind.opened : TxKind.sent,
        amount: op.startingBalance,
        asset: 'XLM',
        hash: op.transactionHash,
        time: op.createdAt,
        other: mine ? op.funder : op.account,
      ));
    } else if (op is InvokeHostFunctionOperationResponse) {
      for (final ch in op.assetBalanceChanges ?? const <AssetBalanceChange>[]) {
        if (ch.from != account && ch.to != account) continue;
        final sent = ch.from == account;
        out.add(HistoryItem(
          kind: sent ? TxKind.sent : TxKind.received,
          amount: ch.amount,
          asset: _assetName(ch.assetType, ch.assetCode),
          hash: op.transactionHash,
          time: op.createdAt,
          other: sent ? ch.to : ch.from,
        ));
      }
    }
  }
  return out;
}

/// Smart wallet (C): XLM token transfer events from Soroban RPC
/// (RPC keeps about the last 7 days).
Future<List<HistoryItem>> cHistory(SorobanServer rpc, String contract, {String? token, int want = 50}) async {
  final t = token ?? AnkoraConfig.nativeToken;
  final latest = (await rpc.getLatestLedger()).sequence ?? 0;
  final transfer = XdrSCVal.forSymbol('transfer').toBase64EncodedXdrString();
  final me = XdrSCVal.forAddressStrKey(contract).toBase64EncodedXdrString();
  final filters = <EventFilter>[
    EventFilter(type: 'contract', contractIds: [t], topics: [
      TopicFilter([transfer, me, '*', '*']),
      TopicFilter([transfer, '*', me, '*']),
    ]),
  ];
  // RPC scans a limited range per request, so walk back one ~day chunk at a
  // time (newest first) and follow the cursor inside each chunk.
  const chunk = 17000;
  final events = <EventInfo>[];
  for (var end = latest + 1, n = 0; n < 7 && events.length < want; n++, end -= chunk) {
    final start = end - chunk < 1 ? 1 : end - chunk;
    final part = <EventInfo>[];
    String? cursor;
    for (var page = 0; page < 6; page++) {
      GetEventsResponse r;
      try {
        r = await rpc.getEvents(GetEventsRequest(
          startLedger: cursor == null ? start : null,
          endLedger: cursor == null ? end : null,
          filters: filters,
          paginationOptions: PaginationOptions(limit: 100, cursor: cursor),
        ));
      } catch (_) {
        break;
      }
      if (r.error != null) break; // e.g. older than the RPC keeps
      final got = r.events ?? const <EventInfo>[];
      part.addAll(got);
      if (got.length < 100 || r.cursor == null) break;
      cursor = r.cursor;
    }
    events.addAll(part.reversed); // newest first
    if (start == 1) break;
  }
  final out = <HistoryItem>[];
  for (final e in events.take(want)) {
    if (e.topic.length < 3) continue;
    final from = _addr(e.topic[1]);
    final to = _addr(e.topic[2]);
    final amount = ChainReader.i128(XdrSCVal.fromBase64EncodedXdrString(e.value));
    final sent = from == contract;
    out.add(HistoryItem(
      kind: sent ? TxKind.sent : TxKind.received,
      amount: _fmt(amount),
      asset: 'XLM',
      hash: e.txHash,
      time: e.ledgerCloseAt,
      other: sent ? to : from,
    ));
  }
  return out; // newest first
}

String? _addr(String b64) {
  try {
    final a = Address.fromXdrSCVal(XdrSCVal.fromBase64EncodedXdrString(b64));
    if (a.accountId != null) return a.accountId;
    final c = a.contractId;
    if (c == null) return null;
    return c.startsWith('C') && c.length == 56 ? c : StrKey.encodeContractIdHex(c);
  } catch (_) {
    return null;
  }
}

String _fmt(BigInt stroops) {
  final base = BigInt.from(10000000);
  final whole = stroops ~/ base;
  final frac = (stroops % base).toString().padLeft(7, '0').replaceFirst(RegExp(r'0+$'), '');
  return frac.isEmpty ? '$whole' : '$whole.$frac';
}
