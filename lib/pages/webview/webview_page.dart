import 'dart:async';
import 'dart:developer';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:tsukuyomi/constants/constants.dart';
import 'package:tsukuyomi/core/core.dart';
import 'package:tsukuyomi/l10n/l10n.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_all/webview_all.dart';
import 'package:webview_all_windows/webview_all_windows.dart';

/// 内置网页
class WebViewPage extends StatefulWidget {
  const WebViewPage({super.key, required this.url});

  final Uri url;

  static bool _opening = false;

  static Future<void> open(BuildContext context, Uri url) async {
    if (_opening) return;
    try {
      _opening = true;
      final missingRuntime = kIsWindows && await WindowsWebViewController.getWebViewVersion() == null;
      if (!context.mounted || ModalRoute.isCurrentOf(context) != true) return;
      if (missingRuntime) {
        await launchUrl(Uri.parse('https://developer.microsoft.com/microsoft-edge/webview2'), mode: LaunchMode.externalApplication);
        return;
      }
      await Navigator.of(context).push(CupertinoPageRoute<void>(builder: (context) => WebViewPage(url: url)));
    } finally {
      _opening = false;
    }
  }

  @override
  State<WebViewPage> createState() => _WebViewPageState();
}

class _WebViewPageState extends State<WebViewPage> {
  WebViewSession? _session;
  late Uri _url = widget.url;
  String _title = '';
  int _progress = 0;
  bool _canGoBack = false;
  bool _failed = false;

  bool get _isActive => mounted && ModalRoute.isActiveOf(context) == true;

  Future<void> _open() async {
    final session = await _createSession();
    if (!_isActive) {
      await _tryCloseSession(session);
      return;
    }
    setState(() {
      _session = session;
      _failed = session == null;
    });
  }

  void _retry() {
    if (!_failed) return;
    setState(() => _failed = false);
    _open();
  }

  Future<void> _goBackIfPossible(WebViewController controller) async {
    if (await controller.canGoBack() && _isActive) await controller.goBack();
  }

  Future<WebViewSession?> _createSession() async {
    final session = await WebViewSession.create(mode: WebViewSessionMode.shared);
    if (session == null || !_isActive) return session;

    try {
      final controller = session.controller;
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setOnProcessFailed(_onProcessFailed);
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onUrlChange: (change) => _updateHistory(controller, change.url),
          onPageFinished: (_) => _updateHistory(controller),
          onTitleChange: _updateTitle,
          onProgress: _updateProgress,
        ),
      );
      if (_isActive) await controller.loadRequest(widget.url);
      return session;
    } catch (_) {
      await _tryCloseSession(session);
      return null;
    }
  }

  Future<void> _tryCloseSession(WebViewSession? session) async {
    try {
      await session?.close();
    } catch (error, stackTrace) {
      log('Failed to close WebView session', error: error, stackTrace: stackTrace);
    }
  }

  Future<void> _updateHistory(WebViewController controller, [String? url]) async {
    final canGoBack = await controller.canGoBack();
    if (!mounted) return;
    setState(() {
      if (url != null) _url = Uri.parse(url);
      _canGoBack = canGoBack;
    });
  }

  void _updateTitle(String title) {
    if (mounted) setState(() => _title = title.trim());
  }

  void _updateProgress(int progress) {
    if (mounted) setState(() => _progress = progress);
  }

  void _onProcessFailed(WebViewProcessFailure failure) {
    if (failure.recovery != WebViewProcessRecovery.recreate || !mounted || ModalRoute.isCurrentOf(context) != true) return;
    final l10n = TsukuyomiLocalizations.of(context)!;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.loadFailed)));
    Navigator.of(context).pop();
  }

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void dispose() {
    unawaited(_tryCloseSession(_session));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _session?.controller;
    final goBack = controller == null ? null : () => _goBackIfPossible(controller);
    final l10n = TsukuyomiLocalizations.of(context)!;
    final url = _url.toString();
    final isUrl = _title == url || '${_url.scheme}://$_title' == url;
    return PopScope(
      canPop: !_canGoBack,
      onPopInvokedWithResult: (didPop, _) => didPop ? null : goBack?.call(),
      child: TsukuyomiScaffold(
        appBar: TsukuyomiAppBar(
          leading: BackButton(onPressed: () => Navigator.of(context).pop()),
          title: ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(_title.isEmpty || isUrl ? l10n.webView : _title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(_url.host, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          actions: [
            IconButton(onPressed: goBack, tooltip: l10n.goBack, icon: const Icon(Icons.chevron_left)),
            IconButton(onPressed: _failed ? _retry : controller?.reload, tooltip: l10n.refresh, icon: const Icon(Icons.refresh)),
          ],
        ),
        body: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_failed) ...[
                Center(child: Text(l10n.loadFailed)),
              ] else if (controller != null) ...[
                WebViewWidget(controller: controller),
                if (_progress < 100) ...[
                  Align(
                    alignment: Alignment.topCenter,
                    child: LinearProgressIndicator(value: _progress / 100),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
