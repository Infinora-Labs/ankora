/// Tokens the user added to a smart wallet (public info only: contract id,
/// symbol, decimals), kept per wallet on this phone.
library;

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'chain.dart';

class TokenStore {
  static const _store = FlutterSecureStorage();
  static String _key(String wallet) => 'ankora_tokens_$wallet';

  static Future<List<TokenInfo>> load(String wallet) async {
    final raw = await _store.read(key: _key(wallet));
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return [for (final j in list) TokenInfo.fromJson(j as Map<String, dynamic>)];
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(String wallet, List<TokenInfo> tokens) =>
      _store.write(key: _key(wallet), value: jsonEncode([for (final t in tokens) t.toJson()]));
}
