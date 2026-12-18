/// v0.3 screens: Send, Receive (QR), Swap (prototype).
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'amounts.dart';
import 'g_account.dart';
import 'i18n.dart';
import 'ui_common.dart';
import 'wallet.dart';

// ---------------------------------------------------------------------------
// Send
// ---------------------------------------------------------------------------

class SendPage extends StatefulWidget {
  const SendPage({super.key, required this.l, required this.wallet, required this.g, this.cBalance, this.gXlm});

  final L10n l;
  final AnkoraWallet wallet;
  final GAccount g;
  final BigInt? cBalance; // stroops
  final String? gXlm; // decimal text

  @override
  State<SendPage> createState() => _SendPageState();
}

class _SendPageState extends State<SendPage> {
  final _to = TextEditingController();
  final _amount = TextEditingController();
  String _from = 'c';
  bool _busy = false;
  bool _sent = false;
  String? _result;

  L10n get l => widget.l;

  @override
  void dispose() {
    _to.dispose();
    _amount.dispose();
    super.dispose();
  }

  BigInt? get _available {
    if (_from == 'c') return widget.cBalance;
    final g = widget.gXlm;
    if (g == null) return null;
    final keep = toStroops(gKeep);
    final have = toStroops(g);
    return have > keep ? have - keep : BigInt.zero;
  }

  static const gKeep = '3';

  Future<void> _paste() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    final t = d?.text?.trim();
    if (t != null && t.isNotEmpty) setState(() => _to.text = t);
  }

  void _max() {
    final a = _available;
    if (a == null) return;
    // leave a little for the network fee
    final fee = BigInt.from(100000); // 0.01 XLM
    final v = a > fee ? a - fee : BigInt.zero;
    setState(() => _amount.text = formatStroops(v).replaceAll(',', ''));
  }

  Future<void> _send() async {
    FocusScope.of(context).unfocus();
    final to = _to.text.replaceAll(RegExp(r'\s'), '');
    if (!AnkoraWallet.isValidRecipient(to)) {
      say(context, l.t('err_address'));
      return;
    }
    final bad = checkAmount(_amount.text, available: _available);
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
      String? hash;
      if (_from == 'c') {
        hash = (await widget.wallet.sendXlm(to: to, amount: _amount.text)).hash;
      } else {
        hash = await widget.g.send(to: to, amount: _amount.text);
      }
      sw.stop();
      if (!mounted) return;
      setState(() {
        _sent = true;
        _result = '${l.t('sent')} · ${seconds(sw)} ${l.t('secs')}\n${l.t('tx')}: ${shortAddress(hash ?? '')}';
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
    return PopScope(
      canPop: !_busy,
      onPopInvokedWithResult: (didPop, _) {},
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.t('send')),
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
                onSelectionChanged: _busy ? null : (s) => setState(() => _from = s.first),
              ),
              const SizedBox(height: 12),
            ],
            if (avail != null)
              Text('${l.t('available')}: ${formatStroops(avail)} XLM', style: Theme.of(context).textTheme.bodySmall),
            TextField(
              controller: _to,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: l.t('to'),
                suffixIcon: IconButton(tooltip: l.t('paste'), icon: const Icon(Icons.content_paste), onPressed: _paste),
              ),
            ),
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: l.t('amount'),
                suffixIcon: TextButton(onPressed: _max, child: Text(l.t('max'))),
              ),
            ),
            const SizedBox(height: 16),
            busyButton(busy: _busy, label: l.t('send_btn'), busyLabel: l.t('sending'), onPressed: _send),
            if (_result != null) ...[
              const SizedBox(height: 16),
              Card(child: Padding(padding: const EdgeInsets.all(12), child: Text(_result!))),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: () => Navigator.pop(context, true), child: Text(l.t('done'))),
            ],
          ]),
        ),
      ),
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
          FilledButton.icon(
            icon: const Icon(Icons.copy),
            label: Text(l.t('copy')),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: addr));
              if (context.mounted) say(context, l.t('copied'));
            },
          ),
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

class SwapPage extends StatefulWidget {
  const SwapPage({super.key, required this.l, required this.g});

  final L10n l;
  final GAccount g;

  @override
  State<SwapPage> createState() => _SwapPageState();
}

class _SwapPageState extends State<SwapPage> {
  final _amount = TextEditingController();
  bool _xlmToUsdc = true;
  bool _busy = false;
  bool _done = false;
  String? _quote;
  String? _result;

  L10n get l => widget.l;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  String get _fromCode => _xlmToUsdc ? 'XLM' : 'USDC';
  String get _toCode => _xlmToUsdc ? 'USDC' : 'XLM';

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
      final q = await widget.g.ops.quote(xlmToUsdc: _xlmToUsdc, amount: _amount.text);
      if (mounted) setState(() => _quote = q == null ? l.t('err_no_path') : '≈ $q $_toCode');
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
    final sw = Stopwatch()..start();
    try {
      final hash = await widget.g.swap(xlmToUsdc: _xlmToUsdc, amount: _amount.text);
      sw.stop();
      if (mounted) {
        setState(() {
          _done = true;
          _result = '${l.t('swapped')} · ${seconds(sw)} ${l.t('secs')}\n${l.t('tx')}: ${shortAddress(hash)}';
          _amount.clear();
          _quote = null;
        });
      }
    } catch (e) {
      if (mounted) await showWalletError(context, l, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('swap')),
        leading: BackButton(onPressed: _busy ? null : () => Navigator.pop(context, _done)),
      ),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Card(
            color: Colors.blueGrey.shade800,
            child: Padding(padding: const EdgeInsets.all(10), child: Text(l.t('swap_proto'))),
          ),
          const SizedBox(height: 12),
          if (!widget.g.exists)
            Text(l.t('g_need'))
          else ...[
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('XLM → USDC')),
                ButtonSegment(value: false, label: Text('USDC → XLM')),
              ],
              selected: {_xlmToUsdc},
              onSelectionChanged: _busy
                  ? null
                  : (s) => setState(() {
                        _xlmToUsdc = s.first;
                        _quote = null;
                      }),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: '${l.t('how_much')} $_fromCode'),
              onChanged: (_) => setState(() => _quote = null),
            ),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _busy ? null : _getQuote, child: Text(l.t('quote'))),
            if (_quote != null) Padding(padding: const EdgeInsets.all(8), child: Text(_quote!, style: Theme.of(context).textTheme.titleMedium)),
            const SizedBox(height: 8),
            busyButton(busy: _busy, label: l.t('swap_btn'), busyLabel: l.t('swapping'), onPressed: _swap),
            if (_result != null) ...[
              const SizedBox(height: 16),
              Card(child: Padding(padding: const EdgeInsets.all(12), child: Text(_result!))),
            ],
          ],
        ]),
      ),
    );
  }
}
