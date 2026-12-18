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
import 'wallet.dart' show SendResult, WalletError;

/// Balances of the G account (decimal text, as Horizon gives them).
class GBalances {
  GBalances(this.xlm, this.usdc);
  final String xlm;
  final String? usdc; // null = no USDC trustline yet
}

/// Network work for a G account. No storage and no UI, so CI can test it
/// against testnet (test/network_test.dart).
class SwapQuote {
  SwapQuote({required this.receive, required this.fee, required this.swapped});
  final String receive; // what arrives (other asset)
  final String fee; // Ankora fee, in the asset you give ('0' when off)
  final String swapped; // amount that goes into the DEX after the fee
}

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

  /// Splits [amount] into (fee, rest) — 7 decimals, fee rounded down.
  ({String fee, String rest}) _split(String amount) {
    final total = toStroops(amount);
    final fee = feeOn ? total * BigInt.from(feeBps) ~/ BigInt.from(10000) : BigInt.zero;
    String f(BigInt v) => (v / BigInt.from(10000000)).toStringAsFixed(7);
    return (fee: f(fee), rest: f(total - fee));
  }
  Network get net => Network.TESTNET;

  Asset get usdc => Asset.createNonNativeAsset(AnkoraConfig.usdcCode, AnkoraConfig.usdcIssuer);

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
    for (final b in a.balances) {
      if (b.assetType == 'native') xlm = b.balance;
      if (b.assetCode == AnkoraConfig.usdcCode && b.assetIssuer == AnkoraConfig.usdcIssuer) usdc = b.balance;
    }
    return GBalances(xlm, usdc);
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
  Future<String> _submit(String account, List<Operation> ops, List<KeyPair> signers) async {
    final acc = await load(account);
    if (acc == null) throw WalletError('err_no_account');
    var b = TransactionBuilder(acc);
    for (final op in ops) {
      b = b.addOperation(op);
    }
    final tx = b.build();
    for (final k in signers) {
      tx.sign(k, net);
    }
    final r = await sdk.submitTransaction(tx);
    if (!r.success) {
      final c = r.extras?.resultCodes;
      throw WalletError('err_send', '${c?.transactionResultCode} ${c?.operationsResultCodes ?? ''}'.trim());
    }
    return r.hash ?? '';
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
    if (StrKey.isValidContractId(to)) {
      return sacTransfer(key: key, from: from, to: to, stroops: toStroops(amount));
    }
    return _submit(from, [PaymentOperationBuilder(to, Asset.NATIVE, amount.trim()).build()], [key]);
  }

  /// XLM token contract transfer paid and signed by the G account
  /// (Soroban, straight to RPC, polled every 0.7 s).
  Future<String> sacTransfer({
    required KeyPair key,
    required String from,
    required String to,
    required BigInt stroops,
  }) async {
    final acc = await load(from);
    if (acc == null) throw WalletError('err_no_account');
    final fn = InvokeContractHostFunction(
      AnkoraConfig.nativeToken,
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
      throw WalletError('err_send', sim.resultError ?? sim.error?.message);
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

  /// Swap quote after the Ankora fee, or null when the DEX has no path.
  Future<SwapQuote?> quote({required bool xlmToUsdc, required String amount}) async {
    final from = xlmToUsdc ? Asset.NATIVE : usdc;
    final to = xlmToUsdc ? usdc : Asset.NATIVE;
    final parts = _split(amount);
    final page = await sdk.strictSendPaths.sourceAsset(from).sourceAmount(parts.rest).destinationAssets([to]).execute();
    if (page.records.isEmpty) return null;
    var best = page.records.first;
    for (final p in page.records) {
      if (double.parse(p.destinationAmount) > double.parse(best.destinationAmount)) best = p;
    }
    return SwapQuote(receive: best.destinationAmount, fee: parts.fee, swapped: parts.rest);
  }

  /// Swap prototype on the Stellar DEX (path payment to itself, 1% slippage).
  /// Adds the USDC trustline in the same transaction when it is missing.
  Future<String> swap({
    required KeyPair key,
    required String account,
    required bool xlmToUsdc,
    required String amount,
  }) async {
    final acc = await load(account);
    if (acc == null) throw WalletError('err_no_account');
    final from = xlmToUsdc ? Asset.NATIVE : usdc;
    final to = xlmToUsdc ? usdc : Asset.NATIVE;
    final parts = _split(amount);
    final page = await sdk.strictSendPaths.sourceAsset(from).sourceAmount(parts.rest).destinationAssets([to]).execute();
    if (page.records.isEmpty) throw WalletError('err_no_path');
    var best = page.records.first;
    for (final p in page.records) {
      if (double.parse(p.destinationAmount) > double.parse(best.destinationAmount)) best = p;
    }
    final minOut = (double.parse(best.destinationAmount) * 0.99).toStringAsFixed(7);
    final hasTrust = acc.balances.any(
      (b) => b.assetCode == AnkoraConfig.usdcCode && b.assetIssuer == AnkoraConfig.usdcIssuer,
    );
    return _submit(account, [
      if (!hasTrust) ChangeTrustOperationBuilder(usdc, ChangeTrustOperationBuilder.MAX_LIMIT).build(),
      // Ankora fee to the Infinora treasury, in the same transaction.
      if (feeOn && toStroops(parts.fee) > BigInt.zero) PaymentOperationBuilder(treasury, from, parts.fee).build(),
      PathPaymentStrictSendOperationBuilder(from, parts.rest, account, to, minOut).setPath(best.path).build(),
    ], [key]);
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

  Future<SendResult> swap({required bool xlmToUsdc, required String amount}) async {
    final me = id;
    if (me == null) throw WalletError('err_no_wallet');
    final key = await _unlock();
    final sw = Stopwatch()..start();
    final hash = await ops.swap(key: key, account: me, xlmToUsdc: xlmToUsdc, amount: amount);
    return SendResult(hash, networkMs: sw.elapsedMilliseconds);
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
