import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:tsukuyomi/constants/constants.dart';
import 'package:tsukuyomi/core/core.dart';
import 'package:tsukuyomi/l10n/l10n.dart';
import 'package:tsukuyomi/pages/webview/windows_webview_controller.dart';

/// 内置网页
class WebViewPage extends StatefulWidget {
  const WebViewPage({super.key, required this.url});

  final Uri url;

  static bool _opening = false;

  static Future<void> open(BuildContext context, Uri url) async {
    if (_opening) return;
    try {
      _opening = true;
      if (kIsWindows && !await WindowsWebViewController.checkRuntime()) return;
      if (context.mounted) await context.pushNamed(TsukuyomiRouter.webView.name, params: {'url': url.toString()});
    } finally {
      _opening = false;
    }
  }

  @override
  State<WebViewPage> createState() => _WebViewPageState();
}

class _WebViewPageState extends State<WebViewPage> {
  late final _windows = kIsWindows ? WindowsWebViewController(onClose: _removeWebView) : null;
  late Future<InAppWebView> _webView = _createWebView();

  InAppWebViewController? _controller;
  late Uri _url = widget.url;
  String _title = '';
  bool _canGoBack = false;
  bool _closed = false;
  int _progress = 0;

  void _removeWebView() => setState(() => _closed = true);

  void _retry() {
    setState(() {
      _webView = _createWebView();
    });
  }

  void _onRenderProcessGone() {
    if (!mounted || _closed || ModalRoute.isCurrentOf(context) != true) return;
    _removeWebView();
    final l10n = TsukuyomiLocalizations.of(context)!;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.loadFailed)));
    context.pop();
  }

  Future<InAppWebView> _createWebView() async {
    final environment = await _windows?.initialize();
    final request = URLRequest(url: WebUri.uri(widget.url));
    return InAppWebView(
      webViewEnvironment: environment,
      initialUrlRequest: kIsWindows ? null : request,
      onUpdateVisitedHistory: _updateHistory,
      onTitleChanged: (_, title) => setState(() => _title = title?.trim() ?? ''),
      onProgressChanged: (_, progress) => setState(() => _progress = progress),
      onRenderProcessGone: (_, _) => _onRenderProcessGone(),
      onWebViewCreated: (controller) async {
        if (!mounted) return;
        setState(() => _controller = controller);
        await _windows?.onCreated(controller, Theme.brightnessOf(context), request);
      },
    );
  }

  Future<void> _leave() async {
    final windows = _windows;
    if (windows != null && windows.isCreating) await windows.prepareToLeave();
    if (mounted && !_closed && ModalRoute.isCurrentOf(context) == true) context.pop();
  }

  Future<void> _updateHistory(InAppWebViewController controller, WebUri? url, bool? isReload) async {
    final canGoBack = await controller.canGoBack();
    if (!mounted) return;
    setState(() {
      _url = url ?? widget.url;
      _canGoBack = canGoBack;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = _controller;
    if (controller != null) unawaited(_windows?.updateColorScheme(controller, Theme.brightnessOf(context)));
  }

  @override
  void dispose() {
    _windows?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_closed) return const SizedBox.shrink();
    final l10n = TsukuyomiLocalizations.of(context)!;
    final onBack = _canGoBack ? _controller?.goBack : _leave;
    final url = _url.toString();
    final isUrl = _title == url || '${_url.scheme}://$_title' == url;
    return FutureBuilder(
      future: _webView,
      builder: (_, snapshot) {
        final failed = snapshot.connectionState == ConnectionState.done && snapshot.hasError;
        return PopScope(
          canPop: !_canGoBack && _windows?.isCreating != true,
          onPopInvokedWithResult: (didPop, _) => didPop ? null : onBack?.call(),
          child: TsukuyomiScaffold(
            appBar: TsukuyomiAppBar(
              leading: BackButton(onPressed: _leave),
              title: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(_title.isEmpty || isUrl ? l10n.webView : _title, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(_url.host, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              actions: [
                if (_canGoBack) ...[
                  IconButton(
                    onPressed: _controller?.goBack,
                    tooltip: l10n.goBack,
                    icon: const Icon(Icons.chevron_left),
                  ),
                ],
                IconButton(
                  onPressed: failed ? _retry : _controller?.reload,
                  tooltip: l10n.refresh,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            body: SafeArea(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (failed) ...[
                    Center(child: Text(l10n.loadFailed)),
                  ] else if (snapshot.data case final webView?) ...[
                    webView,
                  ],
                  if (_controller != null && _progress < 100) ...[
                    Align(
                      alignment: Alignment.topCenter,
                      child: LinearProgressIndicator(value: _progress / 100),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
