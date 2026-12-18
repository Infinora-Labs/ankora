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

import 'dart:typed_data';

import 'package:stellar_flutter_sdk/stellar_flutter_sdk.dart';

import 'config.dart';

class WalletError implements Exception {
  WalletError(this.key, [this.detail]);

  /// i18n key, e.g. 'err_cancelled'.
  final String key;
  final String? detail;

  @override
  String toString() => 'WalletError($key${detail == null ? '' : ': $detail'})';
}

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
  SendResult(this.hash);
  final String? hash;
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

  /// XLM balance of this wallet, in stroops (read-only simulation, no prompt).
  Future<BigInt> balance() async {
    final me = address;
    if (me == null) throw WalletError('err_no_wallet');
    return _guard(() async {
      final source = await _ensureDeployerExists();
      final fn = XdrHostFunction.forInvokingContractWithArgs(
        XdrInvokeContractArgs(
          XdrSCAddress.forContractId(AnkoraConfig.nativeToken),
          'balance',
          <XdrSCVal>[XdrSCVal.forAddressStrKey(me)],
        ),
      );
      final tx = TransactionBuilder(source)
          .addOperation(InvokeHostFunctionOperation(HostFunction.fromXdr(fn)))
          .build();
      final sim = await _rpc.simulateTransaction(SimulateTransactionRequest(tx));
      if (sim.error != null || sim.resultError != null) {
        throw WalletError('err_network', sim.resultError ?? sim.error?.message);
      }
      final v = sim.results?.first.resultValue;
      final i128 = v?.i128;
      if (i128 == null) return BigInt.zero;
      return (i128.hi.int64 << 64) + i128.lo.uint64;
    });
  }

  /// Send XLM. Fingerprint prompt every time. [amount] is decimal text ("1.5").
  Future<SendResult> sendXlm({required String to, required String amount}) async {
    final recipient = to.trim();
    if (!isValidRecipient(recipient)) throw WalletError('err_address');
    if (recipient == address) throw WalletError('err_self');
    return _guard(() async {
      // A plain Stellar account (G…) must already exist, or the transfer
      // fails after the fingerprint. Check first (no prompt, one RPC call).
      if (StrKey.isValidStellarAccountId(recipient) &&
          await _rpc.getAccount(recipient) == null) {
        throw WalletError('err_no_account');
      }
      final r = await _kit.transactionOperations.transfer(
        tokenContract: AnkoraConfig.nativeToken,
        recipient: recipient,
        amount: amount.trim(),
        decimals: 7, // XLM: skip one network lookup
        // Testnet: straight to Soroban RPC (same path as wallet creation),
        // no extra hop through the relay. Mainnet will use the relay.
        forceMethod: _method,
      );
      if (!r.success) {
        if ((r.error ?? '').contains('#3002')) throw WalletError('err_needs_repair', r.error);
        throw WalletError('err_send', r.error);
      }
      return SendResult(r.hash);
    });
  }

  // ---------------------------------------------------------------------
  // v0.2 — Recovery: key list, second passkey, Recovery Kit, restore
  // ---------------------------------------------------------------------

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

  static bool isValidRecipient(String a) =>
      StrKey.isValidStellarAccountId(a) || StrKey.isValidContractId(a);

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
      throw WalletError('err_network', e.message);
    } catch (e) {
      throw WalletError('err_network', e.toString());
    }
  }
}
