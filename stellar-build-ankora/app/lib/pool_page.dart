/// v0.6 — Liquidity pools page (testnet): XLM/USDC and XLM/TINP.
library;

import 'package:flutter/material.dart';
import 'package:stellar_flutter_sdk/stellar_flutter_sdk.dart' show Asset, KeyPair;

import 'g_account.dart';
import 'i18n.dart';
import 'pages.dart' show TopUp, ensureInG;
import 'pools.dart';
import 'ui_common.dart';
import 'wallet.dart';

class PoolPage extends StatefulWidget {
  const PoolPage({super.key, required this.l, required this.g, this.topUp});

  final L10n l;
  final GAccount g;
  final TopUp? topUp;

  @override
  State<PoolPage> createState() => _PoolPageState();
}

class _PoolPageState extends State<PoolPage> {
  final _ops = PoolOps();
  final _xlm = TextEditingController();
  String _pair = 'TINP';
  PoolInfo? _pool;
  MyPosition? _me;
  bool _busy = false;
  bool _changed = false;
  double _percent = 100;
  SendResult? _result;
  String? _resultTitle;

  L10n get l => widget.l;
  Asset get _other => _pair == 'USDC' ? Assets.usdc : Assets.tinp;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _xlm.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _pool = null;
      _me = null;
    });
    try {
      final p = await _ops.load(_other);
      final id = widget.g.id;
      final me = id == null ? null : await _ops.position(id, p);
      if (mounted) {
        setState(() {
          _pool = p;
          _me = me;
        });
      }
    } catch (e) {
      if (mounted) await showWalletError(context, l, e);
    }
  }

  Future<void> _act(String title, Future<String> Function(KeyPair key, String account) job) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _result = null;
    });
    final sw = Stopwatch()..start();
    try {
      final hash = await widget.g.withKey((key, account) => job(key, account));
      sw.stop();
      _changed = true;
      if (mounted) {
        setState(() {
          _result = SendResult(hash, networkMs: null);
          _resultTitle = '$title · ${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} ${l.t('secs')}';
          _xlm.clear();
        });
      }
      await _load();
    } catch (e) {
      if (mounted) await showWalletError(context, l, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = _pool;
    final me = _me;
    final code = Assets.code(_other);
    final xlmIn = double.tryParse(_xlm.text.trim()) ?? 0;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.t('pool')),
          leading: BackButton(onPressed: _busy ? null : () => Navigator.pop(context, _changed)),
          actions: [IconButton(onPressed: _busy ? null : _load, icon: const Icon(Icons.refresh))],
        ),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(20), children: [
            Text(l.t('pool_intro'), style: t.bodySmall),
            const SizedBox(height: 10),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'TINP', label: Text('XLM / TINP')),
                ButtonSegment(value: 'USDC', label: Text('XLM / USDC')),
              ],
              selected: {_pair},
              onSelectionChanged: _busy
                  ? null
                  : (v) {
                      _pair = v.first;
                      _load();
                    },
            ),
            const SizedBox(height: 12),
            if (p == null)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            else ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(l.t('pool_now'), style: t.labelLarge),
                    Text('${p.reserveA.toStringAsFixed(2)} XLM  +  ${p.reserveB.toStringAsFixed(2)} $code', style: t.titleMedium),
                    Text(p.empty ? l.t('pool_empty') : '1 XLM = ${p.price.toStringAsFixed(4)} $code'),
                    Text('${l.t('pool_fee')}: 0.30%', style: t.bodySmall),
                    Text('ID: ${p.id.substring(0, 10)}…', style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
                  ]),
                ),
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(l.t('pool_mine'), style: t.labelLarge),
                    if (me == null || me.shares <= 0)
                      Text(l.t('pool_none'))
                    else ...[
                      Text('${me.valueA.toStringAsFixed(4)} XLM  +  ${me.valueB.toStringAsFixed(4)} $code', style: t.titleMedium),
                      Text('${l.t('pool_share')}: ${(me.shares / p.totalShares * 100).toStringAsFixed(4)}%'),
                    ],
                  ]),
                ),
              ),
              const SizedBox(height: 8),
              if (!widget.g.exists)
                Text(l.t('g_need'))
              else ...[
                Text(l.t('pool_add'), style: t.titleSmall),
                TextField(
                  controller: _xlm,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: 'XLM'),
                  onChanged: (_) => setState(() {}),
                ),
                if (!p.empty && xlmIn > 0)
                  Text('+ ${(xlmIn * p.price).toStringAsFixed(4)} $code ${l.t('pool_auto')}', style: t.bodySmall),
                const SizedBox(height: 8),
                busyButton(
                  busy: _busy,
                  label: l.t('pool_add_btn'),
                  busyLabel: l.t('pool_working'),
                  onPressed: p.empty
                      ? null
                      : () async {
                          final x = _xlm.text.trim();
                          final v = double.tryParse(x) ?? 0;
                          if (v <= 0) return;
                          // both sides must be in G — offer to bring them from C
                          if (!await ensureInG(context, l, widget.g, widget.topUp, 'XLM', x)) return;
                          if (!context.mounted) return;
                          if (!await ensureInG(context, l, widget.g, widget.topUp, code, (v * p.price * 1.01).toStringAsFixed(7))) return;
                          await _act(l.t('pool_added'),
                              (key, account) => _ops.deposit(key: key, account: account, pool: p, xlm: x));
                        },
                ),
                if (me != null && me.shares > 0) ...[
                  const SizedBox(height: 20),
                  Text('${l.t('pool_remove')}: ${_percent.round()}%', style: t.titleSmall),
                  Slider(
                    value: _percent,
                    min: 10,
                    max: 100,
                    divisions: 9,
                    label: '${_percent.round()}%',
                    onChanged: _busy ? null : (v) => setState(() => _percent = v),
                  ),
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => _act(l.t('pool_removed'),
                            (key, account) => _ops.withdraw(key: key, account: account, pool: p, percent: _percent)),
                    child: Text(l.t('pool_remove_btn')),
                  ),
                ],
              ],
              if (_result != null) ...[
                const SizedBox(height: 16),
                TxResultCard(l: l, title: _resultTitle ?? '', hash: _result!.hash),
              ],
              const SizedBox(height: 12),
              Text(l.t('pool_need_tinp'), style: t.bodySmall),
            ],
          ]),
        ),
      ),
    );
  }
}
