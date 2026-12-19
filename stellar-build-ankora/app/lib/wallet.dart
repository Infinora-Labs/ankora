/// Ankora wallet service — a thin wrapper around the official Stellar SDK
/// smart-account kit (OpenZeppelin smart accounts + passkeys).
///
/// Security model (non-custodial):
/// - The passkey private key is created and kept by Android Credential Manager
///   in secure hardware. This app never sees it, never stores a seed.
/// - Only the credential id and wallet address are stored, encrypted, by
///   OZPlatformStorageAdapter (EncryptedSharedPreferences + Android Keystore).
/// - Every send asks for the fingerprint again (WebAuthn assertion).
/// - Fees are paid by the Ankora relay; the relay never holds user keys.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:stellar_flutter_sdk/stellar_flutter_sdk.dart';

import 'chain.dart';
import 'config.dart';
import 'wallet_error.dart';

export 'wallet_error.dart';

class KeyCount {
  KeyCount(this.passkeys, this.backups, {this.needsRepair = false});
  final int passkeys;
  final int backups;

  /// Several keys but no threshold policy: the contract then needs ALL of
  /// them for every action (v0.2 wallets with a Recovery Kit). Fix once
  /// with the backup key: [AnkoraWallet.repairWithBackup].
  final bool needsRepair;
  int get total => passkeys + backups;
}

class SendResult {
  SendResult(this.hash, {this.networkMs});
  final String? hash;

  /// Time from "signed" to "confirmed on Stellar" (without the fingerprint).
  final int? networkMs;
}

class AnkoraWallet {
  AnkoraWallet._(this._kit, this._passkeys);

  final OZSmartAccountKit _kit;
  final PlatformWebAuthnProvider _passkeys;

  /// Our own RPC client for read-only calls (the kit's one is SDK-internal).
  final SorobanServer _rpc = SorobanServer(AnkoraConfig.rpcUrl);

  /// Builds the kit. Must run on the main isolate (Credential Manager needs
  /// the foreground Activity).
  static AnkoraWallet create() {
    final passkeys = PlatformWebAuthnProvider(
      rpId: AnkoraConfig.rpId,
      rpName: AnkoraConfig.rpName,
      // null = the phone's own lock (fingerprint / face / PIN) OR a
      // security key / another phone, so a second device can be added.
    );
    final config = OZSmartAccountConfig(
      rpcUrl: AnkoraConfig.rpcUrl,
      networkPassphrase: Network.TESTNET.networkPassphrase,
      accountWasmHash: AnkoraConfig.accountWasmHash,
      webauthnVerifierAddress: AnkoraConfig.webauthnVerifier,
      webauthnProvider: passkeys,
      storage: OZPlatformStorageAdapter(),
      relayerUrl: AnkoraConfig.relayerUrl,
    );
    return AnkoraWallet._(OZSmartAccountKit.create(config: config), passkeys);
  }

  bool get isConnected => _kit.isConnected;
  String? get address => _kit.contractId;

  /// Passkey credential id of the open wallet (identifies it in the list).
  String? get credentialId => _kit.credentialId;

  /// Switch to another saved wallet — no prompt (fingerprint comes when
  /// signing). Each wallet has its own passkey, so there is no ambiguity.
  Future<void> switchTo({required String contractId, required String credentialId}) async {
    return _guard(() async {
      await _kit.walletOperations.connectWallet(
        options: OZConnectWalletOptions(credentialId: credentialId, contractId: contractId),
      );
    });
  }

  /// App start: reconnect silently from the saved (encrypted) session.
  /// Returns false when the user has to tap "Open wallet".
  Future<bool> restore() async {
    try {
      final r = await _kit.walletOperations.connectWallet();
      return r is OZConnectWalletConnected;
    } catch (_) {
      return false;
    }
  }

  /// New wallet: fingerprint prompt -> deploy the smart account (fee paid by
  /// the relay) -> free test XLM from Friendbot (testnet only).
  Future<String> createWallet(String name) async {
    return _guard(() async {
      // Testnet v0.1: the deploy goes straight to Soroban RPC, paid by the
      // SDK's public testnet deployer (it has no power over the wallet after
      // deployment). The relay only sponsors later calls (sends).
      // Mainnet: own deployer + relay with full envelope checks + audit.
      await _ensureDeployerExists();
      final res = await _kit.walletOperations.createWallet(
        userName: name.trim().isEmpty ? 'Ankora' : name.trim(),
        autoSubmit: true,
        autoFund: AnkoraConfig.isTestnet,
        nativeTokenContract: AnkoraConfig.nativeToken,
        forceMethod: OZSubmissionMethod.rpc,
      );
      _markPasskey();
      return res.contractId;
    });
  }

  /// Open an existing wallet with the passkey (fingerprint prompt).
  /// If the passkey sits on several wallets, opens the first one.
  Future<String> openWallet() async {
    return _guard(() async {
      final r = await _kit.walletOperations.connectWallet(
        options: const OZConnectWalletOptions(prompt: true),
      );
      _markPasskey();
      if (r is OZConnectWalletConnected) return r.contractId;
      if (r is OZConnectWalletAmbiguous) {
        if (r.candidates.isEmpty) throw WalletError('err_no_wallet');
        final chosen = r.candidates.first;
        await _kit.walletOperations.connectWallet(
          options: OZConnectWalletOptions(credentialId: r.credentialId, contractId: chosen),
        );
        return chosen;
      }
      throw WalletError('err_no_wallet');
    });
  }

  final ChainReader chain = ChainReader();

  /// XLM balance of this wallet, in stroops (read-only, one RPC call).
  Future<BigInt> balance() => tokenBalance(AnkoraConfig.nativeToken);

  /// Balance of any Soroban token, in its base units.
  Future<BigInt> tokenBalance(String token) async {
    final me = address;
    if (me == null) throw WalletError('err_no_wallet');
    return _guard(() => chain.balance(token, me));
  }

  // --- fingerprint memory: one prompt can cover the next step (2 minutes) ---
  DateTime? _lastPasskey;
  void _markPasskey() => _lastPasskey = DateTime.now();

  /// Fingerprint check, skipped if the passkey was used in the last 2 minutes
  /// (e.g. Recovery Kit: add key to C, then the same key to G).
  Future<void> confirmRecent(Uint8List challenge) async {
    final last = _lastPasskey;
    if (last != null && DateTime.now().difference(last) < const Duration(minutes: 2)) return;
    await confirmWithPasskey(challenge);
  }

  /// Send XLM. Fingerprint prompt every time. [amount] is decimal text ("1.5").
  Future<SendResult> sendXlm({required String to, required String amount}) =>
      sendToken(token: AnkoraConfig.nativeToken, decimals: 7, to: to, amount: amount);

  /// Send any Soroban token from the smart wallet.
  ///
  /// Speed: the context rule is given directly (no rule lookups), and as soon
  /// as the transaction is submitted we poll for it every 0.5 s ourselves
  /// (the SDK polls every 3 s) and return the moment it is confirmed.
  Future<SendResult> sendToken({
    required String token,
    required int decimals,
    required String to,
    required String amount,
  }) async {
    final recipient = to.trim();
    final me = address;
    if (me == null) throw WalletError('err_no_wallet');
    if (!isValidRecipient(recipient)) throw WalletError('err_address');
    if (recipient == me) throw WalletError('err_self');
    return _guard(() async {
      // A plain Stellar account (G…) must already exist, or the transfer
      // fails after the fingerprint. Check first (no prompt, one call).
      if (token == AnkoraConfig.nativeToken &&
          StrKey.isValidStellarAccountId(recipient) &&
          await _rpc.getAccount(recipient) == null) {
        throw WalletError('err_no_account');
      }
      final units = toBaseUnits(amount, decimals);
      Stopwatch? net;
      final fast = Completer<String>();
      final offSigned = _kit.events.on<OZSmartAccountEventTransactionSigned>((_) {
        _markPasskey();
        net = Stopwatch()..start();
      });
      final offSubmitted = _kit.events.on<OZSmartAccountEventTransactionSubmitted>((e) {
        if (e.success) _fastPoll(e.hash, fast);
      });
      try {
        final call = _kit.transactionOperations.contractCall(
          target: token,
          targetFn: 'transfer',
          targetArgs: <XdrSCVal>[
            XdrSCVal.forAddressStrKey(me),
            XdrSCVal.forAddressStrKey(recipient),
            XdrSCVal.forI128Parts(BigInt.zero, units),
          ],
          forceMethod: _method,
          resolveContextRuleIds: (entry, index) async => const <int>[0],
        );
        call.then((_) {}, onError: (Object _) {}); // may finish after we return
        final first = await Future.any<Object>(<Future<Object>>[call, fast.future]);
        String? hash;
        if (first is String) {
          hash = first;
        } else if (first is OZTransactionResult) {
          if (!first.success) {
            if ((first.error ?? '').contains('#3002')) throw WalletError('err_needs_repair', first.error);
        if ((first.error ?? '').contains('Error(Contract, #10)')) throw WalletError('err_balance_low', first.error);
            throw WalletError('err_send', first.error);
          }
          hash = first.hash;
        }
        _markPasskey();
        return SendResult(hash, networkMs: net?.elapsedMilliseconds);
      } finally {
        offSigned();
        offSubmitted();
      }
    });
  }

  Future<void> _fastPoll(String hash, Completer<String> done) async {
    for (var i = 0; i < 120 && !done.isCompleted; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      try {
        final r = await _rpc.getTransaction(hash);
        if (r.status == GetTransactionResponse.STATUS_SUCCESS) {
          if (!done.isCompleted) done.complete(hash);
          return;
        }
        if (r.status == GetTransactionResponse.STATUS_FAILED) return; // the SDK reports the error
      } catch (_) {/* keep polling */}
    }
  }

  /// "1.5" with [decimals] → base units.
  static BigInt toBaseUnits(String amount, int decimals) {
    final parts = amount.trim().split('.');
    final whole = BigInt.parse(parts[0]);
    final frac = parts.length == 2 ? parts[1].padRight(decimals, '0').substring(0, decimals) : ''.padRight(decimals, '0');
    return whole * BigInt.from(10).pow(decimals) + (frac.isEmpty ? BigInt.zero : BigInt.parse(frac));
  }

  /// Testnet: every write goes straight to Soroban RPC (fee paid by the
  /// public testnet deployer). Mainnet will use the relay.
  static const OZSubmissionMethod? _method = AnkoraConfig.isTestnet ? OZSubmissionMethod.rpc : null;

  Future<OZParsedContextRule?> _rule0() async {
    final rules = await _kit.contextRuleManager.listContextRules();
    return rules.where((r) => r.id == 0).firstOrNull;
  }

  /// Before a second key is added: install "any 1 key is enough" on the
  /// default rule, so the passkey alone (or the backup key alone) works.
  Future<void> _ensureOneOfN() async {
    final r = await _rule0();
    if (r == null || r.policies.isNotEmpty) return;
    if (r.signers.length > 1) throw WalletError('err_needs_repair');
    final t = await _kit.policyManager.addSimpleThreshold(
      contextRuleId: 0,
      policyAddress: AnkoraConfig.thresholdPolicy,
      threshold: 1,
      forceMethod: _method,
    );
    if (!t.success) throw WalletError('err_send', t.error);
  }

  /// One-time fix for v0.2 wallets that need ALL keys: the passkey of this
  /// phone and the backup key (from the paper) sign together to install
  /// "any 1 key is enough". The secret is used in memory only.
  Future<void> repairWithBackup(String backupSecret) async {
    final secret = backupSecret.replaceAll(RegExp(r'\s'), '').toUpperCase();
    if (!StrKey.isValidStellarSecretSeed(secret)) throw WalletError('err_secret');
    if (address == null) throw WalletError('err_no_wallet');
    return _guard(() async {
      final r = await _rule0();
      if (r == null) throw WalletError('err_no_wallet');
      if (r.policies.isNotEmpty) return; // already fine
      final backupAddress = await _kit.externalSigners.addFromSecret(secret);
      try {
        final selected = <OZSelectedSigner>[];
        for (final sgn in r.signers) {
          if (sgn is OZDelegatedSigner) {
            if (sgn.address != backupAddress) throw WalletError('err_repair_other_key');
            selected.add(OZSelectedSignerWallet(sgn.address));
          } else if (sgn is OZExternalSigner) {
            selected.add(OZSelectedSignerPasskey(
              credentialIdBytes: OZSmartAccountBuilders.getCredentialIdFromSigner(sgn),
              keyData: sgn.keyData,
            ));
          }
        }
        final t = await _kit.policyManager.addSimpleThreshold(
          contextRuleId: 0,
          policyAddress: AnkoraConfig.thresholdPolicy,
          threshold: 1,
          selectedSigners: selected,
          forceMethod: _method,
        );
        if (!t.success) throw WalletError('err_send', t.error);
      } finally {
        await _kit.externalSigners.remove(backupAddress);
      }
    });
  }

  /// How many passkeys and backup keys protect the wallet (default rule 0).
  Future<KeyCount> keyCount() async {
    if (address == null) throw WalletError('err_no_wallet');
    return _guard(() async {
      final rules = await _kit.contextRuleManager.listContextRules();
      final rule = rules.where((r) => r.id == 0).firstOrNull;
      if (rule == null) return KeyCount(0, 0);
      var passkeys = 0, backups = 0;
      for (final sgn in rule.signers) {
        if (sgn is OZDelegatedSigner) {
          backups++;
        } else if (sgn is OZExternalSigner) {
          passkeys++;
        }
      }
      return KeyCount(passkeys, backups, needsRepair: rule.policies.isEmpty && rule.signers.length > 1);
    });
  }

  /// Adds another passkey (another phone via QR, a security key, or another
  /// password manager). Asks the current passkey to approve.
  Future<void> addPasskey(String deviceName) async {
    return _guard(() async {
      await _ensureOneOfN();
      final r = await _kit.signerManager.addNewPasskeySigner(
        contextRuleId: 0,
        userName: deviceName.trim().isEmpty ? 'Ankora backup device' : deviceName.trim(),
        forceMethod: _method,
      );
      final tx = r.transactionResult;
      if (!tx.success) throw WalletError('err_send', tx.error);
      _markPasskey();
    });
  }

  /// Step 1 of the Recovery Kit: a fresh backup key made on this phone.
  /// It is shown once and never stored or sent anywhere.
  Future<KeyPair> newBackupKey() async {
    return _guard(() async {
      final kp = KeyPair.random();
      // A delegated signer must be a real Stellar account.
      if (AnkoraConfig.isTestnet) {
        await FriendBot.fundTestAccount(kp.accountId);
        await _waitForAccount(kp.accountId);
      }
      return kp;
    });
  }

  /// Step 2 (after the owner has written the key down and typed its last
  /// 6 characters): add the backup key as a signer. Passkey approves.
  Future<void> addBackupKey(String backupAddress) async {
    if (!StrKey.isValidStellarAccountId(backupAddress)) throw WalletError('err_address');
    return _guard(() async {
      await _ensureOneOfN();
      final r = await _kit.signerManager.addDelegated(contextRuleId: 0, address: backupAddress, forceMethod: _method);
      if (!r.success) throw WalletError('err_send', r.error);
      _markPasskey();
    });
  }

  /// New phone: open the wallet with the Recovery Kit (wallet address +
  /// backup secret) and put a new passkey of this phone on it.
  /// The secret is used in memory only and forgotten afterwards.
  Future<String> restoreWithKit({
    required String walletAddress,
    required String backupSecret,
    required String deviceName,
  }) async {
    final wallet = walletAddress.trim();
    final secret = backupSecret.replaceAll(RegExp(r'\s'), '').toUpperCase();
    if (!StrKey.isValidContractId(wallet)) throw WalletError('err_wallet_address');
    if (!StrKey.isValidStellarSecretSeed(secret)) throw WalletError('err_secret');
    return _guard(() async {
      await _kit.walletOperations.connectToContract(wallet);
      final backupAddress = await _kit.externalSigners.addFromSecret(secret);
      try {
        final r = await _kit.signerManager.addNewPasskeySigner(
          contextRuleId: 0,
          userName: deviceName.trim().isEmpty ? 'Ankora (restored)' : deviceName.trim(),
          selectedSigners: <OZSelectedSigner>[OZSelectedSignerWallet(backupAddress)],
          forceMethod: _method,
        );
        if (!r.transactionResult.success) throw WalletError('err_restore', r.transactionResult.error);
        // From now on this phone uses its own new passkey.
        await _kit.walletOperations.connectWallet(
          options: OZConnectWalletOptions(credentialId: r.credentialId, contractId: wallet),
        );
        return wallet;
      } finally {
        await _kit.externalSigners.remove(backupAddress); // forget the backup secret
      }
    });
  }

  Future<void> _waitForAccount(String accountId) async {
    for (var i = 0; i < 15; i++) {
      if (await _rpc.getAccount(accountId) != null) return;
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    throw WalletError('err_network', 'account not visible yet');
  }

  /// Fingerprint check with this phone's passkey (nothing is signed on
  /// Stellar). Guards the G account's key.
  Future<void> confirmWithPasskey(Uint8List challenge) async {
    return _guard(() async {
      await _passkeys.authenticate(challenge: challenge);
      _markPasskey();
    });
  }

  /// The Recovery Kit backup keys (G… ids) on the wallet.
  Future<List<String>> backupKeyIds() async {
    if (address == null) return const [];
    return _guard(() async {
      final rules = await _kit.contextRuleManager.listContextRules();
      final rule = rules.where((r) => r.id == 0).firstOrNull;
      if (rule == null) return const <String>[];
      return [for (final sgn in rule.signers) if (sgn is OZDelegatedSigner) sgn.address];
    });
  }

  /// Forget the session on this phone (the wallet itself stays on Stellar;
  /// the passkey can open it again).
  Future<void> lock() => _kit.disconnect();

  /// The public testnet deployer must exist on the network (it is the source
  /// of deploy transactions and of read-only balance simulations).
  /// On testnet, create it with Friendbot when missing.
  Future<Account> _ensureDeployerExists() async {
    final deployer = await _kit.getDeployer();
    var acc = await _rpc.getAccount(deployer.accountId);
    if (acc == null && AnkoraConfig.isTestnet) {
      await FriendBot.fundTestAccount(deployer.accountId);
      for (var i = 0; i < 10 && acc == null; i++) {
        await Future<void>.delayed(const Duration(seconds: 2));
        acc = await _rpc.getAccount(deployer.accountId);
      }
    }
    if (acc == null) throw WalletError('err_network', 'deployer account missing');
    return acc;
  }

  static bool isContractAddress(String a) => StrKey.isValidContractId(a);

  static bool isValidRecipient(String a) =>
      StrKey.isValidStellarAccountId(a) || StrKey.isValidContractId(a) || StrKey.isValidMuxedContractId(a);

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on WalletError {
      rethrow;
    } on WebAuthnCancelled {
      throw WalletError('err_cancelled');
    } on WebAuthnException catch (e) {
      throw WalletError('err_passkey', e.message);
    } on SmartAccountException catch (e) {
      if (e.message.contains('#3002')) throw WalletError('err_needs_repair', e.message);
      if (e.message.contains('Error(Contract, #10)')) throw WalletError('err_balance_low', e.message);
      throw WalletError('err_network', e.message);
    } catch (e) {
      throw WalletError('err_network', e.toString());
    }
  }
}
