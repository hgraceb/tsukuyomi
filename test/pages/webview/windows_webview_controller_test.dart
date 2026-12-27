import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsukuyomi/pages/webview/windows_webview_controller.dart';

void main() {
  testWidgets('Windows retries a failed environment and reuses the successful one', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => 'support');
    messenger.setMockMethodCallHandler(const MethodChannel('window_manager'), (_) async => null);
    final platform = _WebPlatform();
    InAppWebViewPlatform.instance = platform;

    final first = WindowsWebViewController(onClose: () {});
    await expectLater(first.initialize(), throwsA(isA<PlatformException>()));
    expect(first.isCreating, isFalse);
    first.dispose();

    final second = WindowsWebViewController(onClose: () {});
    final environment = await second.initialize();
    second.dispose();

    final third = WindowsWebViewController(onClose: () {});
    expect(await third.initialize(), same(environment));
    expect(platform.environment.attempts, 2);
    third.dispose();
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}

class _WebPlatform extends InAppWebViewPlatform {
  final environment = _Environment();

  @override
  PlatformWebViewEnvironment createPlatformWebViewEnvironmentStatic() => environment;
}

class _Environment extends PlatformWebViewEnvironment {
  _Environment() : super.implementation(const PlatformWebViewEnvironmentCreationParams());

  int attempts = 0;

  @override
  Future<PlatformWebViewEnvironment> create({WebViewEnvironmentSettings? settings}) async {
    if (++attempts == 1) throw PlatformException(code: 'environment');
    return this;
  }
}
