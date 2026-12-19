/// Ankora mobile v0.3 (Stellar TESTNET) — Infinora Labs, Apache-2.0.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import 'amounts.dart';
import 'chain.dart';
import 'config.dart';
import 'g_account.dart';
import 'i18n.dart';
import 'pages.dart';
import 'pools.dart';
import 'browser_page.dart';
import 'pool_page.dart';
import 'recovery_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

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
  int _tab = 0; // bottom bar: wallet · market · swap · discover · me
  bool _hide = false; // 👁 hide amounts
  String _cur = 'INR'; // shown currency
  String _assetTab = 'coins'; // coins · defi · perms
  final Map<String, MyPosition> _pos = {}; // pool positions of G
  static const _store = FlutterSecureStorage();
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
    _cur = await _store.read(key: 'ankora_currency') ?? 'INR';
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
    _pos.clear();
    if (c != null) await _loadCache();
    if (mounted) setState(() {});
  }

  // --- instant start: last balances are shown at once, fresh ones replace them ---
  String get _cacheKey => 'ankora_cache_${_w.address}';

  Future<void> _loadCache() async {
    try {
      final raw = await _store.read(key: _cacheKey);
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      _balance = j['c'] == null ? null : BigInt.parse(j['c'] as String);
      final g = j['g'] as Map<String, dynamic>?;
      if (g != null && _g.exists) {
        _gBal = GBalances(g['x'] as String, g['u'] as String?, g['t'] as String?, g['s'] as String?, (g['r'] as String?) ?? '0');
      }
      final tb = (j['tb'] as Map<String, dynamic>?) ?? {};
      tb.forEach((k, v) => _tokenBal[k] = BigInt.parse(v as String));
      if (mounted) setState(() {});
    } catch (_) {/* no cache */}
  }

  Future<void> _saveCache() async {
    final g = _gBal;
    await _store.write(
      key: _cacheKey,
      value: jsonEncode({
        'c': _balance?.toString(),
        if (g != null) 'g': {'x': g.xlm, 'u': g.usdc, 't': g.tinp, 's': g.spendableXlm, 'r': g.reserve},
        'tb': {for (final e in _tokenBal.entries) e.key: e.value.toString()},
      }),
    );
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
      if (_g.exists) _loadPositions(),
    ]);
    await _notify();
    unawaited(_saveCache());
  }

  Future<void> _loadPositions() async {
    final id = _g.id;
    if (id == null) return;
    final ops = PoolOps();
    for (final entry in {'TINP': Assets.tinp, 'USDC': Assets.usdc}.entries) {
      try {
        final pool = await ops.load(entry.value);
        final me = await ops.position(id, pool);
        if (mounted) setState(() => _pos[entry.key] = me);
      } catch (_) {}
    }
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

  bool get _inWallet => _w.isConnected && !_adding;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: _inWallet ? _drawer() : null,
      appBar: AppBar(
        toolbarHeight: 60,
        leadingWidth: _inWallet ? 96 : 64,
        leading: Row(mainAxisSize: MainAxisSize.min, children: [
          if (_inWallet)
            Builder(
              builder: (ctx) => IconButton(
                tooltip: l.t('menu'),
                icon: const Icon(Icons.menu),
                onPressed: () => Scaffold.of(ctx).openDrawer(),
              ),
            ),
          Padding(
            padding: EdgeInsets.only(left: _inWallet ? 0 : 14),
            child: Image.asset('assets/logo.png', width: 32, height: 32),
          ),
        ]),
        titleSpacing: 4,
        title: _reg.wallets.isEmpty
            ? Text(l.t('app'))
            : TextButton(
                onPressed: _busy == null ? _walletSheet : null,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                    child: Text(_w.isConnected ? _wname(_reg.current?.name ?? l.t('wallet')) : l.t('my_wallets'),
                        overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16)),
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
          if (_inWallet)
            IconButton(tooltip: l.t('scan'), icon: const Icon(Icons.qr_code_scanner), onPressed: _scanToSend)
          else
            TextButton(onPressed: widget.onLang, child: Text(l.t('lang'))),
        ],
      ),
      bottomNavigationBar: _inWallet
          ? NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: [
                NavigationDestination(icon: const Icon(Icons.account_balance_wallet_outlined), selectedIcon: const Icon(Icons.account_balance_wallet), label: l.t('nav_wallet')),
                NavigationDestination(icon: const Icon(Icons.show_chart), label: l.t('nav_market')),
                NavigationDestination(icon: const Icon(Icons.swap_horiz), label: l.t('swap')),
                NavigationDestination(icon: const Icon(Icons.explore_outlined), selectedIcon: const Icon(Icons.explore), label: l.t('nav_discover')),
                NavigationDestination(icon: const Icon(Icons.person_outline), selectedIcon: const Icon(Icons.person), label: l.t('nav_me')),
              ],
            )
          : null,
      body: SafeArea(
        child: _starting
            ? const Center(child: CircularProgressIndicator())
            : !_inWallet
                ? ListView(padding: const EdgeInsets.all(16), children: [_busyCard(), ..._welcome()])
                : IndexedStack(index: _tab, children: [
                    _walletTab(),
                    _marketTab(),
                    SwapPage(l: l, g: _g, topUp: _topUp, embedded: true, onSwapped: _refresh),
                    _discoverTab(),
                    _meTab(),
                  ]),
      ),
    );
  }

  Widget _busyCard() => _busy == null
      ? const SizedBox.shrink()
      : Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 12),
              Expanded(child: Text(l.t(_busy!))),
            ]),
          ),
        );

  Widget _testnetBar() => !AnkoraConfig.isTestnet
      ? const SizedBox.shrink()
      : Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF2B2111),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF6B5320)),
          ),
          child: Text(l.t('testnet'), style: const TextStyle(color: Color(0xFFE3C17A), fontSize: 12)),
        );

  // ----------------------------------------------------------------- money
  String get _usdcC => ChainReader.usdcContract();
  String get _tinpC => ChainReader.tinpContract();

  double _d(String? v) => double.tryParse(v ?? '') ?? 0;
  double _units(BigInt? v, [int dec = 7]) => v == null ? 0 : v / BigInt.from(10).pow(dec);

  /// Totals over the smart wallet (C) and the G account.
  double get _xlmTotal => _units(_balance) + _d(_gBal?.xlm);
  double get _usdcTotal => _units(_tokenBal[_usdcC]) + _d(_gBal?.usdc);
  double get _tinpTotal => _units(_tokenBal[_tinpC]) + _d(_gBal?.tinp);

  double get _totalInr {
    final p = _prices;
    if (p == null) return 0;
    return _xlmTotal * p.xlmIn(_cur) + _usdcTotal * p.usdcIn(_cur);
  }

  String get _sym => currencies[_cur] ?? '';
  String _fmt(double v) => v >= 1000 ? v.toStringAsFixed(0) : v.toStringAsFixed(v < 1 ? 4 : 2);
  String _money(double v) => _hide ? '••••' : '$_sym${_fmt(v)}';

  Future<void> _pickCurrency() async {
    final v = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          Padding(padding: const EdgeInsets.all(14), child: Text(l.t('currency'), style: Theme.of(ctx).textTheme.titleMedium)),
          for (final e in currencies.entries)
            ListTile(
              leading: SizedBox(width: 40, child: Text(e.value, style: const TextStyle(fontSize: 18))),
              title: Text(e.key),
              trailing: e.key == _cur ? const Icon(Icons.check_circle, color: okGreen) : null,
              onTap: () => Navigator.pop(ctx, e.key),
            ),
        ]),
      ),
    );
    if (v == null) return;
    setState(() => _cur = v);
    await _store.write(key: 'ankora_currency', value: v);
  }
  String _amt(double v) => _hide ? '••••' : (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(v < 1 ? 7 : 4));

  // ----------------------------------------------------------------- wallet tab
  Widget _walletTab() {
    final free = _busy == null;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(padding: const EdgeInsets.all(14), children: [
        _testnetBar(),
        _busyCard(),
        _walletCard(),
        const SizedBox(height: 10),
        Row(children: [
          _bigAction(Icons.north_east, l.t('send_short'), free ? () => _openSend() : null, color: sentRed),
          _bigAction(Icons.south_west, l.t('receive'), free ? () => _openPage(ReceivePage(l: l, cAddress: _w.address ?? '', gAddress: _g.id)) : null, color: okGreen),
          _bigAction(Icons.swap_horiz, l.t('swap'), free ? () => setState(() => _tab = 2) : null),
          _bigAction(Icons.apps, l.t('more'), free ? _moreSheet : null),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          for (final t in const ['coins', 'defi', 'perms'])
            Padding(
              padding: const EdgeInsets.only(right: 18),
              child: InkWell(
                onTap: () => setState(() => _assetTab = t),
                child: Column(children: [
                  Text(l.t('tab_$t'),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: _assetTab == t ? FontWeight.w700 : FontWeight.w400,
                        color: _assetTab == t ? null : Colors.white54,
                      )),
                  const SizedBox(height: 4),
                  Container(width: 26, height: 3, color: _assetTab == t ? Colors.white : Colors.transparent),
                ]),
              ),
            ),
          const Spacer(),
          IconButton(
            tooltip: l.t('add_token'),
            icon: const Icon(Icons.add_circle_outline),
            onPressed: free ? _addToken : null,
          ),
        ]),
        const SizedBox(height: 6),
        if (_assetTab == 'coins') ..._coinRows(),
        if (_assetTab == 'defi') ..._defiRows(),
        if (_assetTab == 'perms') ..._permRows(),
      ]),
    );
  }

  Widget _walletCard() {
    final p = _prices;
    final ch = p?.xlmChange(_cur) ?? 0;
    final addr = _w.address ?? '';
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 10, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(colors: [Color(0xFF0F4C5C), Color(0xFF1586C9)], begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('${_wname(_reg.current?.name ?? l.t('wallet'))} · ${addr.length > 12 ? '${addr.substring(0, 4)}…${addr.substring(addr.length - 4)}' : addr}',
                style: const TextStyle(fontSize: 14, color: Colors.white70), overflow: TextOverflow.ellipsis),
          ),
          CopyButton(text: addr, l: l),
          IconButton(
            tooltip: l.t('refresh'),
            onPressed: _busy == null && !_refreshing ? _refreshTap : null,
            icon: _refreshing
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.refresh, color: Colors.white),
          ),
        ]),
        Row(children: [
          Flexible(
            child: Text(p == null ? '$_sym …' : _money(_totalInr),
                style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700, color: Colors.white), overflow: TextOverflow.ellipsis),
          ),
          IconButton(
            tooltip: l.t('hide'),
            icon: Icon(_hide ? Icons.visibility_off : Icons.visibility, color: Colors.white),
            onPressed: () => setState(() => _hide = !_hide),
          ),
          const Spacer(),
          TextButton(
            onPressed: _pickCurrency,
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            child: Text('$_sym $_cur ▾'),
          ),
        ]),
        if (p != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(8)),
            child: Text('XLM 24h ${ch >= 0 ? '+' : ''}${ch.toStringAsFixed(2)}%',
                style: TextStyle(fontSize: 12, color: ch >= 0 ? const Color(0xFF9CF0C0) : const Color(0xFFFFB0B0))),
          ),
      ]),
    );
  }

  Widget _coinRow({required String code, required double amount, double? priceInr, double? change, required VoidCallback onTap, Color? badge}) {
    final value = priceInr == null ? null : amount * priceInr;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: badge ?? const Color(0xFF1E3A4A),
            child: Text(code.length > 4 ? code.substring(0, 4) : code, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(code, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              Text(
                priceInr == null ? l.t('no_price') : '$_sym${_fmt(priceInr)}${change == null ? '' : '  ${change >= 0 ? '+' : ''}${change.toStringAsFixed(2)}%'}',
                style: TextStyle(fontSize: 13, color: change == null ? Colors.white54 : (change >= 0 ? okGreen : sentRed)),
              ),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(_amt(amount), style: const TextStyle(fontSize: 17)),
            Text(value == null ? '' : _money(value), style: const TextStyle(fontSize: 13, color: Colors.white54)),
          ]),
        ]),
      ),
    );
  }

  bool _showSmall = false;

  List<Widget> _coinRows() {
    final p = _prices;
    final rows = <({String code, double amount, double? price, double? change, Color? badge})>[
      (code: 'XLM', amount: _xlmTotal, price: p?.xlmIn(_cur), change: p?.xlmChange(_cur), badge: const Color(0xFF2B2B2B)),
      (code: 'USDC', amount: _usdcTotal, price: p?.usdcIn(_cur), change: p?.usdcChange(_cur), badge: const Color(0xFF2775CA)),
      (code: 'TINP', amount: _tinpTotal, price: null, change: null, badge: const Color(0xFF8A6A1F)),
      for (final t in _tokens.where((t) => t.contract != _usdcC && t.contract != _tinpC))
        (code: t.symbol, amount: _units(_tokenBal[t.contract], t.decimals), price: null, change: null, badge: null),
    ];
    final big = rows.where((r) => r.code == 'XLM' || r.amount > 0).toList();
    final small = rows.where((r) => r.code != 'XLM' && r.amount <= 0).toList();
    Widget row(dynamic r) => _coinRow(
          code: r.code as String,
          amount: r.amount as double,
          priceInr: r.price as double?,
          change: r.change as double?,
          badge: r.badge as Color?,
          onTap: () => _openAsset(r.code as String),
        );
    return [
      for (final r in big) row(r),
      if (small.isNotEmpty)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${l.t('zero_assets')} (${small.length})', style: const TextStyle(color: Colors.white54)),
          trailing: Icon(_showSmall ? Icons.expand_less : Icons.expand_more),
          onTap: () => setState(() => _showSmall = !_showSmall),
        ),
      if (_showSmall) for (final r in small) row(r),
      const Divider(height: 24),
      ..._gCard(),
    ];
  }

  List<Widget> _defiRows() {
    final t = Theme.of(context).textTheme;
    final rows = <Widget>[];
    _pos.forEach((code, me) {
      if (me.shares <= 0) return;
      rows.add(ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.water_drop_outlined),
        title: Text('XLM / $code ${l.t('pool')}'),
        subtitle: Text(_hide ? '••••' : '${me.valueA.toStringAsFixed(4)} XLM + ${me.valueB.toStringAsFixed(4)} $code'),
        onTap: () => _openPage(PoolPage(l: l, g: _g, topUp: _topUp)),
      ));
    });
    return [
      if (rows.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(l.t('defi_empty'), style: t.bodyMedium)),
      ...rows,
      const SizedBox(height: 8),
      OutlinedButton.icon(
        icon: const Icon(Icons.water_drop_outlined),
        label: Text(l.t('pool')),
        onPressed: _busy == null ? () => _openPage(PoolPage(l: l, g: _g, topUp: _topUp)) : null,
      ),
    ];
  }

  List<Widget> _permRows() => [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(l.t('perms_empty'), style: Theme.of(context).textTheme.bodyMedium),
        ),
        const Divider(height: 24),
        ..._security(),
      ];

  // ----------------------------------------------------------------- actions
  void _openSend({String? to, String? asset, String from = 'c'}) => _openPage(SendPage(
        l: l,
        wallet: _w,
        g: _g,
        cBalance: _balance,
        gBal: _gBal,
        tokens: _tokens,
        tokenBalances: Map.of(_tokenBal),
        initialFrom: from,
        initialTo: to,
        initialAsset: asset,
      ));

  Future<void> _scanToSend() async {
    final code = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => ScanPage(l: l)));
    if (code == null || !mounted) return;
    final a = extractAddress(code);
    if (a == null) {
      say(context, l.t('err_address'));
      return;
    }
    _openSend(to: a);
  }

  Future<void> _moreSheet() async {
    final free = _busy == null;
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        Widget tile(IconData i, String label, VoidCallback? onTap) => ListTile(
              leading: Icon(i),
              title: Text(label),
              onTap: onTap == null
                  ? null
                  : () {
                      Navigator.pop(ctx);
                      onTap();
                    },
            );
        return SafeArea(
          child: ListView(shrinkWrap: true, children: [
            tile(Icons.receipt_long, l.t('history'), free ? () => _openPage(HistoryPage(l: l, wallet: _w, g: _g)) : null),
            tile(Icons.water_drop_outlined, l.t('pool'), free ? () => _openPage(PoolPage(l: l, g: _g, topUp: _topUp)) : null),
            if (_g.exists) tile(Icons.south, l.t('to_g'), free ? () => _openSend(to: _g.id) : null),
            if (_g.exists) tile(Icons.north, l.t('g_move'), free ? _moveToC : null),
            tile(Icons.add_circle_outline, l.t('add_token'), free ? _addToken : null),
            tile(Icons.shield_outlined, l.t('kit_title'), free ? () => _openPage(RecoveryKitPage(wallet: _w, g: _g, l: l)) : null),
          ]),
        );
      },
    );
  }

  void _openAsset(String code) {
    final p = _prices;
    final isX = code == 'XLM';
    final cAmt = isX
        ? _units(_balance)
        : _units(_tokenBal[code == 'USDC' ? _usdcC : (code == 'TINP' ? _tinpC : _tokens.firstWhere((t) => t.symbol == code).contract)]);
    final gAmt = switch (code) { 'XLM' => _d(_gBal?.xlm), 'USDC' => _d(_gBal?.usdc), 'TINP' => _d(_gBal?.tinp), _ => 0.0 };
    final price = switch (code) { 'XLM' => p?.xlmIn(_cur), 'USDC' => p?.usdcIn(_cur), _ => null };
    final change = switch (code) { 'XLM' => p?.xlmChange(_cur), 'USDC' => p?.usdcChange(_cur), _ => null };
    final t = Theme.of(context).textTheme;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(code, style: t.headlineSmall),
            if (price != null)
              Text('$_sym${_fmt(price)}  ${change == null ? '' : '${change >= 0 ? '+' : ''}${change.toStringAsFixed(2)}% (24h)'}',
                  style: TextStyle(color: (change ?? 0) >= 0 ? okGreen : sentRed)),
            const SizedBox(height: 12),
            Text('${l.t('total')}: ${_amt(cAmt + gAmt)} $code${price == null ? '' : '  ·  ${_money((cAmt + gAmt) * price)}'}', style: t.titleMedium),
            Text('${l.t('c_short')}: ${_amt(cAmt)}'),
            if (_g.exists) Text('${l.t('g_short')}: ${_amt(gAmt)}${isX && _gBal != null ? '  (${l.t('spendable')} ${_gBal!.spendableXlm})' : ''}'),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.north_east),
                  label: Text(l.t('send_short')),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _openSend(asset: code);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.south_west),
                  label: Text(l.t('receive')),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _openPage(ReceivePage(l: l, cAddress: _w.address ?? '', gAddress: _g.id));
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.swap_horiz),
                  label: Text(l.t('swap')),
                  onPressed: () {
                    Navigator.pop(ctx);
                    setState(() => _tab = 2);
                  },
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }

  // ----------------------------------------------------------------- market tab
  Widget _marketTab() {
    final p = _prices;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(padding: const EdgeInsets.all(14), children: [
        Text(l.t('nav_market'), style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        if (p == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        if (p != null) ...[
          Align(alignment: Alignment.centerRight, child: TextButton(onPressed: _pickCurrency, child: Text('$_sym $_cur ▾'))),
          _coinRow(code: 'XLM', amount: 0, priceInr: p.xlmIn(_cur), change: p.xlmChange(_cur), badge: const Color(0xFF2B2B2B), onTap: () => _openAsset('XLM')),
          _coinRow(code: 'USDC', amount: 0, priceInr: p.usdcIn(_cur), change: p.usdcChange(_cur), badge: const Color(0xFF2775CA), onTap: () => _openAsset('USDC')),
        ],
        if (AnkoraConfig.isTestnet) ...[
          const Divider(height: 28),
          Text(l.t('price_note'), style: Theme.of(context).textTheme.bodySmall),
        ],
      ]),
    );
  }

  // ----------------------------------------------------------------- discover tab
  static const _apps = <({String name, String hi, String url, IconData icon})>[
    (name: 'Infinora', hi: 'सोशल + points', url: 'https://infinora-six.vercel.app', icon: Icons.public),
    (name: 'Gita', hi: 'गीता — the scientific book', url: 'https://geetatest.infinoraworld.com', icon: Icons.menu_book),
    (name: 'Gilli Danda', hi: 'देसी खेल', url: 'https://game-test.infinoraworld.com', icon: Icons.sports_cricket),
    (name: 'Proof of Mind', hi: 'दिमाग़ी पहेलियाँ', url: 'https://pom.infinoraworld.com', icon: Icons.psychology),
  ];

  final _urlCtl = TextEditingController();

  Future<void> _openBrowser(String url, {String? title, bool known = true}) async {
    var u = url.trim();
    if (u.isEmpty) return;
    if (!u.contains('://')) u = u.contains('.') && !u.contains(' ') ? 'https://$u' : 'https://duckduckgo.com/?q=${Uri.encodeComponent(u)}';
    if (!known) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(Uri.tryParse(u)?.host ?? u),
          content: Text(l.t('unknown_site')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.t('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l.t('open_link'))),
          ],
        ),
      );
      if (go != true || !mounted) return;
    }
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => BrowserPage(l: l, url: u, title: title)));
  }

  Widget _discoverTab() {
    return ListView(padding: const EdgeInsets.all(14), children: [
      Text(l.t('nav_discover'), style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      TextField(
        controller: _urlCtl,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.go,
        decoration: InputDecoration(
          hintText: l.t('url_hint'),
          prefixIcon: const Icon(Icons.search),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          isDense: true,
        ),
        onSubmitted: (v) => _openBrowser(v, known: false),
      ),
      const SizedBox(height: 10),
      Text(l.t('discover_note'), style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 8),
      for (final a in _apps)
        Card(
          child: ListTile(
            leading: Icon(a.icon, size: 30),
            title: Text(a.name),
            subtitle: Text(a.hi),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => _openBrowser(a.url, title: a.name),
          ),
        ),
    ]);
  }

  // ----------------------------------------------------------------- me tab
  Widget _meTab() {
    final t = Theme.of(context).textTheme;
    return ListView(padding: const EdgeInsets.all(14), children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.account_balance_wallet_outlined),
        title: Text(l.t('my_wallets')),
        subtitle: Text('${_reg.wallets.length} · ${_wname(_reg.current?.name ?? '')}'),
        onTap: _walletSheet,
      ),
      if (_reg.current != null)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.edit_outlined),
          title: Text(l.t('rename')),
          onTap: () => _rename(_reg.current!),
        ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.translate),
        title: Text(l.t('language')),
        trailing: TextButton(onPressed: widget.onLang, child: Text(l.t('lang'))),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.currency_exchange),
        title: Text(l.t('currency')),
        trailing: TextButton(onPressed: _pickCurrency, child: Text('$_sym $_cur')),
      ),
      const Divider(height: 24),
      ..._security(),
      const Divider(height: 24),
      Text(l.t('about'), style: t.titleSmall),
      Text('Ankora v0.7 · ${AnkoraConfig.isTestnet ? 'Stellar TESTNET' : 'Stellar'}', style: t.bodySmall),
      Text(l.t('price_source'), style: t.bodySmall),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        icon: const Icon(Icons.lock_outline),
        label: Text(l.t('lock')),
        onPressed: _busy == null ? _lock : null,
      ),
      Text(l.t('lock_hint'), style: t.bodySmall),
    ]);
  }

  Future<void> _lock() async {
    await _w.lock();
    await _g.useWallet(null);
    if (mounted) {
      setState(() {
        _balance = null;
        _gBal = null;
        _tokens = [];
        _tokenBal.clear();
        _pos.clear();
        _tab = 0;
      });
    }
  }

  Drawer _drawer() => Drawer(
        child: SafeArea(
          child: ListView(children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Image.asset('assets/logo.png', width: 44, height: 44),
                const SizedBox(width: 10),
                Text(l.t('app'), style: Theme.of(context).textTheme.titleLarge),
              ]),
            ),
            ListTile(
              leading: const Icon(Icons.account_balance_wallet_outlined),
              title: Text(l.t('my_wallets')),
              onTap: () {
                Navigator.pop(context);
                _walletSheet();
              },
            ),
            ListTile(
              leading: const Icon(Icons.shield_outlined),
              title: Text(l.t('kit_title')),
              onTap: () {
                Navigator.pop(context);
                _openPage(RecoveryKitPage(wallet: _w, g: _g, l: l));
              },
            ),
            ListTile(
              leading: const Icon(Icons.fingerprint),
              title: Text(l.t('add_passkey')),
              onTap: () {
                Navigator.pop(context);
                _run('adding_passkey', () async {
                  await _w.addPasskey(l.t('backup_device'));
                  if (mounted) say(context, l.t('passkey_added'));
                  await _refresh();
                });
              },
            ),
            ListTile(
              leading: const Icon(Icons.receipt_long),
              title: Text(l.t('history')),
              onTap: () {
                Navigator.pop(context);
                _openPage(HistoryPage(l: l, wallet: _w, g: _g));
              },
            ),
            ListTile(
              leading: const Icon(Icons.translate),
              title: Text(l.t('language')),
              trailing: Text(l.t('lang')),
              onTap: () {
                Navigator.pop(context);
                widget.onLang();
              },
            ),
            ListTile(
              leading: const Icon(Icons.lock_outline),
              title: Text(l.t('lock')),
              onTap: () {
                Navigator.pop(context);
                _lock();
              },
            ),
          ]),
        ),
      );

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
          child: FilledButton(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              backgroundColor: const Color(0xFF1B2329),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: onTap,
            child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon, color: color), const SizedBox(height: 4), Text(label)]),
          ),
        ),
      );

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
