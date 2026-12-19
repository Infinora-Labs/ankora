/// v0.3 — the plain Stellar account (G…) next to the smart wallet (C…).
///
/// Why: many exchanges and future bridges only know G addresses. The G
/// account is the "door": money comes in there and moves into the smart
/// wallet (C) with one tap. Keep big amounts in C.
///
/// Security:
/// * The G key lives only on this phone, in Android Keystore-encrypted
///   storage, and every use asks for the phone's passkey (fingerprint).
/// * The Recovery Kit backup key is a second signer of the G account, so a
///   lost phone does not lose the G account: on a new phone the backup key
///   puts the new phone's key on it and switches the old phone's key off.
library;

import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:stellar_flutter_sdk/stellar_flutter_sdk.dart';

import 'amounts.dart';
import 'config.dart';
import 'pools.dart' show Assets;
import 'submit.dart';
import 'wallet.dart' show SendResult, WalletError;

/// Balances of the G account (decimal text, as Horizon gives them).
class GBalances {
  GBalances(this.xlm, this.usdc, [this.tinp, String? spendable, this.reserve = '0']) : spendableXlm = spendable ?? xlm;
  final String xlm;

  /// XLM that can really be sent: balance − Stellar's locked reserve
  /// (1 XLM + 0.5 per trustline / signer / pool share …) − open offers − 0.05 fee buffer.
  final String spendableXlm;
  final String reserve; // XLM locked by the network
  final String? usdc; // null = no USDC trustline yet
  final String? tinp; // testnet test points
}

/// Network work for a G account. No storage and no UI, so CI can test it
/// against testnet (test/network_test.dart).
class SwapQuote {
  SwapQuote({required this.receive, required this.fee, required this.swapped});
  final String receive; // what arrives (other asset)
  final String fee; // Ankora fee, in the asset you give ('0' when off)
  final String swapped; // amount that goes into the DEX after the fee
}

/// Memo on every swap that pays the Ankora fee, so reports can label it.
const swapFeeMemo = 'ANKORA SWAP FEE';

class GOps {
  GOps({StellarSDK? sdk, SorobanServer? rpc, String? treasury, int? feeBps})
      : sdk = sdk ?? StellarSDK(AnkoraConfig.horizonUrl),
        rpc = rpc ?? SorobanServer(AnkoraConfig.rpcUrl),
        treasury = treasury ?? AnkoraConfig.treasury,
        feeBps = feeBps ?? AnkoraConfig.swapFeeBps;

  final StellarSDK sdk;
  final SorobanServer rpc;
  final String treasury;
  final int feeBps;

  bool get feeOn => treasury.isNotEmpty && feeBps > 0;
  Network get net => Network.TESTNET;
  Asset get usdc => Assets.usdc;

  /// The account, or null when it does not exist (yet).
  Future<AccountResponse?> load(String id) async {
    try {
      return await sdk.accounts.account(id);
    } on ErrorResponse catch (e) {
      if (e.code == 404) return null;
      rethrow;
    }
  }

  Future<GBalances> balances(String id) async {
    final a = await load(id);
    if (a == null) return GBalances('0', null);
    String xlm = '0';
    String? usdc;
    String? tinp;
    BigInt selling = BigInt.zero;
    for (final b in a.balances) {
      if (b.assetType == 'native') {
        xlm = b.balance;
        selling = toStroops(b.sellingLiabilities ?? '0');
      }
      if (b.assetCode == AnkoraConfig.usdcCode && b.assetIssuer == AnkoraConfig.usdcIssuer) usdc = b.balance;
      if (b.assetCode == AnkoraConfig.tinpCode && b.assetIssuer == AnkoraConfig.tinpIssuer) tinp = b.balance;
    }
    // Stellar minimum balance: (2 + subentries + sponsoring − sponsored) × 0.5 XLM
    final half = BigInt.from(5000000);
    final reserve = half * BigInt.from(2 + a.subentryCount + a.numSponsoring - a.numSponsored);
    final buffer = BigInt.from(500000); // 0.05 XLM for fees
    final free = toStroops(xlm) - reserve - selling - buffer;
    String f(BigInt v) => (v / BigInt.from(10000000)).toStringAsFixed(7);
    return GBalances(xlm, usdc, tinp, f(free > BigInt.zero ? free : BigInt.zero), f(reserve));
  }

  /// Testnet only: open a new G account with Friendbot test XLM.
  Future<void> openTestAccount(String id) async {
    await FriendBot.fundTestAccount(id);
    for (var i = 0; i < 15; i++) {
      if (await load(id) != null) return;
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    throw WalletError('err_network', 'G account not visible yet');
  }

  /// Classic transaction through Horizon (it waits for the ledger, ~5 s).
  Future<String> _submit(String account, List<Operation> ops, List<KeyPair> signers, {String? memo}) async {
    final acc = await load(account);
    if (acc == null) throw WalletError('err_no_account');
    var b = TransactionBuilder(acc);
    if (memo != null) b = b.addMemo(Memo.text(memo));
    for (final op in ops) {
      b = b.addOperation(op);
    }
    final tx = b.build();
    for (final k in signers) {
      tx.sign(k, net);
    }
    return submitAndConfirm(sdk, tx, net);
  }

  /// Adds [signerId] (a G public key) as a signer of [account].
  /// [masterWeight] 0 switches the account's own (old phone) key off.
  Future<String> setSigner({
    required KeyPair key,
    required String account,
    required String signerId,
    int weight = 1,
    int? masterWeight,
  }) {
    var op = SetOptionsOperationBuilder().setSigner(KeyPair.fromAccountId(signerId).xdrSignerKey, weight);
    if (masterWeight != null) op = op.setMasterKeyWeight(masterWeight);
    return _submit(account, [op.build()], [key]);
  }

  /// G → G with a classic payment; G → C with the XLM token contract.
  Future<String> sendXlm({required KeyPair key, required String from, required String to, required String amount}) {
    if (StrKey.isValidContractId(to) || StrKey.isValidMuxedContractId(to)) {
      return sacTransfer(key: key, from: from, to: to, stroops: toStroops(amount));
    }
    return _submit(from, [PaymentOperationBuilder(to, Asset.NATIVE, amount.trim()).build()], [key]);
  }

  /// Any classic asset from G: to a G account by payment (the receiver must
  /// have a trustline — checked first), to a C/W address through the asset's
  /// token contract (SAC).
  Future<String> sendAsset({required KeyPair key, required String from, required String to, required Asset asset, required String amount}) async {
    if (asset is AssetTypeNative) return sendXlm(key: key, from: from, to: to, amount: amount);
    final credit = asset as AssetTypeCreditAlphaNum;
    if (StrKey.isValidContractId(to) || StrKey.isValidMuxedContractId(to)) {
      return sacTransfer(key: key, from: from, to: to, stroops: toStroops(amount), token: asset.contractId(net));
    }
    final dest = await load(to);
    if (dest == null) throw WalletError('err_no_account');
    final ok = dest.balances.any((b) => b.assetCode == credit.code && b.assetIssuer == credit.issuerId);
    if (!ok) throw WalletError('err_no_trust', '${credit.code} · $to');
    return _submit(from, [PaymentOperationBuilder(to, asset, amount.trim()).build()], [key]);
  }

  /// Adds a trustline so this G account can hold [asset] (no-op if present).
  Future<void> ensureTrust({required KeyPair key, required String account, required Asset asset}) async {
    if (asset is! AssetTypeCreditAlphaNum) return;
    final acc = await load(account);
    if (acc == null) throw WalletError('err_no_account');
    if (acc.balances.any((b) => b.assetCode == asset.code && b.assetIssuer == asset.issuerId)) return;
    await _submit(account, [ChangeTrustOperationBuilder(asset, ChangeTrustOperationBuilder.MAX_LIMIT).build()], [key]);
  }

  /// Does this G account already hold / trust [asset]?
  Future<bool> trusts(String account, Asset asset) async {
    if (asset is! AssetTypeCreditAlphaNum) return true;
    final acc = await load(account);
    return acc != null && acc.balances.any((b) => b.assetCode == asset.code && b.assetIssuer == asset.issuerId);
  }

  /// XLM token contract transfer paid and signed by the G account
  /// (Soroban, straight to RPC, polled every 0.7 s).
  Future<String> sacTransfer({
    required KeyPair key,
    required String from,
    required String to,
    required BigInt stroops,
    String? token,
  }) async {
    final acc = await load(from);
    if (acc == null) throw WalletError('err_no_account');
    final fn = InvokeContractHostFunction(
      token ?? AnkoraConfig.nativeToken,
      'transfer',
      arguments: <XdrSCVal>[
        XdrSCVal.forAddressStrKey(from),
        XdrSCVal.forAddressStrKey(to),
        XdrSCVal.forI128Parts(BigInt.zero, stroops),
      ],
    );
    final tx = TransactionBuilder(acc).addOperation(InvokeHostFuncOpBuilder(fn).build()).build();
    final sim = await rpc.simulateTransaction(SimulateTransactionRequest(tx));
    if (sim.error != null || sim.resultError != null) {
      final why = sim.resultError ?? sim.error?.message ?? '';
      throw WalletError(why.contains('Error(Contract, #10)') ? 'err_balance_low' : 'err_send', why);
    }
    tx.sorobanTransactionData = sim.transactionData;
    tx.addResourceFee(sim.minResourceFee ?? 0);
    tx.setSorobanAuth(sim.sorobanAuth);
    tx.sign(key, net);
    final sent = await rpc.sendTransaction(tx);
    final hash = sent.hash;
    if (sent.status == SendTransactionResponse.STATUS_ERROR || hash == null) {
      throw WalletError('err_send', sent.errorResultXdr ?? sent.status);
    }
    final got = await rpc.pollTransaction(
      hash,
      maxAttempts: 60,
      sleepStrategy: (_) => const Duration(milliseconds: 700),
    );
    if (got.status != GetTransactionResponse.STATUS_SUCCESS) {
      throw WalletError('err_send', '${got.status} ${got.resultXdr ?? ''}'.trim());
    }
    return hash;
  }

  /// Ankora fee is always taken in XLM (one asset in the treasury, no extra
  /// trustlines): from the amount when you give XLM, or from what you get
  /// when you receive XLM. Pairs are XLM ↔ USDC and XLM ↔ TINP.
  BigInt _fee(BigInt xlmStroops) => feeOn ? xlmStroops * BigInt.from(feeBps) ~/ BigInt.from(10000) : BigInt.zero;
  static String _dec(BigInt v) => (v / BigInt.from(10000000)).toStringAsFixed(7);

  Future<PathResponse?> _best(Asset from, String amount, Asset to) async {
    final page = await sdk.strictSendPaths.sourceAsset(from).sourceAmount(amount).destinationAssets([to]).execute();
    if (page.records.isEmpty) return null;
    var best = page.records.first;
    for (final p in page.records) {
      if (double.parse(p.destinationAmount) > double.parse(best.destinationAmount)) best = p;
    }
    return best;
  }

  /// Swap quote after the Ankora fee, or null when the DEX has no path.
  Future<SwapQuote?> quote({required Asset from, required Asset to, required String amount}) async {
    final total = toStroops(amount);
    if (from is AssetTypeNative) {
      final fee = _fee(total);
      final rest = _dec(total - fee);
      final best = await _best(from, rest, to);
      if (best == null) return null;
      return SwapQuote(receive: best.destinationAmount, fee: _dec(fee), swapped: rest);
    }
    final best = await _best(from, _dec(total), to);
    if (best == null) return null;
    final got = toStroops(best.destinationAmount);
    final fee = _fee(got);
    return SwapQuote(receive: _dec(got - fee), fee: _dec(fee), swapped: _dec(total));
  }

  /// Swap on the Stellar DEX / AMM pools (path payment to itself, 1 %
  /// slippage) + the Ankora fee to the treasury, all in ONE transaction.
  /// Adds the trustline for what you receive when it is missing.
  Future<String> swap({required KeyPair key, required String account, required Asset from, required Asset to, required String amount}) async {
    final acc = await load(account);
    if (acc == null) throw WalletError('err_no_account');
    final total = toStroops(amount);
    final giveXlm = from is AssetTypeNative;
    final fee = giveXlm ? _fee(total) : BigInt.zero;
    final sendAmount = _dec(total - fee);
    final best = await _best(from, sendAmount, to);
    if (best == null) throw WalletError('err_no_path');
    final got = toStroops(best.destinationAmount);
    final minOut = got * BigInt.from(99) ~/ BigInt.from(100);
    final feeOut = giveXlm ? BigInt.zero : _fee(minOut); // XLM received → fee from it
    final needLine = to is AssetTypeCreditAlphaNum &&
        !acc.balances.any((b) => b.assetCode == to.code && b.assetIssuer == to.issuerId);
    return _submit(account, [
      if (needLine) ChangeTrustOperationBuilder(to, ChangeTrustOperationBuilder.MAX_LIMIT).build(),
      if (fee > BigInt.zero) PaymentOperationBuilder(treasury, Asset.NATIVE, _dec(fee)).build(),
      PathPaymentStrictSendOperationBuilder(from, sendAmount, account, to, _dec(minOut)).setPath(best.path).build(),
      if (feeOut > BigInt.zero) PaymentOperationBuilder(treasury, Asset.NATIVE, _dec(feeOut)).build(),
    ], [key], memo: (fee > BigInt.zero || feeOut > BigInt.zero) ? swapFeeMemo : null);
  }

  /// New phone: find the G account that has [backup] as a signer, put
  /// [newDevice] on it and switch off every other phone key.
  /// Returns the G account id, or null when the backup key has none.
  Future<String?> recover({required KeyPair backup, required KeyPair newDevice}) async {
    final page = await sdk.accounts.forSigner(backup.accountId).execute();
    if (page.records.isEmpty) return null;
    final acc = page.records.first;
    final ops = <Operation>[
      SetOptionsOperationBuilder().setSigner(newDevice.xdrSignerKey, 1).setMasterKeyWeight(0).build(),
      for (final s in acc.signers)
        if (s.type == 'ed25519_public_key' &&
            s.key != acc.accountId &&
            s.key != backup.accountId &&
            s.key != newDevice.accountId)
          SetOptionsOperationBuilder().setSigner(KeyPair.fromAccountId(s.key).xdrSignerKey, 0).build(),
    ];
    await _submit(acc.accountId, ops, [backup]);
    return acc.accountId;
  }
}

/// The G account of this phone: id + key in secure storage, every use behind
/// the fingerprint [gate].
class GAccount {
  GAccount({required this.gate, GOps? ops}) : ops = ops ?? GOps();

  /// Asks for the phone's passkey (fingerprint / face / PIN).
  final Future<void> Function() gate;
  final GOps ops;

  static const _store = FlutterSecureStorage();
  // v0.3 kept one G per phone; v0.4 keeps one G per smart wallet.
  static const _legacyId = 'ankora_g_id';
  static const _legacyKey = 'ankora_g_key';

  String? _wallet; // the smart wallet (C…) this G belongs to
  String get _kId => 'ankora_g_id_$_wallet';
  String get _kKey => 'ankora_g_key_$_wallet';

  String? id;
  bool get exists => id != null;

  /// Switch to the G account of smart wallet [walletAddress] (null = none).
  /// The old single phone-wide G (v0.3) moves to the first wallet opened.
  Future<void> useWallet(String? walletAddress) async {
    _wallet = walletAddress;
    id = null;
    if (walletAddress == null) return;
    id = await _store.read(key: _kId);
    if (id == null) {
      final oldId = await _store.read(key: _legacyId);
      final oldKey = await _store.read(key: _legacyKey);
      if (oldId != null && oldKey != null) {
        await _store.write(key: _kKey, value: oldKey);
        await _store.write(key: _kId, value: oldId);
        id = oldId;
      }
      await _store.delete(key: _legacyId);
      await _store.delete(key: _legacyKey);
    }
  }

  Future<KeyPair> _unlock() async {
    await gate();
    final s = await _store.read(key: _kKey);
    if (s == null) throw WalletError('err_no_wallet');
    return KeyPair.fromSecretSeed(s);
  }

  Future<void> _save(String accountId, KeyPair key) async {
    if (_wallet == null) throw WalletError('err_no_wallet');
    await _store.write(key: _kKey, value: key.secretSeed);
    await _store.write(key: _kId, value: accountId);
    id = accountId;
  }

  /// Makes the G account. [backupIds]: the wallet's Recovery Kit keys, added
  /// as signers so the G account can be recovered too.
  Future<String> create(List<String> backupIds) async {
    await gate();
    final kp = KeyPair.random();
    if (!AnkoraConfig.isTestnet) {
      throw WalletError('err_network', 'mainnet G accounts need funding from C — not built yet');
    }
    await ops.openTestAccount(kp.accountId);
    await _save(kp.accountId, kp);
    for (final b in backupIds) {
      await ops.setSigner(key: kp, account: kp.accountId, signerId: b);
    }
    return kp.accountId;
  }

  Future<GBalances> balances() async {
    final me = id;
    if (me == null) return GBalances('0', null);
    return ops.balances(me);
  }

  Future<SendResult> send({required String to, required String amount}) async {
    final me = id;
    if (me == null) throw WalletError('err_no_wallet');
    final recipient = to.trim();
    if (recipient == me) throw WalletError('err_self');
    if (StrKey.isValidStellarAccountId(recipient) && await ops.load(recipient) == null) {
      throw WalletError('err_no_account');
    }
    final key = await _unlock();
    final sw = Stopwatch()..start();
    final hash = await ops.sendXlm(key: key, from: me, to: recipient, amount: amount);
    return SendResult(hash, networkMs: sw.elapsedMilliseconds);
  }

  Future<SendResult> swap({required Asset from, required Asset to, required String amount}) async {
    final me = id;
    if (me == null) throw WalletError('err_no_wallet');
    final key = await _unlock();
    final sw = Stopwatch()..start();
    final hash = await ops.swap(key: key, account: me, from: from, to: to, amount: amount);
    return SendResult(hash, networkMs: sw.elapsedMilliseconds);
  }

  Future<SendResult> sendAsset({required String to, required Asset asset, required String amount}) async {
    final me = id;
    if (me == null) throw WalletError('err_no_wallet');
    final recipient = to.trim();
    if (recipient == me) throw WalletError('err_self');
    final key = await _unlock();
    final sw = Stopwatch()..start();
    final hash = await ops.sendAsset(key: key, from: me, to: recipient, asset: asset, amount: amount);
    return SendResult(hash, networkMs: sw.elapsedMilliseconds);
  }

  /// Makes sure this G can receive [asset] (adds the trustline after the fingerprint).
  Future<void> ensureTrust(Asset asset) async {
    final me = id;
    if (me == null) throw WalletError('err_no_wallet');
    if (await ops.trusts(me, asset)) return;
    final key = await _unlock();
    await ops.ensureTrust(key: key, account: me, asset: asset);
  }

  /// Runs [job] with the G key after the fingerprint (used by the Pool page).
  Future<T> withKey<T>(Future<T> Function(KeyPair key, String account) job) async {
    final me = id;
    if (me == null) throw WalletError('err_no_wallet');
    final key = await _unlock();
    return job(key, me);
  }

  /// Recovery Kit step: the new backup key also guards the G account.
  Future<void> addBackup(String backupId) async {
    final me = id;
    if (me == null) return;
    final key = await _unlock();
    await ops.setSigner(key: key, account: me, signerId: backupId);
  }

  /// New phone: bring the G account back with the backup secret.
  Future<String?> recover(String backupSecret) async {
    final backup = KeyPair.fromSecretSeed(backupSecret);
    final device = KeyPair.random();
    final found = await ops.recover(backup: backup, newDevice: device);
    if (found != null) await _save(found, device);
    return found;
  }

  /// A random challenge for the fingerprint gate.
  static Uint8List challenge() {
    final r = Random.secure();
    return Uint8List.fromList(List<int>.generate(32, (_) => r.nextInt(256)));
  }
}
