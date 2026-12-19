/// Ankora mobile v0.3 (Stellar TESTNET) — Infinora Labs, Apache-2.0.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import 'amounts.dart';
import 'chain.dart';
import 'config.dart';
import 'g_account.dart';
import 'i18n.dart';
import 'pages.dart';
import 'pools.dart' show Assets;
import 'pool_page.dart';
import 'recovery_ui.dart';
import 'notifications.dart';
import 'tokens_store.dart';
import 'wallet_registry.dart';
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
  final WalletRegistry _reg = WalletRegistry();
  final Notifs _notifs = Notifs();

  bool _starting = true;
  bool _adding = false; // showing "new / open wallet" while another is open
  bool _refreshing = false;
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
    _start();
  }

  Future<void> _start() async {
    await Future.wait([_reg.load(), _notifs.load()]);
    var ok = await _w.restore();
    if (ok) {
      final c = _w.address!;
      final cred = _w.credentialId;
      // v0.5 → v0.6: the wallet that was open becomes "Wallet 1"
      if (cred != null && _reg.wallets.every((e) => e.contractId != c)) {
        await _reg.add(contractId: c, credentialId: cred, name: _reg.nextName(l.t('wallet')));
      }
      final want = _reg.current;
      if (want != null && want.contractId != c) {
        try {
          await _w.switchTo(contractId: want.contractId, credentialId: want.credentialId);
        } catch (_) {/* stay on the restored one */}
      }
      await _reg.setActive(_w.address);
      await _useWallet();
    }
    if (!mounted) return;
    setState(() => _starting = false);
    if (ok) _refresh();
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

  void _resetView() {
    _balance = null;
    _gBal = null;
    _keys = null;
  }

  /// Switch to a saved wallet (no prompt; fingerprint comes when signing).
  /// After "lock" the fingerprint is asked first.
  Future<void> _switch(WalletEntry e, {bool askFingerprint = false}) async {
    await _run('switching', () async {
      if (askFingerprint) await _w.confirmWithPasskey(GAccount.challenge());
      await _w.switchTo(contractId: e.contractId, credentialId: e.credentialId);
      await _reg.setActive(e.contractId);
      _adding = false;
      _resetView();
      await _useWallet();
      await _refresh();
    });
  }

  Future<void> _walletSheet() async {
    final t = Theme.of(context).textTheme;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(12), children: [
          Text(l.t('my_wallets'), style: t.titleMedium),
          const SizedBox(height: 6),
          for (final e in _reg.wallets)
            ListTile(
              leading: Icon(e.contractId == _w.address ? Icons.check_circle : Icons.account_balance_wallet_outlined,
                  color: e.contractId == _w.address ? okGreen : null),
              title: Text(_wname(e.name)),
              subtitle: Text('${e.contractId.substring(0, 6)}…${e.contractId.substring(e.contractId.length - 6)}',
                  style: const TextStyle(fontFamily: 'monospace')),
              trailing: IconButton(
                icon: const Icon(Icons.edit, size: 20),
                tooltip: l.t('rename'),
                onPressed: () async {
                  Navigator.pop(ctx);
                  await _rename(e);
                },
              ),
              onTap: () {
                Navigator.pop(ctx);
                if (e.contractId != _w.address) _switch(e, askFingerprint: !_w.isConnected);
              },
            ),
          const Divider(),
          if (_reg.wallets.length < WalletRegistry.maxWallets)
            ListTile(
              leading: const Icon(Icons.add_circle_outline, color: okGreen),
              title: Text(l.t('new_wallet')),
              subtitle: Text(l.t('new_wallet_hint')),
              onTap: () {
                Navigator.pop(ctx);
                setState(() => _adding = true);
              },
            ),
        ]),
      ),
    );
  }

  Future<void> _rename(WalletEntry e) async {
    final ctl = TextEditingController(text: e.name);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.t('rename')),
        content: TextField(controller: ctl, maxLength: 30, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text), child: Text(l.t('ok'))),
        ],
      ),
    );
    ctl.dispose();
    if (v == null) return;
    await _reg.rename(e.contractId, v);
    if (mounted) setState(() {});
  }

  Future<void> _bell() async {
    final t = Theme.of(context).textTheme;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.7,
          child: Column(children: [
            Padding(padding: const EdgeInsets.all(12), child: Text(l.t('notifs'), style: t.titleMedium)),
            Expanded(
              child: _notifs.items.isEmpty
                  ? Center(child: Text(l.t('notifs_empty')))
                  : ListView(children: [
                      for (final n in _notifs.items)
                        ListTile(
                          leading: Icon(
                            switch (n.kind) { 'in' => Icons.south_west, 'out' => Icons.north_east, 'warn' => Icons.warning_amber, _ => Icons.info_outline },
                            color: switch (n.kind) { 'in' => okGreen, 'out' => sentRed, 'warn' => Colors.amber, _ => null },
                          ),
                          title: Text(n.text),
                          subtitle: Text('${n.time.day.toString().padLeft(2, '0')}/${n.time.month.toString().padLeft(2, '0')} '
                              '${n.time.hour.toString().padLeft(2, '0')}:${n.time.minute.toString().padLeft(2, '0')}'),
                        ),
                    ]),
            ),
            Text(l.t('notifs_note'), style: t.bodySmall, textAlign: TextAlign.center),
            const SizedBox(height: 8),
          ]),
        ),
      ),
    );
    await _notifs.markSeen();
    if (mounted) setState(() {});
  }

  /// Load the G account and tokens that belong to the open smart wallet.
  Future<void> _useWallet() async {
    final c = _w.address;
    await _g.useWallet(c);
    final saved = c == null ? <TokenInfo>[] : await TokenStore.load(c);
    _tokens = c == null
        ? []
        : [
            ...ChainReader.defaultTokens(),
            ...saved.where((t) => ChainReader.defaultTokens().every((d) => d.contract != t.contract)),
          ];
    _tokenBal.clear();
    _gBal = null;
    if (mounted) setState(() {});
  }

  /// ↻ button: spins, reloads everything, then says so.
  Future<void> _refreshTap() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await _refresh();
      if (mounted) say(context, l.t('refreshed'));
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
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
    await _notify();
  }

  /// Turns balance changes into 🔔 entries (and a daily backup reminder).
  Future<void> _notify() async {
    final c = _w.address;
    if (c == null) return;
    final name = _reg.current?.name ?? '';
    final b = _balance;
    if (b != null) {
      final d = await Notifs.balanceChange('C:$c', b);
      if (d != null && d != BigInt.zero) {
        final up = d > BigInt.zero;
        await _notifs.add('${up ? l.t('n_in') : l.t('n_out')} ${up ? '+' : '−'}${formatStroops(d.abs())} XLM · $name (C)',
            kind: up ? 'in' : 'out');
      }
    }
    final g = _gBal;
    if (g != null && _g.id != null) {
      final d = await Notifs.balanceChange('G:${_g.id}', toStroops(g.xlm));
      if (d != null && d.abs() > BigInt.from(1000000)) {
        final up = d > BigInt.zero;
        await _notifs.add('${up ? l.t('n_in') : l.t('n_out')} ${up ? '+' : '−'}${formatStroops(d.abs())} XLM · $name (G)',
            kind: up ? 'in' : 'out');
      }
    }
    final k = _keys;
    if (k != null && k.total < 2 && await Notifs.daily('backup_$c')) {
      await _notifs.add('${l.t('n_backup')} · $name', kind: 'warn');
    }
    if (mounted) setState(() {});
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
        toolbarHeight: 64,
        leadingWidth: 76,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Image.asset('assets/logo.png', width: 34, height: 34),
            Text(l.t('app'), style: const TextStyle(fontSize: 10, letterSpacing: 0.4)),
          ]),
        ),
        titleSpacing: 0,
        title: _reg.wallets.isEmpty
            ? null
            : TextButton.icon(
                onPressed: _busy == null ? _walletSheet : null,
                icon: const Icon(Icons.account_balance_wallet_outlined, size: 20),
                label: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                    child: Text(_w.isConnected ? _wname(_reg.current?.name ?? l.t('wallet')) : l.t('my_wallets'),
                        overflow: TextOverflow.ellipsis),
                  ),
                  const Icon(Icons.arrow_drop_down),
                ]),
              ),
        actions: [
          IconButton(
            tooltip: l.t('notifs'),
            onPressed: _bell,
            icon: Badge(
              isLabelVisible: _notifs.unread > 0,
              label: Text('${_notifs.unread}'),
              child: const Icon(Icons.notifications_none),
            ),
          ),
          TextButton(onPressed: widget.onLang, child: Text(l.t('lang'))),
        ],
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
                    if (!_w.isConnected || _adding) ..._welcome() else ..._wallet(),
                  ],
                ),
              ),
      ),
    );
  }

  List<Widget> _welcome() => [
        if (_adding)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.arrow_back),
              label: Text(l.t('back_to_wallet')),
              onPressed: () => setState(() => _adding = false),
            ),
          ),
        if (!_w.isConnected && _reg.wallets.isNotEmpty) ...[
          Text(l.t('my_wallets'), style: Theme.of(context).textTheme.titleMedium),
          for (final e in _reg.wallets)
            Card(
              child: ListTile(
                leading: const Icon(Icons.account_balance_wallet_outlined),
                title: Text(_wname(e.name)),
                subtitle: Text('${e.contractId.substring(0, 6)}…${e.contractId.substring(e.contractId.length - 6)}'),
                trailing: const Icon(Icons.fingerprint),
                onTap: _busy == null ? () => _switch(e, askFingerprint: true) : null,
              ),
            ),
          const Divider(height: 28),
        ],
        Text(l.t('tagline'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 20),
        TextField(
          controller: _name,
          maxLength: 30,
          decoration: InputDecoration(labelText: l.t('name'), hintText: _reg.nextName(l.t('wallet'))),
        ),
        const SizedBox(height: 8),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: _busy != null
              ? null
              : () => _run('creating', () async {
                    final name = _name.text.trim().isEmpty ? _reg.nextName(l.t('wallet')) : _name.text.trim();
                    final c = await _w.createWallet(name);
                    await _reg.add(contractId: c, credentialId: _w.credentialId ?? '', name: name);
                    _name.clear();
                    _adding = false;
                    _resetView();
                    await _useWallet();
                    await _notifs.add('${l.t('n_created')}: $name', kind: 'info');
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
                    final c = await _w.openWallet();
                    await _reg.add(contractId: c, credentialId: _w.credentialId ?? '', name: _reg.nextName(l.t('wallet')));
                    _adding = false;
                    _resetView();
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
              IconButton(
                tooltip: l.t('refresh'),
                onPressed: free && !_refreshing ? _refreshTap : null,
                icon: _refreshing
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh),
              ),
            ]),
            Text('${_balance == null ? '…' : formatStroops(_balance!)} XLM', style: t.headlineMedium),
            AddressLine(address: addr, l: l),
            for (final tk in _tokens)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('${_tokenBal[tk.contract] == null ? '…' : formatStroops(_tokenBal[tk.contract]!, decimals: tk.decimals)} ${tk.symbol}',
                    style: t.titleMedium),
              ),
            Wrap(spacing: 4, children: [
              TextButton.icon(
                icon: const Icon(Icons.add, size: 18),
                label: Text(l.t('add_token')),
                onPressed: free ? _addToken : null,
              ),
              if (_g.exists)
                TextButton.icon(
                  icon: const Icon(Icons.south, size: 18),
                  label: Text(l.t('to_g')),
                  onPressed: free
                      ? () => _openPage(SendPage(
                            l: l,
                            wallet: _w,
                            g: _g,
                            cBalance: _balance,
                            gBal: _gBal,
                            tokens: _tokens,
                            tokenBalances: Map.of(_tokenBal),
                            initialFrom: 'c',
                            initialTo: _g.id,
                          ))
                      : null,
                ),
            ]),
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
                  gBal: _gBal,
                  tokens: _tokens,
                  tokenBalances: Map.of(_tokenBal),
                ))
            : null, color: sentRed),
        _bigAction(Icons.qr_code, l.t('receive'), free
            ? () => _openPage(ReceivePage(l: l, cAddress: addr, gAddress: _g.id))
            : null, color: okGreen),
        _bigAction(Icons.swap_horiz, l.t('swap'), free ? () => _openPage(SwapPage(l: l, g: _g, topUp: _topUp)) : null),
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
            Text('${b?.xlm ?? '…'} XLM', style: t.titleLarge),
            if (b != null)
              Text('${l.t('spendable')}: ${b.spendableXlm} XLM · ${l.t('reserve_locked')}: ${b.reserve} XLM', style: t.bodySmall),
            if (b?.usdc != null) Text('${b!.usdc} USDC', style: t.titleMedium),
            if (b?.tinp != null) Text('${b!.tinp} TINP', style: t.titleMedium),
            AddressLine(address: gid, l: l),
            Text(l.t('g_warn'), style: t.bodySmall),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton(
                onPressed: free ? _moveToC : null,
                child: Text(l.t('g_move')),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.water_drop_outlined, size: 18),
                onPressed: free ? () => _openPage(PoolPage(l: l, g: _g, topUp: _topUp)) : null,
                label: Text(l.t('pool')),
              ),
            ]),
          ]),
        ),
      ),
    ];
  }

  Future<void> _moveToC() async {
    // fresh numbers: the reserve changes with trustlines / pool shares
    final b = await _g.balances().catchError((Object _) => _gBal ?? GBalances('0', null));
    if (mounted) setState(() => _gBal = b);
    final c = _w.address;
    if (c == null) return;
    final have = toStroops(b.spendableXlm);
    final keep = BigInt.zero;
    if (have <= BigInt.from(1000000)) {
      if (mounted) say(context, l.t('g_none_to_move'));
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

  /// C → G top-up used by Swap / Pool when G is short.
  Future<bool> _topUp(String code, String amount) async {
    final gid = _g.id;
    if (gid == null) return false;
    try {
      if (code == 'XLM') {
        await _w.sendXlm(to: gid, amount: amount);
      } else {
        final t = _tokens.where((x) => x.symbol == code).firstOrNull;
        if (t == null) throw WalletError('err_not_token');
        await _g.ensureTrust(code == 'USDC' ? Assets.usdc : Assets.tinp);
        await _w.sendToken(token: t.contract, decimals: t.decimals, to: gid, amount: amount);
      }
      if (mounted) say(context, '${l.t('topped_up')}: $amount $code');
      unawaited(_refresh());
      return true;
    } catch (e) {
      if (mounted) await showWalletError(context, l, e);
      return false;
    }
  }

  /// Auto names ("वॉलेट 1" / "Wallet 1") follow the language; own names stay.
  String _wname(String n) {
    final m = RegExp(r'^(वॉलेट|Wallet) (\d+)$').firstMatch(n);
    return m == null ? n : '${l.t('wallet')} ${m.group(2)}';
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
      // already shown
      if (mounted) say(context, l.t('token_exists'));
      return;
    }
    await _run('token_adding', () async {
      final info = await _w.chain.tokenInfo(picked);
      _tokens = [..._tokens, info];
      await TokenStore.save(c, _tokens.where((t) => ChainReader.defaultTokens().every((d) => d.contract != t.contract)).toList());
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
