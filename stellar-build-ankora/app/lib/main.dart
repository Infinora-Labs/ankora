/// Ankora mobile v0.1 (Stellar TESTNET) — Infinora Labs, Apache-2.0.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'amounts.dart';
import 'config.dart';
import 'i18n.dart';
import 'recovery_ui.dart';
import 'wallet.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AnkoraApp());
}

class AnkoraApp extends StatefulWidget {
  const AnkoraApp({super.key});

  @override
  State<AnkoraApp> createState() => _AnkoraAppState();
}

class _AnkoraAppState extends State<AnkoraApp> {
  String _lang = 'hi';

  @override
  Widget build(BuildContext context) {
    final l = L10n(_lang);
    return MaterialApp(
      title: 'Ankora',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF6C4DFF), brightness: Brightness.dark),
        useMaterial3: true,
      ),
      home: WalletHome(
        l: l,
        onLang: () => setState(() => _lang = _lang == 'hi' ? 'en' : 'hi'),
      ),
    );
  }
}

class WalletHome extends StatefulWidget {
  const WalletHome({super.key, required this.l, required this.onLang});

  final L10n l;
  final VoidCallback onLang;

  @override
  State<WalletHome> createState() => _WalletHomeState();
}

class _WalletHomeState extends State<WalletHome> {
  late final AnkoraWallet _w = AnkoraWallet.create();
  final _name = TextEditingController();
  final _to = TextEditingController();
  final _amount = TextEditingController();

  bool _starting = true;
  String? _busy; // i18n key of the running step
  BigInt? _balance;
  KeyCount? _keys;
  String? _lastTx;

  L10n get l => widget.l;

  @override
  void initState() {
    super.initState();
    _w.restore().then((ok) {
      if (!mounted) return;
      setState(() => _starting = false);
      if (ok) _refresh();
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _to.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _say(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  String _err(Object e) => e is WalletError ? l.t(e.key) : l.t('err_network');

  Future<void> _run(String busyKey, Future<void> Function() job) async {
    if (_busy != null) return; // one action at a time
    setState(() => _busy = busyKey);
    try {
      await job();
    } catch (e) {
      _say(_err(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _refresh() async {
    try {
      final b = await _w.balance();
      if (mounted) setState(() => _balance = b);
    } catch (e) {
      _say(_err(e));
    }
    try {
      final k = await _w.keyCount();
      if (mounted) setState(() => _keys = k);
    } catch (_) {/* shown as "…" */}
  }

  Future<void> _openPage(Widget page) async {
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => page));
    if (changed == true && mounted) {
      setState(() {});
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('app')),
        actions: [TextButton(onPressed: widget.onLang, child: Text(l.t('lang')))],
      ),
      body: SafeArea(
        child: _starting
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  if (AnkoraConfig.isTestnet)
                    Card(
                      color: Colors.orange.shade900,
                      child: Padding(padding: const EdgeInsets.all(10), child: Text(l.t('testnet'))),
                    ),
                  const SizedBox(height: 12),
                  if (!_w.isConnected) ..._welcome() else ..._wallet(),
                  if (_busy != null) ...[
                    const SizedBox(height: 20),
                    Row(children: [
                      const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                      const SizedBox(width: 12),
                      Expanded(child: Text(l.t(_busy!))),
                    ]),
                  ],
                ],
              ),
      ),
    );
  }

  List<Widget> _welcome() => [
        Text(l.t('tagline'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 20),
        TextField(controller: _name, maxLength: 40, decoration: InputDecoration(labelText: l.t('name'))),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _busy != null
              ? null
              : () => _run('creating', () async {
                    await _w.createWallet(_name.text);
                    if (mounted) setState(() {});
                    await _refresh();
                  }),
          child: Text(l.t('create')),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: _busy != null
              ? null
              : () => _run('opening', () async {
                    await _w.openWallet();
                    if (mounted) setState(() {});
                    await _refresh();
                  }),
          child: Text(l.t('open')),
        ),
        const SizedBox(height: 10),
        TextButton(
          onPressed: _busy != null ? null : () => _openPage(RestorePage(wallet: _w, l: l)),
          child: Text(l.t('restore_title')),
        ),
      ];

  List<Widget> _wallet() {
    final addr = _w.address ?? '';
    return [
      Text(l.t('address'), style: Theme.of(context).textTheme.labelLarge),
      SelectableText(addr, style: const TextStyle(fontFamily: 'monospace')),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          icon: const Icon(Icons.copy, size: 18),
          label: Text(l.t('copy')),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: addr));
            _say(l.t('copied'));
          },
        ),
      ),
      const Divider(),
      Row(children: [
        Expanded(
          child: Text(
            '${l.t('balance')}: ${_balance == null ? '…' : formatStroops(_balance!)} XLM',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        IconButton(tooltip: l.t('refresh'), onPressed: _refresh, icon: const Icon(Icons.refresh)),
      ]),
      const Divider(),
      ..._security(),
      const Divider(),
      Text(l.t('send'), style: Theme.of(context).textTheme.titleMedium),
      TextField(
        controller: _to,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(labelText: l.t('to')),
      ),
      TextField(
        controller: _amount,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: l.t('amount')),
      ),
      const SizedBox(height: 10),
      FilledButton(
        onPressed: _busy != null ? null : _send,
        child: Text(l.t('send_btn')),
      ),
      if (_lastTx != null) ...[
        const SizedBox(height: 10),
        Text('${l.t('sent')}  ${l.t('tx')}: ${shortAddress(_lastTx!)}'),
        SelectableText('${AnkoraConfig.explorer}/tx/$_lastTx', style: const TextStyle(fontSize: 12)),
      ],
      const Divider(height: 40),
      OutlinedButton(
        onPressed: _busy != null
            ? null
            : () async {
                await _w.lock();
                if (mounted) setState(() => _balance = null);
              },
        child: Text(l.t('lock')),
      ),
      Text(l.t('lock_hint'), style: Theme.of(context).textTheme.bodySmall),
    ];
  }

  List<Widget> _security() {
    final k = _keys;
    final one = k != null && k.total < 2;
    return [
      Text(l.t('sec_title'), style: Theme.of(context).textTheme.titleMedium),
      Text(k == null ? '…' : '${l.t('sec_passkeys')}: ${k.passkeys}   ·   ${l.t('sec_backups')}: ${k.backups}'),
      if (one)
        Card(
          color: Colors.red.shade900,
          child: Padding(padding: const EdgeInsets.all(10), child: Text(l.t('sec_one_key'))),
        ),
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton(
          onPressed: _busy != null ? null : () => _openPage(RecoveryKitPage(wallet: _w, l: l)),
          child: Text(l.t('kit_title')),
        ),
        OutlinedButton(
          onPressed: _busy != null
              ? null
              : () => _run('adding_passkey', () async {
                    await _w.addPasskey(l.t('backup_device'));
                    _say(l.t('passkey_added'));
                    await _refresh();
                  }),
          child: Text(l.t('add_passkey')),
        ),
      ]),
    ];
  }

  Future<void> _send() async {
    final to = _to.text.trim();
    if (!AnkoraWallet.isValidRecipient(to)) {
      _say(l.t('err_address'));
      return;
    }
    final bad = checkAmount(_amount.text, available: _balance);
    if (bad != null) {
      _say(l.t(bad));
      return;
    }
    await _run('sending', () async {
      final r = await _w.sendXlm(to: to, amount: _amount.text);
      if (!mounted) return;
      setState(() {
        _lastTx = r.hash;
        _amount.clear();
      });
      _say(l.t('sent'));
      await _refresh();
    });
  }
}
