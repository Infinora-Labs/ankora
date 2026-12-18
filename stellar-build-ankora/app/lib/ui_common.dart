/// Small UI helpers shared by the screens.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'config.dart';

import 'i18n.dart';
import 'wallet.dart';

const okGreen = Color(0xFF2ECC71); // received / done / selected / copied
const sentRed = Color(0xFFFF5A5F); // sent

String errText(L10n l, Object e) => e is WalletError ? l.t(e.key) : l.t('err_network');

/// Error with its technical reason, so a screenshot tells us what broke.
Future<void> showWalletError(BuildContext context, L10n l, Object e) async {
  final detail = e is WalletError ? e.detail : e.toString();
  if (detail == null || detail.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errText(l, e))));
    return;
  }
  final short = detail.length > 400 ? '${detail.substring(0, 400)}…' : detail;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(errText(l, e)),
      content: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(l.t('err_detail'), style: Theme.of(ctx).textTheme.labelMedium),
          const SizedBox(height: 6),
          SelectableText(short, style: const TextStyle(fontSize: 12, fontFamily: 'monospace')),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(l.t('ok')))],
    ),
  );
}

void say(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

/// "CDZD…VHF7" + copy button.
class AddressLine extends StatelessWidget {
  const AddressLine({super.key, required this.address, required this.l});

  final String address;
  final L10n l;

  @override
  Widget build(BuildContext context) {
    final short = address.length <= 14 ? address : '${address.substring(0, 6)}…${address.substring(address.length - 6)}';
    return Row(children: [
      Expanded(child: Text(short, style: const TextStyle(fontFamily: 'monospace'))),
      CopyButton(text: address, l: l),
    ]);
  }
}

/// Spinner inside a full-width button while [busy].
Widget busyButton({required bool busy, required String label, required String busyLabel, VoidCallback? onPressed}) {
  return FilledButton(
    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
    onPressed: busy ? null : onPressed,
    child: busy
        ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 10),
            Text(busyLabel),
          ])
        : Text(label),
  );
}

String seconds(Stopwatch sw) => (sw.elapsedMilliseconds / 1000).toStringAsFixed(1);

/// Result of a transaction: time, FULL hash, copy, and explorer link.
class TxResultCard extends StatelessWidget {
  const TxResultCard({super.key, required this.l, required this.title, required this.hash, this.totalMs, this.networkMs});

  final L10n l;
  final String title;
  final String? hash;
  final int? totalMs;
  final int? networkMs;

  @override
  Widget build(BuildContext context) {
    final h = hash ?? '';
    final secs = <String>[
      if (networkMs != null) '${l.t('t_network')} ${(networkMs! / 1000).toStringAsFixed(1)} ${l.t('secs')}',
      if (totalMs != null) '${l.t('t_total')} ${(totalMs! / 1000).toStringAsFixed(1)} ${l.t('secs')}',
    ].join(' · ');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          if (secs.isNotEmpty) Text(secs),
          if (h.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(l.t('tx_hash'), style: Theme.of(context).textTheme.labelMedium),
            SelectableText(h, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
            HashButtons(l: l, hash: h),
          ],
        ]),
      ),
    );
  }
}

/// Copy hash + open it on stellar.expert.
class HashButtons extends StatelessWidget {
  const HashButtons({super.key, required this.l, required this.hash});

  final L10n l;
  final String hash;

  @override
  Widget build(BuildContext context) {
    return Wrap(spacing: 4, children: [
      CopyButton(text: hash, l: l, label: l.t('copy_hash')),
      TextButton.icon(
        icon: const Icon(Icons.open_in_new, size: 18),
        label: Text(l.t('explorer')),
        onPressed: () => openUrl(context, '${AnkoraConfig.explorer}/tx/$hash'),
      ),
    ]);
  }
}

Future<void> openUrl(BuildContext context, String url) async {
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    await Clipboard.setData(ClipboardData(text: url));
    if (context.mounted) say(context, l10nFallbackCopied);
  }
}

const l10nFallbackCopied = 'Link copied / लिंक कॉपी हो गया';


/// Copy button that turns into a green tick for 2 seconds after copying.
class CopyButton extends StatefulWidget {
  const CopyButton({super.key, required this.text, required this.l, this.label});

  final String text;
  final L10n l;
  final String? label; // null = icon only

  @override
  State<CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<CopyButton> {
  bool _done = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.text));
    if (!mounted) return;
    setState(() => _done = true);
    say(context, widget.l.t('copied'));
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _done = false);
  }

  @override
  Widget build(BuildContext context) {
    final icon = _done ? const Icon(Icons.check_circle, size: 20, color: okGreen) : const Icon(Icons.copy, size: 20);
    final label = widget.label;
    if (label == null) return IconButton(tooltip: widget.l.t('copy'), icon: icon, onPressed: _copy);
    return TextButton.icon(
      icon: icon,
      label: Text(_done ? widget.l.t('copied') : label, style: _done ? const TextStyle(color: okGreen) : null),
      onPressed: _copy,
    );
  }
}
