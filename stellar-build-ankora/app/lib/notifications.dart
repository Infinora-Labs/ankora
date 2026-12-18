/// v0.6 — in-app notification centre (🔔). Built from what the app sees on
/// each refresh (money in/out, swaps, reminders). In-app only: no push while
/// the app is closed (that needs a server — later).
library;

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class NotifItem {
  NotifItem(this.time, this.text, {this.kind = 'info'});
  final DateTime time;
  final String text;
  final String kind; // 'in' | 'out' | 'info' | 'warn'

  Map<String, String> toJson() => {'t': time.toIso8601String(), 'x': text, 'k': kind};
  static NotifItem fromJson(Map<String, dynamic> j) =>
      NotifItem(DateTime.parse(j['t'] as String), j['x'] as String, kind: (j['k'] as String?) ?? 'info');
}

class Notifs {
  static const _store = FlutterSecureStorage();
  static const _kList = 'ankora_notifs';
  static const _kSeen = 'ankora_notifs_seen';
  static const _max = 60;

  List<NotifItem> items = [];
  DateTime _seen = DateTime.fromMillisecondsSinceEpoch(0);

  int get unread => items.where((n) => n.time.isAfter(_seen)).length;

  Future<void> load() async {
    try {
      final raw = await _store.read(key: _kList);
      items = raw == null ? [] : [for (final j in jsonDecode(raw) as List<dynamic>) NotifItem.fromJson(j as Map<String, dynamic>)];
      final s = await _store.read(key: _kSeen);
      if (s != null) _seen = DateTime.parse(s);
    } catch (_) {
      items = [];
    }
  }

  Future<void> add(String text, {String kind = 'info'}) async {
    items.insert(0, NotifItem(DateTime.now(), text, kind: kind));
    if (items.length > _max) items = items.sublist(0, _max);
    await _store.write(key: _kList, value: jsonEncode([for (final n in items) n.toJson()]));
  }

  Future<void> markSeen() async {
    _seen = DateTime.now();
    await _store.write(key: _kSeen, value: _seen.toIso8601String());
  }

  /// Compares with the last balance seen for [key] (e.g. "C:<address>") and
  /// returns the change in base units (null the first time).
  static Future<BigInt?> balanceChange(String key, BigInt now) async {
    final k = 'ankora_lastbal_$key';
    final old = await _store.read(key: k);
    await _store.write(key: k, value: now.toString());
    if (old == null) return null;
    return now - BigInt.parse(old);
  }

  /// true at most once a day for [key] (for gentle reminders).
  static Future<bool> daily(String key) async {
    final k = 'ankora_daily_$key';
    final old = await _store.read(key: k);
    final now = DateTime.now();
    if (old != null && now.difference(DateTime.parse(old)) < const Duration(hours: 20)) return false;
    await _store.write(key: k, value: now.toIso8601String());
    return true;
  }
}
