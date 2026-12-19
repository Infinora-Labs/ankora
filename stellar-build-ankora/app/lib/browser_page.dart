/// v0.8 — Ankora's in-app DApp browser, open like Chrome (standing rule,
/// docs/ECOSYSTEM.md): picture-in-picture, downloads, uploads, camera / mic,
/// fullscreen, new windows. Ankora adds safety only: the real domain + 🔒,
/// a warning before unknown sites, and permission prompts the user decides.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

import 'i18n.dart';
import 'ui_common.dart';

const _window = MethodChannel('ankora/window');

class BrowserPage extends StatefulWidget {
  const BrowserPage({super.key, required this.l, required this.url, this.title});

  final L10n l;
  final String url;
  final String? title;

  @override
  State<BrowserPage> createState() => _BrowserPageState();
}

class _BrowserPageState extends State<BrowserPage> {
  InAppWebViewController? _web;
  double _progress = 0;
  late Uri _uri = Uri.parse(widget.url);
  bool _canBack = false;

  L10n get l => widget.l;

  @override
  void initState() {
    super.initState();
    _window.invokeMethod<void>('browserMode', true).catchError((Object _) {});
  }

  @override
  void dispose() {
    _window.invokeMethod<void>('browserMode', false).catchError((Object _) {});
    super.dispose();
  }

  Future<bool> _ask(String what) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_uri.host),
        content: Text('${l.t('site_wants')} $what'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.t('deny'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l.t('allow'))),
        ],
      ),
    );
    return ok == true;
  }

  Future<PermissionResponse> _onPermission(InAppWebViewController c, PermissionRequest req) async {
    final wantsCam = req.resources.contains(PermissionResourceType.CAMERA);
    final wantsMic = req.resources.contains(PermissionResourceType.MICROPHONE);
    final names = [if (wantsCam) l.t('camera'), if (wantsMic) l.t('microphone')];
    if (names.isEmpty || !await _ask(names.join(' + '))) {
      return PermissionResponse(resources: req.resources, action: PermissionResponseAction.DENY);
    }
    // the Android permission itself (asked once by the system)
    if (wantsCam) await Permission.camera.request();
    if (wantsMic) await Permission.microphone.request();
    return PermissionResponse(resources: req.resources, action: PermissionResponseAction.GRANT);
  }

  Future<void> _onDownload(InAppWebViewController c, DownloadStartRequest req) async {
    final url = req.url.toString();
    if (!mounted) return;
    say(context, '${l.t('downloading')} ${req.suggestedFilename ?? ''}');
    // hand the file to Android's download manager (via the system browser)
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  Future<void> _pip() async {
    final ok = await _window.invokeMethod<bool>('enterPip').catchError((Object _) => false);
    if (ok != true && mounted) say(context, l.t('pip_not_available'));
  }

  @override
  Widget build(BuildContext context) {
    final secure = _uri.scheme == 'https';
    final small = MediaQuery.of(context).size.height < 300; // picture-in-picture
    return PopScope(
      canPop: !_canBack,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop && _canBack) await _web?.goBack();
      },
      child: Scaffold(
        appBar: small
            ? null
            : AppBar(
                titleSpacing: 0,
                title: Row(children: [
                  Icon(secure ? Icons.lock : Icons.lock_open, size: 16, color: secure ? okGreen : sentRed),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(widget.title ?? _uri.host, style: const TextStyle(fontSize: 15), overflow: TextOverflow.ellipsis),
                      Text(_uri.host, style: const TextStyle(fontSize: 11, color: Colors.white60), overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                ]),
                actions: [
                  IconButton(tooltip: l.t('refresh'), icon: const Icon(Icons.refresh), onPressed: () => _web?.reload()),
                  PopupMenuButton<String>(
                    onSelected: (v) async {
                      switch (v) {
                        case 'pip':
                          await _pip();
                        case 'copy':
                          await Clipboard.setData(ClipboardData(text: _uri.toString()));
                          if (context.mounted) say(context, l.t('copied'));
                        case 'out':
                          await launchUrl(_uri, mode: LaunchMode.externalApplication);
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'pip', child: Text(l.t('pip'))),
                      PopupMenuItem(value: 'copy', child: Text(l.t('copy_link'))),
                      PopupMenuItem(value: 'out', child: Text(l.t('open_outside'))),
                    ],
                  ),
                ],
                bottom: _progress < 1
                    ? PreferredSize(preferredSize: const Size.fromHeight(2), child: LinearProgressIndicator(value: _progress, minHeight: 2))
                    : null,
              ),
        body: InAppWebView(
          initialUrlRequest: URLRequest(url: WebUri(widget.url)),
          initialSettings: InAppWebViewSettings(
            javaScriptEnabled: true,
            domStorageEnabled: true,
            databaseEnabled: true,
            mediaPlaybackRequiresUserGesture: false,
            allowsInlineMediaPlayback: true,
            allowFileAccess: false, // pages cannot read the phone's files
            supportMultipleWindows: true,
            javaScriptCanOpenWindowsAutomatically: true,
            useOnDownloadStart: true,
            applicationNameForUserAgent: 'AnkoraWallet/0.8',
            mixedContentMode: MixedContentMode.MIXED_CONTENT_NEVER_ALLOW,
            safeBrowsingEnabled: true,
          ),
          onWebViewCreated: (c) => _web = c,
          onProgressChanged: (c, p) => setState(() => _progress = p / 100),
          onLoadStop: (c, url) async {
            final back = await c.canGoBack();
            if (mounted) {
              setState(() {
                if (url != null) _uri = Uri.parse(url.toString());
                _canBack = back;
              });
            }
          },
          onUpdateVisitedHistory: (c, url, _) async {
            final back = await c.canGoBack();
            if (mounted) {
              setState(() {
                if (url != null) _uri = Uri.parse(url.toString());
                _canBack = back;
              });
            }
          },
          // pop-ups / target=_blank open in this same view (tabs come later)
          onCreateWindow: (c, action) async {
            final u = action.request.url;
            if (u != null) await c.loadUrl(urlRequest: URLRequest(url: u));
            return false;
          },
          shouldOverrideUrlLoading: (c, nav) async {
            final u = nav.request.url;
            if (u == null) return NavigationActionPolicy.ALLOW;
            // phone apps (upi:, tel:, mailto:, intent: …) open outside, like Chrome
            if (!['http', 'https', 'about', 'data', 'blob', 'javascript'].contains(u.scheme)) {
              await launchUrl(Uri.parse(u.toString()), mode: LaunchMode.externalApplication);
              return NavigationActionPolicy.CANCEL;
            }
            return NavigationActionPolicy.ALLOW;
          },
          onPermissionRequest: _onPermission,
          onDownloadStartRequest: _onDownload,
        ),
      ),
    );
  }
}
