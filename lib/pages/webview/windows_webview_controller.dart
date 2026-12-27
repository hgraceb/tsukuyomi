import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:window_manager/window_manager.dart';

/// Windows 内置网页的创建、配色和窗口关闭
class WindowsWebViewController with WindowListener {
  WindowsWebViewController({required this.onClose});

  static const _timeout = Duration(seconds: 3);
  static WebViewEnvironment? _environment;

  final VoidCallback onClose;
  late Completer<void> _created;
  Brightness? _brightness;
  bool _disposed = false;
  bool _leaving = false;

  bool get isCreating => !_created.isCompleted;

  /// 缺少 WebView2 时打开运行时说明页
  static Future<bool> checkRuntime() async {
    if (await WebViewEnvironment.getAvailableVersion() != null) return true;
    final website = WebUri('https://developer.microsoft.com/microsoft-edge/webview2');
    unawaited(InAppBrowser.openWithSystemBrowser(url: website));
    return false;
  }

  Future<WebViewEnvironment> initialize() async {
    _created = Completer<void>();
    try {
      final environment = _environment ??= await _createEnvironment();
      await windowManager.ensureInitialized();
      if (_disposed) return environment;
      windowManager.addListener(this);
      await windowManager.setPreventClose(true);
      return environment;
    } catch (_) {
      windowManager.removeListener(this);
      _created.complete();
      rethrow;
    }
  }

  Future<void> onCreated(InAppWebViewController controller, Brightness brightness, URLRequest request) async {
    _created.complete();
    // 首次加载网页前设置配色偏好
    await updateColorScheme(controller, brightness);
    if (!_leaving && !_disposed) await controller.loadUrl(urlRequest: request);
  }

  Future<void> updateColorScheme(InAppWebViewController controller, Brightness brightness) async {
    if (_leaving || _brightness == brightness) return;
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

  /// 返回或关窗时等平台视图创建完成，跳过首次网页加载
  Future<void> prepareToLeave() {
    _leaving = true;
    return _created.future.timeout(_timeout, onTimeout: () {});
  }

  @override
  Future<void> onWindowClose() async {
    windowManager.removeListener(this);
    // WebView2 异步创建和释放，先移除网页，收到浏览器退出通知后再关主窗口
    final environment = _environment!;
    final exited = Completer<void>();
    environment.onBrowserProcessExited = (_) => exited.complete();
    await prepareToLeave();
    if (!_disposed) onClose();
    await exited.future.timeout(_timeout, onTimeout: () {});
    environment.onBrowserProcessExited = null;
    await windowManager.setPreventClose(false);
    await windowManager.close();
  }

  void dispose() {
    _disposed = true;
    // 原生窗口解除关窗拦截前，仍需接收关闭事件
    unawaited(windowManager.setPreventClose(false).whenComplete(() => windowManager.removeListener(this)));
  }

  /// 网页数据保存在应用目录，避免写入安装目录
  static Future<WebViewEnvironment> _createEnvironment() async {
    final directory = await getApplicationSupportDirectory();
    return WebViewEnvironment.create(
      settings: WebViewEnvironmentSettings(userDataFolder: path.join(directory.path, 'WebView')),
    );
  }
}
