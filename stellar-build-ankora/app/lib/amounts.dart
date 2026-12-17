/// Pure helpers (no network, no keys) — unit-tested in test/amounts_test.dart.
library;

/// XLM uses 7 decimals (1 XLM = 10,000,000 stroops).
const int xlmDecimals = 7;

/// Formats stroops as XLM text, e.g. 123456789 -> "12.3456789", 10000000 -> "1".
String formatStroops(BigInt stroops, {int decimals = xlmDecimals}) {
  final negative = stroops.isNegative;
  final v = stroops.abs();
  final base = BigInt.from(10).pow(decimals);
  final whole = v ~/ base;
  var frac = (v % base).toString().padLeft(decimals, '0');
  frac = frac.replaceFirst(RegExp(r'0+$'), '');
  final s = frac.isEmpty ? '$whole' : '$whole.$frac';
  return negative ? '-$s' : s;
}

/// Checks a user-typed amount. Returns null when fine, else a short reason key.
/// Accepts "10", "0.5", "1.2345678"; rejects empty, zero, negative, >7 decimals.
String? checkAmount(String text, {BigInt? available, int decimals = xlmDecimals}) {
  final t = text.trim();
  if (t.isEmpty) return 'amount_empty';
  if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(t)) return 'amount_bad';
  final parts = t.split('.');
  if (parts.length == 2 && parts[1].length > decimals) return 'amount_decimals';
  final stroops = toStroops(t, decimals: decimals);
  if (stroops == BigInt.zero) return 'amount_zero';
  if (available != null && stroops > available) return 'amount_more';
  return null;
}

/// "1.5" -> 15000000 (for 7 decimals). Caller must validate with [checkAmount].
BigInt toStroops(String text, {int decimals = xlmDecimals}) {
  final parts = text.trim().split('.');
  final whole = BigInt.parse(parts[0]);
  final frac = parts.length == 2 ? parts[1].padRight(decimals, '0') : ''.padRight(decimals, '0');
  return whole * BigInt.from(10).pow(decimals) + BigInt.parse(frac.isEmpty ? '0' : frac);
}

/// Short form for showing an address: "CDLZ…GCYSC".
String shortAddress(String a) => a.length <= 12 ? a : '${a.substring(0, 4)}…${a.substring(a.length - 5)}';
