/// v0.2 screens: Recovery Kit (make) and Restore with Recovery Kit.
library;

import 'package:flutter/material.dart';
import 'package:stellar_flutter_sdk/stellar_flutter_sdk.dart' show KeyPair;

import 'g_account.dart';
import 'i18n.dart';
import 'wallet.dart';

/// Groups a key in blocks of 4 so it is easier to copy by hand.
String groupKey(String k) {
  final b = StringBuffer();
  for (var i = 0; i < k.length; i += 4) {
    if (i > 0) b.write(i % 16 == 0 ? '\n' : ' ');
    b.write(k.substring(i, i + 4 > k.length ? k.length : i + 4));
  }
  return b.toString();
}

/// Makes the Recovery Kit: new backup key → owner writes it on paper →
/// types the last 6 characters → key is added to the wallet (passkey approves).
class RecoveryKitPage extends StatefulWidget {
  const RecoveryKitPage({super.key, required this.wallet, required this.g, required this.l});

  final AnkoraWallet wallet;
  final GAccount g;
  final L10n l;

  @override
  State<RecoveryKitPage> createState() => _RecoveryKitPageState();
}

class _RecoveryKitPageState extends State<RecoveryKitPage> {
  KeyPair? _kp;
  bool _busy = false;
  bool _done = false;
  String? _msg;
  final _last6 = TextEditingController();

  L10n get l => widget.l;

  @override
  void dispose() {
    _last6.dispose();
    _kp = null; // forget the secret
    super.dispose();
  }

  Future<void> _make() async {
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      final kp = await widget.wallet.newBackupKey();
      if (mounted) setState(() => _kp = kp);
    } catch (e) {
      if (mounted) setState(() => _msg = e is WalletError ? l.t(e.key) : l.t('err_network'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    final kp = _kp;
    if (kp == null) return;
    final secret = kp.secretSeed;
    if (_last6.text.trim().toUpperCase() != secret.substring(secret.length - 6)) {
      setState(() => _msg = l.t('kit_last6_wrong'));
      return;
    }
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      await widget.wallet.addBackupKey(kp.accountId);
      // The same backup key also guards the plain G account (if there is one).
      String? gNote;
      if (widget.g.exists) {
        try {
          await widget.g.addBackup(kp.accountId);
        } catch (e) {
          gNote = l.t('g_backup_failed');
        }
      }
      if (gNote != null && mounted) setState(() => _msg = gNote);
      if (mounted) {
        setState(() {
          _done = true;
          _kp = null; // the secret now lives only on the owner's paper
        });
      }
    } catch (e) {
      if (mounted) setState(() => _msg = e is WalletError ? l.t(e.key) : l.t('err_network'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final kp = _kp;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(l.t('kit_title'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (_done) ...[
              Text(l.t('kit_done'), style: t.titleMedium),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l.t('ok'))),
            ] else if (kp == null) ...[
              Text(l.t('kit_intro')),
              const SizedBox(height: 16),
              FilledButton(onPressed: _busy ? null : _make, child: Text(l.t('kit_make'))),
            ] else ...[
              Card(
                color: Colors.red.shade900,
                child: Padding(padding: const EdgeInsets.all(12), child: Text(l.t('kit_warn'))),
              ),
              const SizedBox(height: 12),
              Text(l.t('kit_wallet'), style: t.labelLarge),
              Text(groupKey(widget.wallet.address ?? ''), style: const TextStyle(fontFamily: 'monospace')),
              const SizedBox(height: 12),
              Text(l.t('kit_secret'), style: t.labelLarge),
              // Not selectable on purpose (no clipboard); screenshots are blocked (FLAG_SECURE).
              Text(groupKey(kp.secretSeed), style: const TextStyle(fontFamily: 'monospace', fontSize: 18)),
              const SizedBox(height: 16),
              Text(l.t('kit_heritage'), style: t.bodySmall),
              const SizedBox(height: 16),
              TextField(
                controller: _last6,
                maxLength: 6,
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(labelText: l.t('kit_last6')),
              ),
              FilledButton(onPressed: _busy ? null : _confirm, child: Text(l.t('kit_add'))),
            ],
            if (_busy) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
            if (_msg != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_msg!, style: TextStyle(color: Colors.red.shade300))),
          ],
        ),
      ),
    );
  }
}

/// New phone: wallet address + backup secret from the paper Recovery Kit.
class RestorePage extends StatefulWidget {
  const RestorePage({super.key, required this.wallet, required this.g, required this.l});

  final AnkoraWallet wallet;
  final GAccount g;
  final L10n l;

  @override
  State<RestorePage> createState() => _RestorePageState();
}

class _RestorePageState extends State<RestorePage> {
  final _addr = TextEditingController();
  final _secret = TextEditingController();
  final _device = TextEditingController();
  bool _show = false;
  bool _busy = false;
  String? _msg;

  L10n get l => widget.l;

  @override
  void dispose() {
    _addr.dispose();
    _secret.clear();
    _secret.dispose();
    _device.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      await widget.wallet.restoreWithKit(
        walletAddress: _addr.text.replaceAll(RegExp(r'\s'), ''),
        backupSecret: _secret.text,
        deviceName: _device.text,
      );
      // Bring back the plain G account too, if the backup key guards one.
      try {
        await widget.g.useWallet(widget.wallet.address);
        await widget.g.recover(_secret.text.replaceAll(RegExp(r'\s'), '').toUpperCase());
      } catch (_) {/* the smart wallet is back; G can be retried later */}
      _secret.clear();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _msg = e is WalletError ? l.t(e.key) : l.t('err_network'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(l.t('restore_title'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(l.t('restore_intro')),
            const SizedBox(height: 12),
            TextField(
              controller: _addr,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(labelText: l.t('kit_wallet')),
            ),
            TextField(
              controller: _secret,
              obscureText: !_show,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.visiblePassword,
              decoration: InputDecoration(
                labelText: l.t('kit_secret'),
                suffixIcon: IconButton(
                  icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _show = !_show),
                ),
              ),
            ),
            TextField(controller: _device, maxLength: 40, decoration: InputDecoration(labelText: l.t('device_name'))),
            const SizedBox(height: 8),
            FilledButton(onPressed: _busy ? null : _restore, child: Text(l.t('restore_btn'))),
            if (_busy) ...[
              const SizedBox(height: 16),
              Text(l.t('restoring')),
              const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
            ],
            if (_msg != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_msg!, style: TextStyle(color: Colors.red.shade300))),
          ],
        ),
      ),
    );
  }
}

/// One-time fix for v0.2 wallets: passkey + backup key together install
/// "any one key is enough", so sending works with the fingerprint alone.
class RepairPage extends StatefulWidget {
  const RepairPage({super.key, required this.wallet, required this.l});

  final AnkoraWallet wallet;
  final L10n l;

  @override
  State<RepairPage> createState() => _RepairPageState();
}

class _RepairPageState extends State<RepairPage> {
  final _secret = TextEditingController();
  bool _show = false;
  bool _busy = false;
  String? _msg;

  L10n get l => widget.l;

  @override
  void dispose() {
    _secret.clear();
    _secret.dispose();
    super.dispose();
  }

  Future<void> _repair() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      await widget.wallet.repairWithBackup(_secret.text);
      _secret.clear();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      final detail = e is WalletError && e.detail != null ? '\n\n${e.detail}' : '';
      if (mounted) setState(() => _msg = '${e is WalletError ? l.t(e.key) : l.t('err_network')}$detail');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(l.t('repair_title'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(l.t('repair_intro')),
            const SizedBox(height: 12),
            TextField(
              controller: _secret,
              obscureText: !_show,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.visiblePassword,
              decoration: InputDecoration(
                labelText: l.t('kit_secret'),
                suffixIcon: IconButton(
                  icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _show = !_show),
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: _busy ? null : _repair,
              child: Text(l.t('repair_btn')),
            ),
            if (_busy) ...[
              const SizedBox(height: 16),
              Text(l.t('repairing')),
              const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
            ],
            if (_msg != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: SelectableText(_msg!, style: TextStyle(color: Colors.red.shade300)),
              ),
          ],
        ),
      ),
    );
  }
}
