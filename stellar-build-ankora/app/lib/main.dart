/// Ankora mobile v0.3 (Stellar TESTNET) — Infinora Labs, Apache-2.0.
library;

import 'package:flutter/material.dart';

import 'amounts.dart';
import 'chain.dart';
import 'config.dart';
import 'g_account.dart';
import 'i18n.dart';
import 'pages.dart';
import 'recovery_ui.dart';
import 'tokens_store.dart';
import 'ui_common.dart';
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
        // colours of the logo: deep navy, teal shield, gold
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1FA7B8), brightness: Brightness.dark),
        useMaterial3: true,
        segmentedButtonTheme: const SegmentedButtonThemeData(
          selectedIcon: Icon(Icons.check_circle, color: okGreen),
        ),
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
  late final GAccount _g = GAccount(gate: () => _w.confirmRecent(GAccount.challenge()));
  final _name = TextEditingController();

  bool _starting = true;
  String? _busy; // i18n key of the running step
  BigInt? _balance;
  GBalances? _gBal;
  KeyCount? _keys;
  List<TokenInfo> _tokens = [];
  final Map<String, BigInt> _tokenBal = {};
  Prices? _prices;

  L10n get l => widget.l;

  @override
  void initState() {
    super.initState();
    _w.restore().then((ok) async {
      if (ok) await _useWallet();
      if (!mounted) return;
      setState(() => _starting = false);
      if (ok) _refresh();
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _run(String busyKey, Future<void> Function() job) async {
    if (_busy != null) return; // one action at a time
    setState(() => _busy = busyKey);
    try {
      await job();
    } catch (e) {
      if (mounted) await showWalletError(context, l, e);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  /// Load the G account and tokens that belong to the open smart wallet.
  Future<void> _useWallet() async {
    final c = _w.address;
    await _g.useWallet(c);
    _tokens = c == null ? [] : await TokenStore.load(c);
    _tokenBal.clear();
    _gBal = null;
    if (mounted) setState(() {});
  }

  /// Balances, tokens, prices and key list load at the same time.
  Future<void> _refresh() async {
    await Future.wait([
      Prices.fetch().then((p) {
        if (p != null && mounted) setState(() => _prices = p);
      }),
      for (final t in _tokens)
        _w.tokenBalance(t.contract).then((b) {
          if (mounted) setState(() => _tokenBal[t.contract] = b);
        }).catchError((Object _) {}),
      _w.balance().then((b) {
        if (mounted) setState(() => _balance = b);
      }).catchError((Object e) {
        if (mounted) say(context, errText(l, e));
      }),
      if (_g.exists)
        _g.balances().then((b) {
          if (mounted) setState(() => _gBal = b);
        }).catchError((Object _) {}),
      _w.keyCount().then((k) {
        if (mounted) setState(() => _keys = k);
      }).catchError((Object _) {/* shown as "…" */}),
    ]);
  }

  Future<void> _openPage(Widget page) async {
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => page));
    if (changed == true && _w.isConnected && _g.id == null) await _useWallet();
    if (mounted) setState(() {});
    if (changed == true && mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        title: Column(mainAxisSize: MainAxisSize.min, children: [
          Image.asset('assets/logo.png', width: 40, height: 40),
          const SizedBox(height: 2),
          Text(l.t('app'), style: const TextStyle(fontSize: 12, letterSpacing: 0.5)),
        ]),
        centerTitle: true,
        actions: [TextButton(onPressed: widget.onLang, child: Text(l.t('lang')))],
      ),
      body: SafeArea(
        child: _starting
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _w.isConnected ? _refresh : () async {},
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (AnkoraConfig.isTestnet)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2B2111), // dark amber: visible, not glaring
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFF6B5320)),
                        ),
                        child: Text(l.t('testnet'), style: const TextStyle(color: Color(0xFFE3C17A))),
                      ),
                    if (_busy != null)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(children: [
                            const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                            const SizedBox(width: 12),
                            Expanded(child: Text(l.t(_busy!))),
                          ]),
                        ),
                      ),
                    const SizedBox(height: 8),
                    if (!_w.isConnected) ..._welcome() else ..._wallet(),
                  ],
                ),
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
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: _busy != null
              ? null
              : () => _run('creating', () async {
                    await _w.createWallet(_name.text);
                    await _useWallet();
                    await _refresh();
                  }),
          child: Text(l.t('create')),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: _busy != null
              ? null
              : () => _run('opening', () async {
                    await _w.openWallet();
                    await _useWallet();
                    await _refresh();
                  }),
          child: Text(l.t('open')),
        ),
        const SizedBox(height: 10),
        TextButton(
          onPressed: _busy != null ? null : () => _openPage(RestorePage(wallet: _w, g: _g, l: l)),
          child: Text(l.t('restore_title')),
        ),
      ];

  Widget _bigAction(IconData icon, String label, VoidCallback? onTap, {Color? color}) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: FilledButton.tonal(
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
            onPressed: onTap,
            child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon, color: color), const SizedBox(height: 4), Text(label)]),
          ),
        ),
      );

  List<Widget> _wallet() {
    final addr = _w.address ?? '';
    final t = Theme.of(context).textTheme;
    final free = _busy == null;
    return [
      // Smart wallet (C)
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(l.t('c_title'), style: t.labelLarge)),
              IconButton(tooltip: l.t('refresh'), onPressed: free ? _refresh : null, icon: const Icon(Icons.refresh)),
            ]),
            Text('${_balance == null ? '…' : formatStroops(_balance!)} XLM', style: t.headlineMedium),
            AddressLine(address: addr, l: l),
            for (final tk in _tokens)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('${_tokenBal[tk.contract] == null ? '…' : formatStroops(_tokenBal[tk.contract]!, decimals: tk.decimals)} ${tk.symbol}',
                    style: t.titleMedium),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.add, size: 18),
                label: Text(l.t('add_token')),
                onPressed: free ? _addToken : null,
              ),
            ),
            if (_prices != null)
              Text(
                'XLM ₹${_prices!.xlmInr.toStringAsFixed(2)} (\$${_prices!.xlmUsd.toStringAsFixed(3)}) · USDC ₹${_prices!.usdcInr.toStringAsFixed(2)}\n${l.t('price_note')}',
                style: t.bodySmall,
              ),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      Row(children: [
        _bigAction(Icons.north_east, l.t('send_short'), free
            ? () => _openPage(SendPage(
                  l: l,
                  wallet: _w,
                  g: _g,
                  cBalance: _balance,
                  gXlm: _gBal?.xlm,
                  tokens: _tokens,
                  tokenBalances: Map.of(_tokenBal),
                ))
            : null, color: sentRed),
        _bigAction(Icons.qr_code, l.t('receive'), free
            ? () => _openPage(ReceivePage(l: l, cAddress: addr, gAddress: _g.id))
            : null, color: okGreen),
        _bigAction(Icons.swap_horiz, l.t('swap'), free ? () => _openPage(SwapPage(l: l, g: _g)) : null),
        _bigAction(Icons.receipt_long, l.t('history_short'), free ? () => _openPage(HistoryPage(l: l, wallet: _w, g: _g)) : null),
      ]),
      const SizedBox(height: 12),
      ..._gCard(),
      const SizedBox(height: 12),
      ..._security(),
      const Divider(height: 32),
      OutlinedButton(
        onPressed: free
            ? () async {
                await _w.lock();
                await _g.useWallet(null);
                if (mounted) {
                  setState(() {
                    _balance = null;
                    _gBal = null;
                    _tokens = [];
                    _tokenBal.clear();
                  });
                }
              }
            : null,
        child: Text(l.t('lock')),
      ),
      Text(l.t('lock_hint'), style: t.bodySmall),
    ];
  }

  // Plain G account
  List<Widget> _gCard() {
    final t = Theme.of(context).textTheme;
    final free = _busy == null;
    final gid = _g.id;
    if (gid == null) {
      return [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.t('g_title'), style: t.labelLarge),
              const SizedBox(height: 4),
              Text(l.t('g_hint'), style: t.bodySmall),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: free
                    ? () => _run('g_creating', () async {
                          final backups = await _w.backupKeyIds();
                          await _g.create(backups);
                          if (mounted) setState(() {});
                          await _refresh();
                        })
                    : null,
                child: Text(l.t('g_create')),
              ),
            ]),
          ),
        ),
      ];
    }
    final b = _gBal;
    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l.t('g_title'), style: t.labelLarge),
            Text('${b?.xlm ?? '…'} XLM${b?.usdc == null ? '' : '   ·   ${b!.usdc} USDC'}', style: t.titleLarge),
            AddressLine(address: gid, l: l),
            Text(l.t('g_warn'), style: t.bodySmall),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: free ? _moveToC : null,
              child: Text(l.t('g_move')),
            ),
          ]),
        ),
      ),
    ];
  }

  Future<void> _moveToC() async {
    final b = _gBal;
    final c = _w.address;
    if (b == null || c == null) return;
    final have = toStroops(b.xlm);
    final keep = toStroops(AnkoraConfig.gKeepXlm);
    if (have <= keep) {
      say(context, l.t('g_none_to_move'));
      return;
    }
    final amount = formatStroops(have - keep);
    final sw = Stopwatch()..start();
    await _run('g_moving', () async {
      final r = await _g.send(to: c, amount: amount);
      sw.stop();
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            content: SingleChildScrollView(
              child: TxResultCard(l: l, title: '${l.t('g_moved')} ($amount XLM)', hash: r.hash, totalMs: sw.elapsedMilliseconds, networkMs: r.networkMs),
            ),
            actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(l.t('ok')))],
          ),
        );
      }
      await _refresh();
    });
  }

  Future<void> _addToken() async {
    final c = _w.address;
    if (c == null) return;
    final ctl = TextEditingController();
    final usdc = ChainReader.usdcContract();
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.t('add_token')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l.t('add_token_hint'), style: Theme.of(ctx).textTheme.bodySmall),
          TextField(controller: ctl, autocorrect: false, decoration: InputDecoration(labelText: l.t('token_contract'))),
          const SizedBox(height: 8),
          ActionChip(label: const Text('USDC (testnet)'), onPressed: () => Navigator.of(ctx).pop(usdc)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(l.t('cancel'))),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(ctl.text.trim().toUpperCase()), child: Text(l.t('add'))),
        ],
      ),
    );
    ctl.dispose();
    if (picked == null || picked.isEmpty) return;
    if (!AnkoraWallet.isContractAddress(picked)) {
      if (mounted) say(context, l.t('err_address'));
      return;
    }
    if (_tokens.any((t) => t.contract == picked) || picked == AnkoraConfig.nativeToken) {
      if (mounted) say(context, l.t('token_exists'));
      return;
    }
    await _run('token_adding', () async {
      final info = await _w.chain.tokenInfo(picked);
      _tokens = [..._tokens, info];
      await TokenStore.save(c, _tokens);
      if (mounted) say(context, '${info.symbol} ${l.t('token_added')}');
      await _refresh();
    });
  }

  List<Widget> _security() {
    final k = _keys;
    final one = k != null && k.total < 2;
    final free = _busy == null;
    return [
      Text(l.t('sec_title'), style: Theme.of(context).textTheme.titleMedium),
      Text(k == null ? '…' : '${l.t('sec_passkeys')}: ${k.passkeys}   ·   ${l.t('sec_backups')}: ${k.backups}'),
      if (k != null && k.needsRepair) ...[
        Card(
          color: Colors.red.shade900,
          child: Padding(padding: const EdgeInsets.all(10), child: Text(l.t('sec_needs_repair'))),
        ),
        FilledButton(
          onPressed: free ? () => _openPage(RepairPage(wallet: _w, l: l)) : null,
          child: Text(l.t('repair_title')),
        ),
        const SizedBox(height: 6),
      ],
      if (one)
        Card(
          color: Colors.red.shade900,
          child: Padding(padding: const EdgeInsets.all(10), child: Text(l.t('sec_one_key'))),
        ),
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton(
          onPressed: free ? () => _openPage(RecoveryKitPage(wallet: _w, g: _g, l: l)) : null,
          child: Text(l.t('kit_title')),
        ),
        OutlinedButton(
          onPressed: free
              ? () => _run('adding_passkey', () async {
                    await _w.addPasskey(l.t('backup_device'));
                    if (mounted) say(context, l.t('passkey_added'));
                    await _refresh();
                  })
              : null,
          child: Text(l.t('add_passkey')),
        ),
      ]),
    ];
  }
}
