/// v0.6 — Stellar AMM liquidity pools (XLM/USDC, XLM/TINP) from the G account.
///
/// Stellar has constant-product pools built in (0.30 % pool fee to the
/// liquidity providers). Swaps through the DEX use them automatically.
library;

import 'dart:typed_data';

import 'package:stellar_flutter_sdk/stellar_flutter_sdk.dart';

import 'amounts.dart';
import 'config.dart';
import 'wallet_error.dart';

/// The assets the wallet trades on testnet.
class Assets {
  static Asset get xlm => Asset.NATIVE;
  static Asset get usdc => Asset.createNonNativeAsset(AnkoraConfig.usdcCode, AnkoraConfig.usdcIssuer);
  static Asset get tinp => Asset.createNonNativeAsset(AnkoraConfig.tinpCode, AnkoraConfig.tinpIssuer);

  static String code(Asset a) => a is AssetTypeCreditAlphaNum ? a.code : 'XLM';
  static bool same(Asset a, Asset b) => Asset.canonicalForm(a) == Asset.canonicalForm(b);
}

/// Pool id (hex) of the XLM/[other] constant-product pool, as Stellar computes it.
String poolIdFor(Asset a, Asset b) {
  final s = XdrDataOutputStream();
  final p = XdrLiquidityPoolParameters(XdrLiquidityPoolType.LIQUIDITY_POOL_CONSTANT_PRODUCT);
  p.constantProduct = XdrLiquidityPoolConstantProductParameters(
    a.toXdr(),
    b.toXdr(),
    XdrInt32(StellarProtocolConstants.LIQUIDITY_POOL_FEE_V18),
  );
  XdrLiquidityPoolParameters.encode(s, p);
  return Util.bytesToHex(Util.hash(Uint8List.fromList(s.bytes)));
}

class PoolInfo {
  PoolInfo({required this.id, required this.a, required this.b, required this.reserveA, required this.reserveB, required this.totalShares});
  final String id;
  final Asset a; // always XLM here
  final Asset b;
  final double reserveA;
  final double reserveB;
  final double totalShares;

  bool get empty => reserveA <= 0 || reserveB <= 0;

  /// How many B for one A (e.g. TINP per XLM).
  double get price => empty ? 0 : reserveB / reserveA;
}

class MyPosition {
  MyPosition(this.shares, this.valueA, this.valueB);
  final double shares;
  final double valueA; // XLM you would get back now
  final double valueB;
}

class PoolOps {
  PoolOps({StellarSDK? sdk}) : sdk = sdk ?? StellarSDK(AnkoraConfig.horizonUrl);
  final StellarSDK sdk;
  Network get net => Network.TESTNET;

  /// Pool XLM/[other]; reserves 0 when nobody has deposited yet.
  Future<PoolInfo> load(Asset other) async {
    final id = poolIdFor(Assets.xlm, other);
    try {
      final r = await sdk.liquidityPools.forPoolId(id);
      double ra = 0, rb = 0;
      for (final res in r.reserves) {
        if (res.asset is AssetTypeNative) {
          ra = double.parse(res.amount);
        } else {
          rb = double.parse(res.amount);
        }
      }
      return PoolInfo(id: id, a: Assets.xlm, b: other, reserveA: ra, reserveB: rb, totalShares: double.parse(r.totalShares));
    } on ErrorResponse catch (e) {
      if (e.code == 404) return PoolInfo(id: id, a: Assets.xlm, b: other, reserveA: 0, reserveB: 0, totalShares: 0);
      rethrow;
    }
  }

  /// This account's share of the pool.
  Future<MyPosition> position(String account, PoolInfo pool) async {
    final acc = await sdk.accounts.account(account);
    double shares = 0;
    for (final b in acc.balances) {
      if (b.assetType == 'liquidity_pool_shares' && b.liquidityPoolId == pool.id) shares = double.parse(b.balance);
    }
    if (shares <= 0 || pool.totalShares <= 0) return MyPosition(0, 0, 0);
    final f = shares / pool.totalShares;
    return MyPosition(shares, pool.reserveA * f, pool.reserveB * f);
  }

  Future<String> _submit(String account, List<Operation> ops, KeyPair key) async {
    final acc = await sdk.accounts.account(account);
    var b = TransactionBuilder(acc);
    for (final op in ops) {
      b = b.addOperation(op);
    }
    final tx = b.build();
    tx.sign(key, net);
    final r = await sdk.submitTransaction(tx);
    if (!r.success) {
      final c = r.extras?.resultCodes;
      throw WalletError('err_send', '${c?.transactionResultCode} ${c?.operationsResultCodes ?? ''}'.trim());
    }
    return r.hash ?? '';
  }

  /// Puts [xlm] XLM and the matching amount of the other asset into the pool
  /// (1 % price slack). For an empty pool, [otherAmount] sets the price.
  Future<String> deposit({
    required KeyPair key,
    required String account,
    required PoolInfo pool,
    required String xlm,
    String? otherAmount,
  }) async {
    final a = double.parse(xlm);
    final bAmt = pool.empty ? double.parse(otherAmount ?? '0') : a * pool.price;
    if (a <= 0 || bAmt <= 0) throw WalletError('err_amount');
    final ratio = a / bAmt; // A per B
    final acc = await sdk.accounts.account(account);
    final hasShareLine = acc.balances.any((b) => b.liquidityPoolId == pool.id);
    final hasBLine = acc.balances.any(
      (b) => b.assetCode == Assets.code(pool.b) && b.assetIssuer == (pool.b as AssetTypeCreditAlphaNum).issuerId,
    );
    String f(double v) => v.toStringAsFixed(7);
    return _submit(account, [
      if (!hasBLine) ChangeTrustOperationBuilder(pool.b, ChangeTrustOperationBuilder.MAX_LIMIT).build(),
      if (!hasShareLine)
        ChangeTrustOperationBuilder(AssetTypePoolShare(assetA: pool.a, assetB: pool.b), ChangeTrustOperationBuilder.MAX_LIMIT).build(),
      LiquidityPoolDepositOperationBuilder(
        liquidityPoolId: pool.id,
        maxAmountA: f(a),
        maxAmountB: f(bAmt * 1.01),
        minPrice: f(ratio * 0.99),
        maxPrice: f(ratio * 1.01),
      ).build(),
    ], key);
  }

  /// Takes [percent] % of this account's pool shares back out (1 % slack).
  Future<String> withdraw({
    required KeyPair key,
    required String account,
    required PoolInfo pool,
    required double percent,
  }) async {
    final me = await position(account, pool);
    if (me.shares <= 0) throw WalletError('err_no_shares');
    final p = percent.clamp(0, 100) / 100;
    String f(double v) => v.toStringAsFixed(7);
    return _submit(account, [
      LiquidityPoolWithdrawOperationBuilder(
        liquidityPoolId: pool.id,
        amount: f(me.shares * p),
        minAmountA: f(me.valueA * p * 0.99),
        minAmountB: f(me.valueB * p * 0.99),
      ).build(),
    ], key);
  }

  /// Stroops helper for UI checks.
  static BigInt units(String v) => toStroops(v);
}
