/// v0.3 screens: Send, Receive (QR), Swap (prototype).
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:stellar_flutter_sdk/stellar_flutter_sdk.dart' show Asset;

import 'amounts.dart';
import 'chain.dart';
import 'g_account.dart';
import 'i18n.dart';
import 'pools.dart' show Assets;
import 'ui_common.dart';
import 'wallet.dart';

// ---------------------------------------------------------------------------
// Send
// ---------------------------------------------------------------------------

class SendPage extends StatefulWidget {
  const SendPage({
    super.key,
    required this.l,
    required this.wallet,
    required this.g,
    this.cBalance,
    this.gBal,
    this.tokens = const [],
    this.tokenBalances = const {},
    this.initialFrom = 'c',
    this.initialTo,
    this.initialAsset,
    this.initialAmount,
  });

  final L10n l;
  final AnkoraWallet wallet;
  final GAccount g;
  final BigInt? cBalance; // stroops
  final GBalances? gBal;
  final List<TokenInfo> tokens; // C tokens (USDC, TINP, added ones)
  final Map<String, BigInt> tokenBalances;
  final String initialFrom;
  final String? initialTo;
  final String? initialAsset; // 'XLM' | code | contract
  final String? initialAmount;

  @override
  State<SendPage> createState() => _SendPageState();
}

class _SendPageState extends State<SendPage> {
  late final _to = TextEditingController(text: widget.initialTo ?? '');
  late final _amount = TextEditingController(text: widget.initialAmount ?? '');
  late String _from = widget.initialFrom;
  late String _asset = widget.initialAsset ?? 'XLM'; // C: 'XLM' or contract id · G: 'XLM' | 'USDC' | 'TINP'
  bool _busy = false;
  bool _sent = false;
  SendResult? _result;
  int? _totalMs;

  L10n get l => widget.l;

  @override
  void initState() {
    super.initState();
    if (_from == 'c' && _asset != 'XLM' && widget.tokens.every((t) => t.contract != _asset)) {
      final byCode = widget.tokens.where((t) => t.symbol == _asset).firstOrNull;
      _asset = byCode?.contract ?? 'XLM';
    }
  }

  @override
  void dispose() {
    _to.dispose();
    _amount.dispose();
    super.dispose();
  }

  TokenInfo? get _token => _from == 'c' && _asset != 'XLM' ? widget.tokens.where((t) => t.contract == _asset).firstOrNull : null;
  int get _decimals => _token?.decimals ?? 7;
  String get _symbol => _from == 'c' ? (_token?.symbol ?? 'XLM') : _asset;

  Asset get _gAsset => switch (_asset) { 'USDC' => Assets.usdc, 'TINP' => Assets.tinp, _ => Assets.xlm };

  List<DropdownMenuItem<String>> get _choices {
    if (_from == 'c') {
      return [
        const DropdownMenuItem(value: 'XLM', child: Text('XLM')),
        for (final t in widget.tokens) DropdownMenuItem(value: t.contract, child: Text(t.symbol)),
      ];
    }
    final b = widget.gBal;
    return [
      const DropdownMenuItem(value: 'XLM', child: Text('XLM')),
      if (b?.usdc != null) const DropdownMenuItem(value: 'USDC', child: Text('USDC')),
      if (b?.tinp != null) const DropdownMenuItem(value: 'TINP', child: Text('TINP')),
    ];
  }

  BigInt? get _available {
    if (_from == 'c') return _token == null ? widget.cBalance : widget.tokenBalances[_asset];
    final b = widget.gBal;
    if (b == null) return null;
    if (_asset == 'USDC') return b.usdc == null ? null : toStroops(b.usdc!);
    if (_asset == 'TINP') return b.tinp == null ? null : toStroops(b.tinp!);
    return toStroops(b.spendableXlm);
  }

  Future<void> _paste() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    final t = d?.text?.trim();
    if (t != null && t.isNotEmpty) setState(() => _to.text = extractAddress(t) ?? t);
  }

  Future<void> _scan() async {
    final code = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => ScanPage(l: l)));
    if (code == null || !mounted) return;
    final a = extractAddress(code);
    if (a == null) {
      say(context, l.t('err_address'));
      return;
    }
    setState(() => _to.text = a);
  }

  void _max() {
    final a = _available;
    if (a == null) return;
    var v = a;
    if (_symbol == 'XLM' && _from == 'c') {
      final fee = BigInt.from(100000); // leave 0.01 XLM for the network fee
      v = a > fee ? a - fee : BigInt.zero;
    }
    setState(() => _amount.text = formatStroops(v, decimals: _decimals).replaceAll(',', ''));
  }

  Future<void> _send() async {
    FocusScope.of(context).unfocus();
    final to = _to.text.replaceAll(RegExp(r'\s'), '');
    if (!AnkoraWallet.isValidRecipient(to)) {
      say(context, l.t('err_address'));
      return;
    }
    final bad = checkAmount(_amount.text, available: _available, decimals: _decimals);
    if (bad != null) {
      say(context, l.t(bad));
      return;
    }
    setState(() {
      _busy = true;
      _result = null;
    });
    final sw = Stopwatch()..start();
    try {
      final SendResult r;
      if (_from == 'g') {
        r = await widget.g.sendAsset(to: to, asset: _gAsset, amount: _amount.text);
      } else {
        final t = _token;
        // a G receiver needs a trustline for a classic asset (USDC / TINP)
        if (t != null && to == widget.g.id) {
          final classic = t.symbol == 'USDC' ? Assets.usdc : (t.symbol == 'TINP' ? Assets.tinp : null);
          if (classic != null) await widget.g.ensureTrust(classic);
        }
        r = t == null
            ? await widget.wallet.sendXlm(to: to, amount: _amount.text)
            : await widget.wallet.sendToken(token: t.contract, decimals: _decimals, to: to, amount: _amount.text);
      }
      sw.stop();
      if (!mounted) return;
      setState(() {
        _sent = true;
        _result = r;
        _totalMs = sw.elapsedMilliseconds;
        _amount.clear();
      });
    } catch (e) {
      if (mounted) await showWalletError(context, l, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasG = widget.g.exists;
    final avail = _available;
    final choices = _choices;
    if (choices.every((c) => c.value != _asset)) _asset = 'XLM';
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.t('send_short')),
          leading: BackButton(onPressed: _busy ? null : () => Navigator.pop(context, _sent)),
        ),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(20), children: [
            if (hasG) ...[
              Text(l.t('from'), style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'c', label: Text(l.t('c_short'))),
                  ButtonSegment(value: 'g', label: Text(l.t('g_short'))),
                ],
                selected: {_from},
                onSelectionChanged: _busy
                    ? null
                    : (s) => setState(() {
                          _from = s.first;
                          _asset = 'XLM';
                        }),
              ),
              const SizedBox(height: 12),
            ],
            DropdownButtonFormField<String>(
              key: ValueKey('asset-$_from'),
              initialValue: _asset,
              decoration: InputDecoration(labelText: l.t('select_token'), prefixIcon: const Icon(Icons.toll_outlined)),
              items: choices,
              onChanged: _busy ? null : (v) => setState(() => _asset = v ?? 'XLM'),
            ),
            const SizedBox(height: 8),
            if (avail != null)
              Text('${l.t('available')}: ${formatStroops(avail, decimals: _decimals)} $_symbol',
                  style: Theme.of(context).textTheme.bodySmall),
            TextField(
              controller: _to,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: l.t('to'),
                suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(tooltip: l.t('scan'), icon: const Icon(Icons.qr_code_scanner), onPressed: _busy ? null : _scan),
                  IconButton(tooltip: l.t('paste'), icon: const Icon(Icons.content_paste), onPressed: _paste),
                ]),
              ),
            ),
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: '${l.t('how_much')} $_symbol',
                suffixIcon: TextButton(onPressed: _max, child: Text(l.t('max'))),
              ),
            ),
            const SizedBox(height: 16),
            busyButton(busy: _busy, label: l.t('send_btn'), busyLabel: l.t('sending'), onPressed: _send),
            if (_result != null) ...[
              const SizedBox(height: 16),
              TxResultCard(l: l, title: l.t('sent'), hash: _result!.hash, totalMs: _totalMs, networkMs: _result!.networkMs),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: () => Navigator.pop(context, true), child: Text(l.t('done'))),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Finds a Stellar address (G… or C…) inside scanned/pasted text, e.g.
/// "web+stellar:pay?destination=G…" or a bare address.
String? extractAddress(String text) {
  final m = RegExp(r'[GCW][A-Z2-7]{55,68}').firstMatch(text.toUpperCase());
  final a = m?.group(0);
  if (a == null) return null;
  return AnkoraWallet.isValidRecipient(a) ? a : null;
}

// ---------------------------------------------------------------------------
// Scan (QR)
// ---------------------------------------------------------------------------

class ScanPage extends StatefulWidget {
  const ScanPage({super.key, required this.l});

  final L10n l;

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.l.t('scan'))),
      body: Stack(children: [
        MobileScanner(
          onDetect: (capture) {
            if (_done) return;
            for (final b in capture.barcodes) {
              final v = b.rawValue;
              if (v != null && v.isNotEmpty) {
                _done = true;
                Navigator.of(context).pop(v);
                return;
              }
            }
          },
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            width: double.infinity,
            color: Colors.black54,
            padding: const EdgeInsets.all(16),
            child: Text(widget.l.t('scan_hint'), textAlign: TextAlign.center),
          ),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Receive
// ---------------------------------------------------------------------------

class ReceivePage extends StatefulWidget {
  const ReceivePage({super.key, required this.l, required this.cAddress, this.gAddress});

  final L10n l;
  final String cAddress;
  final String? gAddress;

  @override
  State<ReceivePage> createState() => _ReceivePageState();
}

class _ReceivePageState extends State<ReceivePage> {
  String _which = 'c';

  @override
  Widget build(BuildContext context) {
    final l = widget.l;
    final g = widget.gAddress;
    final addr = _which == 'g' && g != null ? g : widget.cAddress;
    return Scaffold(
      appBar: AppBar(title: Text(l.t('receive'))),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          if (g != null)
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'c', label: Text(l.t('c_short'))),
                ButtonSegment(value: 'g', label: Text(l.t('g_short'))),
              ],
              selected: {_which},
              onSelectionChanged: (s) => setState(() => _which = s.first),
            ),
          const SizedBox(height: 16),
          Center(
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.all(12),
              child: QrImageView(data: addr, size: 240, backgroundColor: Colors.white),
            ),
          ),
          const SizedBox(height: 16),
          SelectableText(addr, textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'monospace')),
          const SizedBox(height: 8),
          Center(child: CopyButton(text: addr, l: l, label: l.t('copy'))),
          const SizedBox(height: 12),
          Text(_which == 'g' ? l.t('recv_g_hint') : l.t('recv_c_hint'), style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Swap (prototype, Stellar DEX, from the G account)
// ---------------------------------------------------------------------------

/// Brings [amount] of [code] ('XLM' | 'USDC' | 'TINP') from the smart wallet
/// (C) to the G account. Returns true when done.
typedef TopUp = Future<bool> Function(String code, String amount);

/// If G has less than [need] of [code], offers to bring the difference from C.
/// Returns false when the user said no or the top-up failed.
Future<bool> ensureInG(BuildContext context, L10n l, GAccount g, TopUp? topUp, String code, String need) async {
  final b = await g.balances();
  final have = switch (code) {
    'USDC' => toStroops(b.usdc ?? '0'),
    'TINP' => toStroops(b.tinp ?? '0'),
    _ => toStroops(b.spendableXlm), // what is free after Stellar's reserve
  };
  final want = toStroops(need);
  if (have >= want || topUp == null) return true;
  final missing = want - (have > BigInt.zero ? have : BigInt.zero) + (code == 'XLM' ? BigInt.from(1000000) : BigInt.zero);
  final amt = formatStroops(missing);
  if (!context.mounted) return false;
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l.t('g_low')),
      content: Text('${l.t('g_low_q')} $amt $code'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.t('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l.t('bring_from_c'))),
      ],
    ),
  );
  if (yes != true) return false;
  return topUp(code, amt);
}

class SwapPage extends StatefulWidget {
  const SwapPage({super.key, required this.l, required this.g, this.topUp, this.embedded = false, this.onSwapped});

  final L10n l;
  final GAccount g;
  final TopUp? topUp;
  final bool embedded; // shown as a bottom tab (no own app bar)
  final VoidCallback? onSwapped;

  @override
  State<SwapPage> createState() => _SwapPageState();
}

class _SwapPageState extends State<SwapPage> {
  final _amount = TextEditingController();
  // pairs: XLM ↔ USDC, XLM ↔ TINP
  String _other = 'USDC';
  bool _giveXlm = true;
  bool _busy = false;
  bool _done = false;
  String? _quote;
  bool _quoteWarn = false;
  SendResult? _result;
  int? _totalMs;

  L10n get l => widget.l;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Asset get _otherAsset => _other == 'USDC' ? Assets.usdc : Assets.tinp;
  Asset get _from => _giveXlm ? Assets.xlm : _otherAsset;
  Asset get _to => _giveXlm ? _otherAsset : Assets.xlm;
  String get _fromCode => _giveXlm ? 'XLM' : _other;
  String get _toCode => _giveXlm ? _other : 'XLM';

  void _changed() => setState(() {
        _quote = null;
        _quoteWarn = false;
      });

  Future<void> _getQuote() async {
    FocusScope.of(context).unfocus();
    final bad = checkAmount(_amount.text);
    if (bad != null) {
      say(context, l.t(bad));
      return;
    }
    setState(() {
      _busy = true;
      _quote = null;
    });
    try {
      final q = await widget.g.ops.quote(from: _from, to: _to, amount: _amount.text);
      final p = _other == 'USDC' ? await Prices.fetch() : null; // TINP has no market price
      if (!mounted) return;
      if (q == null) {
        setState(() => _quote = l.t('err_no_path'));
        return;
      }
      final rate = double.parse(q.receive) / double.parse(q.swapped);
      var market = '';
      var warn = false;
      if (p != null && p.xlmUsd > 0) {
        final m = _giveXlm ? p.xlmUsd : 1 / p.xlmUsd; // USDC ≈ 1 USD
        final diff = (rate - m) / m * 100;
        warn = diff.abs() > 5;
        market = '\n${l.t('market_rate')}: 1 $_fromCode ≈ ${m.toStringAsFixed(4)} $_toCode · ${l.t('diff')} ${diff >= 0 ? '+' : ''}${diff.toStringAsFixed(1)}%';
      }
      final ops = widget.g.ops;
      setState(() {
        _quoteWarn = warn;
        _quote = '≈ ${q.receive} $_toCode\n'
            '1 $_fromCode = ${rate.toStringAsFixed(4)} $_toCode$market\n'
            '${l.t('ankora_fee')}: ${ops.feeOn ? '${q.fee} XLM (${(ops.feeBps / 100).toStringAsFixed(2)}%) → ${l.t('treasury')}' : '0'}\n'
            '${l.t('pool_fee_note')}';
      });
    } catch (e) {
      if (mounted) await showWalletError(context, l, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _swap() async {
    FocusScope.of(context).unfocus();
    final bad = checkAmount(_amount.text);
    if (bad != null) {
      say(context, l.t(bad));
      return;
    }
    setState(() {
      _busy = true;
      _result = null;
    });
    try {
      if (!await ensureInG(context, l, widget.g, widget.topUp, _fromCode, _amount.text)) return;
    } catch (e) {
      if (mounted) await showWalletError(context, l, e);
      if (mounted) setState(() => _busy = false);
      return;
    }
    final sw = Stopwatch()..start();
    try {
      final r = await widget.g.swap(from: _from, to: _to, amount: _amount.text);
      sw.stop();
      if (mounted) {
        setState(() {
          _done = true;
          _result = r;
          _totalMs = sw.elapsedMilliseconds;
          _amount.clear();
          _quote = null;
        });
        widget.onSwapped?.call();
      }
    } catch (e) {
      if (mounted) await showWalletError(context, l, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = _body(context);
    if (widget.embedded) return body;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.t('swap')),
          leading: BackButton(onPressed: _busy ? null : () => Navigator.pop(context, _done)),
        ),
        body: body,
      ),
    );
  }

  Widget _body(BuildContext context) {
    final ops = widget.g.ops;
    return SafeArea(
          child: ListView(padding: const EdgeInsets.all(20), children: [
            Card(
              color: const Color(0xFF15303A),
              child: Padding(padding: const EdgeInsets.all(10), child: Text(l.t('swap_proto'))),
            ),
            const SizedBox(height: 12),
            if (!widget.g.exists)
              Text(l.t('g_need'))
            else ...[
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'USDC', label: Text('XLM / USDC')),
                  ButtonSegment(value: 'TINP', label: Text('XLM / TINP')),
                ],
                selected: {_other},
                onSelectionChanged: _busy
                    ? null
                    : (v) {
                        _other = v.first;
                        _changed();
                      },
              ),
              const SizedBox(height: 8),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: true, label: Text('XLM → $_other')),
                  ButtonSegment(value: false, label: Text('$_other → XLM')),
                ],
                selected: {_giveXlm},
                onSelectionChanged: _busy
                    ? null
                    : (v) {
                        _giveXlm = v.first;
                        _changed();
                      },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: '${l.t('how_much')} $_fromCode'),
                onChanged: (_) => _changed(),
              ),
              const SizedBox(height: 4),
              Text(
                ops.feeOn
                    ? '${l.t('ankora_fee')}: ${(ops.feeBps / 100).toStringAsFixed(2)}% (XLM) → ${l.t('treasury')} ${ops.treasury.substring(0, 4)}…${ops.treasury.substring(ops.treasury.length - 4)}'
                    : '${l.t('ankora_fee')}: 0',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: _busy ? null : _getQuote, child: Text(l.t('quote'))),
              if (_quote != null) Padding(padding: const EdgeInsets.all(8), child: Text(_quote!, style: Theme.of(context).textTheme.bodyLarge)),
              if (_quoteWarn)
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: const Color(0xFF3A1D1D), borderRadius: BorderRadius.circular(8)),
                  child: Text(l.t('rate_warn'), style: const TextStyle(color: Color(0xFFFFB4B4))),
                ),
              const SizedBox(height: 8),
              busyButton(busy: _busy, label: l.t('swap_btn'), busyLabel: l.t('swapping'), onPressed: _swap),
              if (_result != null) ...[
                const SizedBox(height: 16),
                TxResultCard(l: l, title: l.t('swapped'), hash: _result!.hash, totalMs: _totalMs, networkMs: _result!.networkMs),
              ],
            ],
          ]),
    );
  }
}

// ---------------------------------------------------------------------------
// History (transaction report)
// ---------------------------------------------------------------------------

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.l, required this.wallet, required this.g});

  final L10n l;
  final AnkoraWallet wallet;
  final GAccount g;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  String _which = 'c';
  bool _loading = false;
  List<HistoryItem>? _items;
  String? _error;

  L10n get l => widget.l;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final List<HistoryItem> items;
      if (_which == 'g') {
        final id = widget.g.id;
        items = id == null ? [] : await gHistory(widget.g.ops.sdk, id);
      } else {
        final c = widget.wallet.address;
        items = c == null ? [] : await cHistory(widget.wallet.chain.rpc, c);
      }
      if (mounted) setState(() => _items = items);
    } catch (e) {
      if (mounted) setState(() => _error = '${l.t('err_network')}\n$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  IconData _icon(TxKind k) => switch (k) {
        TxKind.sent => Icons.north_east,
        TxKind.received => Icons.south_west,
        TxKind.swap => Icons.swap_horiz,
        TxKind.opened => Icons.add_circle_outline,
        TxKind.fee => Icons.account_balance_outlined,
        TxKind.feeIn => Icons.savings_outlined,
        TxKind.other => Icons.receipt_long,
      };

  Color? _color(TxKind k) => switch (k) {
        TxKind.sent => sentRed,
        TxKind.received || TxKind.opened || TxKind.feeIn => okGreen,
        TxKind.fee => Colors.amber,
        _ => null,
      };

  String _label(TxKind k) => switch (k) {
        TxKind.sent => l.t('h_sent'),
        TxKind.received => l.t('h_received'),
        TxKind.swap => l.t('swap'),
        TxKind.fee => l.t('h_fee'),
        TxKind.feeIn => l.t('h_fee_in'),
        TxKind.opened => l.t('h_opened'),
        TxKind.other => l.t('tx'),
      };

  String _short(String? a) => a == null || a.length < 14 ? (a ?? '') : '${a.substring(0, 6)}…${a.substring(a.length - 6)}';

  String _time(String iso) {
    final t = DateTime.tryParse(iso)?.toLocal();
    if (t == null) return iso;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.day)}/${two(t.month)}/${t.year} ${two(t.hour)}:${two(t.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final feeOf = <String, String>{
      for (final h in items ?? const <HistoryItem>[]) if (h.kind == TxKind.fee) h.hash: h.amount,
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('history')),
        actions: [IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh))],
      ),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (widget.g.exists)
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'c', label: Text(l.t('c_short'))),
                ButtonSegment(value: 'g', label: Text(l.t('g_short'))),
              ],
              selected: {_which},
              onSelectionChanged: _loading
                  ? null
                  : (s) {
                      setState(() {
                        _which = s.first;
                        _items = null;
                      });
                      _load();
                    },
            ),
          const SizedBox(height: 8),
          Text(_which == 'c' ? l.t('h_c_note') : l.t('h_g_note'), style: Theme.of(context).textTheme.bodySmall),
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (_error != null) Padding(padding: const EdgeInsets.all(12), child: SelectableText(_error!)),
          if (!_loading && items != null && items.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Text(l.t('h_empty'))),
          if (items != null)
            for (final it in items)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Icon(_icon(it.kind), size: 20, color: _color(it.kind)),
                      const SizedBox(width: 8),
                      Expanded(child: Text('${_label(it.kind)}  ${it.amount} ${it.asset}', style: Theme.of(context).textTheme.titleSmall)),
                    ]),
                    if (it.extra != null)
                      Text(it.kind == TxKind.swap && feeOf[it.hash] != null
                          ? '${it.extra!} · ${l.t('ankora_fee')} ${feeOf[it.hash]} XLM'
                          : it.extra!),
                    if (it.other != null)
                      Text('${it.kind == TxKind.sent || it.kind == TxKind.fee ? l.t('h_to') : l.t('h_from')}: '
                          '${it.kind == TxKind.fee ? '${l.t('treasury')} ' : ''}${_short(it.other)}'),
                    Text(_time(it.time), style: Theme.of(context).textTheme.bodySmall),
                    SelectableText(it.hash, style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
                    HashButtons(l: l, hash: it.hash),
                  ]),
                ),
              ),
        ]),
      ),
    );
  }
}
