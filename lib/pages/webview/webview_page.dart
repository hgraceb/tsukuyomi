import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:tsukuyomi/constants/constants.dart';
import 'package:tsukuyomi/core/core.dart';
import 'package:tsukuyomi/l10n/l10n.dart';
import 'package:window_manager/window_manager.dart';

/// 内置网页
class WebViewPage extends StatefulWidget {
  const WebViewPage({super.key, required this.url});

  final Uri url;

  static bool _opening = false;

  static Future<void> open(BuildContext context, Uri url) async {
    if (_opening) return;
    _opening = true;
    try {
      if (kIsWindows && await WebViewEnvironment.getAvailableVersion() == null) {
        final website = WebUri('https://developer.microsoft.com/microsoft-edge/webview2');
        unawaited(InAppBrowser.openWithSystemBrowser(url: website));
        return;
      }
      if (context.mounted) await context.pushNamed(TsukuyomiRouter.webView.name, params: {'url': url.toString()});
    } finally {
      _opening = false;
    }
  }

  @override
  State<WebViewPage> createState() => _WebViewPageState();
}

class _WebViewPageState extends State<WebViewPage> with WindowListener {
  static final _environment = _createEnvironment();

  late final _webView = FutureBuilder(future: _prepareWebView(), builder: _buildWebView);

  final _created = Completer<void>();
  InAppWebViewController? _controller;
  Brightness? _brightness;
  late Uri _url = widget.url;
  String _title = '';
  bool _canGoBack = false;
  bool _closing = false;
  int _progress = 0;

  Future<WebViewEnvironment?> _prepareWebView() async {
    if (!kIsWindows) return null;
    final environment = await _environment;
    await windowManager.ensureInitialized();
    if (!mounted) return null;
    windowManager.addListener(this);
    await windowManager.setPreventClose(true);
    return environment;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = _controller;
    if (kIsWindows && controller != null) unawaited(_updateColorScheme(controller));
  }

  @override
  void dispose() {
    if (kIsWindows) {
      windowManager.removeListener(this);
      unawaited(windowManager.setPreventClose(false));
    }
    super.dispose();
  }

  @override
  Future<void> onWindowClose() async {
    if (_closing) return;
    _closing = true;
    // WebView2 异步创建和释放，先移除网页，收到浏览器退出通知后再关主窗口
    const timeout = Duration(seconds: 3);
    final environment = await _environment;
    final exited = Completer<void>();
    environment.onBrowserProcessExited = (_) => exited.complete();
    await _created.future.timeout(timeout, onTimeout: () {});
    if (mounted) setState(() => _controller = null);
    await exited.future.timeout(timeout, onTimeout: () {});
    environment.onBrowserProcessExited = null;
    await windowManager.setPreventClose(false);
    await windowManager.close();
  }

  /// Windows 的网页数据保存在应用目录，避免写入安装目录
  static Future<WebViewEnvironment> _createEnvironment() async {
    final directory = await getApplicationSupportDirectory();
    return WebViewEnvironment.create(
      settings: WebViewEnvironmentSettings(userDataFolder: path.join(directory.path, 'WebView')),
    );
  }

  Future<void> _updateColorScheme(InAppWebViewController controller) async {
    final brightness = Theme.brightnessOf(context);
    if (_brightness == brightness) return;
    _brightness = brightness;
    try {
      await controller.callDevToolsProtocolMethod(
        methodName: 'Emulation.setEmulatedMedia',
        parameters: {
          'features': [
            {'name': 'prefers-color-scheme', 'value': brightness.name},
          ],
        },
      );
    } on PlatformException {
      // WebView2 不支持时沿用系统配色
    }
  }

  Future<void> _updateHistory(InAppWebViewController controller, WebUri? url, bool? isReload) async {
    final canGoBack = await controller.canGoBack();
    if (!mounted) return;
    setState(() {
      _url = url ?? widget.url;
      _canGoBack = canGoBack;
    });
  }

  Widget _buildWebView(BuildContext context, AsyncSnapshot<WebViewEnvironment?> snapshot) {
    if (snapshot.connectionState != ConnectionState.done) return const SizedBox.shrink();
    if (snapshot.hasError) return Center(child: Text(TsukuyomiLocalizations.of(context)!.loadFailed));
    final request = URLRequest(url: WebUri.uri(widget.url));
    return InAppWebView(
      webViewEnvironment: snapshot.data,
      initialUrlRequest: kIsWindows ? null : request, // Windows 在首次加载网页前设置配色偏好
      onUpdateVisitedHistory: _updateHistory,
      onTitleChanged: (_, title) => setState(() => _title = title?.trim() ?? ''),
      onProgressChanged: (_, progress) => setState(() => _progress = progress),
      onWebViewCreated: (controller) async {
        _created.complete();
        if (!mounted || _closing) return;
        setState(() => _controller = controller);
        if (kIsWindows) {
          await _updateColorScheme(controller);
          if (mounted && !_closing) await controller.loadUrl(urlRequest: request);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_closing) return const SizedBox.shrink();
    final l10n = TsukuyomiLocalizations.of(context)!;
    final url = _url.toString();
    final isUrl = _title == url || '${_url.scheme}://$_title' == url;
    return PopScope(
      canPop: !_canGoBack,
      onPopInvokedWithResult: (didPop, _) => didPop ? null : _controller?.goBack(),
      child: TsukuyomiScaffold(
        appBar: TsukuyomiAppBar(
          leading: BackButton(onPressed: () => context.pop()),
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
              onPressed: _controller?.reload,
              tooltip: l10n.refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _webView,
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
  }
}
