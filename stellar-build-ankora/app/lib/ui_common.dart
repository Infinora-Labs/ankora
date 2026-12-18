/// Small UI helpers shared by the screens.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'i18n.dart';
import 'wallet.dart';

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
      IconButton(
        tooltip: l.t('copy'),
        icon: const Icon(Icons.copy, size: 20),
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: address));
          if (context.mounted) say(context, l.t('copied'));
        },
      ),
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
