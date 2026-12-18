/// v0.6 — many wallets in one app (Wallet 1, 2, 3 …). Each has its own
/// passkey, smart wallet (C), G account, tokens and Recovery Kit. Only public
/// ids and names are stored here (encrypted storage), never keys.
library;

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class WalletEntry {
  WalletEntry({required this.contractId, required this.credentialId, required this.name});
  final String contractId;
  final String credentialId;
  String name;

  Map<String, String> toJson() => {'c': contractId, 'k': credentialId, 'n': name};
  static WalletEntry fromJson(Map<String, dynamic> j) =>
      WalletEntry(contractId: j['c'] as String, credentialId: j['k'] as String, name: j['n'] as String);
}

class WalletRegistry {
  static const _store = FlutterSecureStorage();
  static const _kList = 'ankora_wallets';
  static const _kActive = 'ankora_active_wallet';
  static const maxWallets = 25;

  List<WalletEntry> wallets = [];
  String? active; // contract id

  WalletEntry? get current => wallets.where((w) => w.contractId == active).firstOrNull;

  Future<void> load() async {
    final raw = await _store.read(key: _kList);
    try {
      wallets = raw == null ? [] : [for (final j in jsonDecode(raw) as List<dynamic>) WalletEntry.fromJson(j as Map<String, dynamic>)];
    } catch (_) {
      wallets = [];
    }
    active = await _store.read(key: _kActive);
  }

  Future<void> _save() async {
    await _store.write(key: _kList, value: jsonEncode([for (final w in wallets) w.toJson()]));
    if (active == null) {
      await _store.delete(key: _kActive);
    } else {
      await _store.write(key: _kActive, value: active!);
    }
  }

  String nextName(String base) => '$base ${wallets.length + 1}';

  /// Adds (or refreshes) a wallet and makes it active.
  Future<WalletEntry> add({required String contractId, required String credentialId, required String name}) async {
    final old = wallets.where((w) => w.contractId == contractId).firstOrNull;
    final e = old ?? WalletEntry(contractId: contractId, credentialId: credentialId, name: name);
    if (old == null) wallets.add(e);
    active = contractId;
    await _save();
    return e;
  }

  Future<void> setActive(String? contractId) async {
    active = contractId;
    await _save();
  }

  Future<void> rename(String contractId, String name) async {
    final e = wallets.where((w) => w.contractId == contractId).firstOrNull;
    if (e == null) return;
    e.name = name.trim().isEmpty ? e.name : name.trim();
    await _save();
  }

  /// Removes it from this phone's list only (the wallet stays on Stellar and
  /// can be opened again with its passkey or backup key).
  Future<void> forget(String contractId) async {
    wallets.removeWhere((w) => w.contractId == contractId);
    if (active == contractId) active = wallets.isEmpty ? null : wallets.first.contractId;
    await _save();
  }
}
