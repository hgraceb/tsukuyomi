import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsukuyomi/core/core.dart';
import 'package:tsukuyomi/l10n/l10n.dart';
import 'package:tsukuyomi/pages/library/library_service.dart';
import 'package:tsukuyomi/pages/manga/manga_controller.dart';

import '../../fixtures/update_fixtures.dart';

const _windowChannel = MethodChannel('window_manager');

void main() {
  testWidgets('A manga without a web URL has no website action', (tester) async {
    await _pumpManga(tester, '123,456');
    expect(find.text('manga-title-1'), findsOneWidget);
    expect(find.byIcon(Icons.open_in_new), findsNothing);
  });

  testWidgets('Missing WebView2 opens the runtime website without leaving the manga', (tester) async {
    final platform = _WebPlatform();
    platform.environment.version.complete(null);
    InAppWebViewPlatform.instance = platform;
    await _pumpManga(tester, 'https://books.example/series/1');
    await tester.tap(find.byTooltip('WebView'));
    await _pumpTransition(tester);

    expect(platform.browser.url, 'https://developer.microsoft.com/microsoft-edge/webview2');
    expect(find.text('manga-title-1'), findsOneWidget);
    expect(find.byType(InAppWebView), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Windows WebView opens once, follows the theme and exits first', (tester) async {
    const url = 'https://books.example/series/1';
    final events = _mockWindow(tester);
    final platform = _WebPlatform();
    InAppWebViewPlatform.instance = platform;
    final theme = ValueNotifier(ThemeData.dark());
    addTearDown(theme.dispose);
    await _pumpManga(
      tester,
      url,
      builder: (context, child) => ValueListenableBuilder(
        valueListenable: theme,
        builder: (_, data, child) => Theme(data: data, child: child!),
        child: child,
      ),
    );

    // 检查 WebView2 期间连续点击，只打开一个网页
    final button = find.byTooltip('WebView');
    await tester.tap(button);
    await tester.tap(button);
    platform.environment.version.complete('1.0');
    await _pumpTransition(tester);

    final webView = find.byType(InAppWebView, skipOffstage: false);
    expect(webView, findsOneWidget);
    expect(events, ['preventClose=true']);
    final params = tester.widget<InAppWebView>(webView).platform.params;
    expect(params.initialUrlRequest, isNull);
    final controller = _Controller();
    params.onWebViewCreated!(controller);
    await tester.pump();
    expect(controller.events, ['dark', url]);

    // 切换主题只更新网页配色
    theme.value = ThemeData.light();
    await tester.pump();
    expect(controller.events, ['dark', url, 'light']);

    // 关闭网页后可以再次打开
    await tester.tap(find.byType(BackButton));
    await _pumpTransition(tester);
    expect(webView, findsNothing);
    expect(find.text('manga-title-1'), findsOneWidget);
    expect(events, ['preventClose=true', 'preventClose=false']);
    events.clear();

    await tester.tap(button);
    await _pumpTransition(tester);
    final reopened = tester.widget<InAppWebView>(webView).platform.params;
    expect(events, ['preventClose=true']);

    // 创建网页时关闭主窗口，等创建完成才能移除网页
    await _closeWindow(tester);
    expect(webView, findsOneWidget);
    reopened.onWebViewCreated!(_Controller());
    await tester.pump();
    await tester.pump();
    expect(webView, findsNothing);
    expect(events, ['preventClose=true']);

    // 浏览器退出后才解除保护并关闭主窗口
    reopened.webViewEnvironment!.onBrowserProcessExited!(BrowserProcessExitedDetail(kind: BrowserProcessExitKind.NORMAL));
    await tester.pump();
    expect(events, ['preventClose=true', 'preventClose=false', 'close']);
    await tester.binding.handlePopRoute();
    await _pumpTransition(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Windows still handles close while releasing the window on back', (tester) async {
    final released = Completer<void>();
    final events = _mockWindow(tester, release: released.future);
    await _pumpWindowsManga(tester);
    await tester.tap(find.byTooltip('WebView'));
    await _pumpTransition(tester);
    final params = tester.widget<InAppWebView>(find.byType(InAppWebView)).platform.params;
    params.onWebViewCreated!(_Controller());
    await tester.pump();
    await tester.tap(find.byType(BackButton));
    await _pumpTransition(tester);
    expect(events, ['preventClose=true', 'preventClose=false']);

    await _closeWindow(tester);
    released.complete();
    params.webViewEnvironment!.onBrowserProcessExited!(BrowserProcessExitedDetail(kind: BrowserProcessExitKind.NORMAL));
    await tester.pump();
    expect(events.last, 'close');
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Refresh retries Windows initialization before reloading the website', (tester) async {
    final events = _mockWindow(tester, failOnce: true);
    await _pumpWindowsManga(tester);
    await tester.tap(find.byTooltip('WebView'));
    await _pumpTransition(tester);

    expect(find.text('Load failed'), findsOneWidget);
    expect(find.byType(InAppWebView), findsNothing);
    expect(events, isEmpty);
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pump();
    expect(find.text('Load failed'), findsNothing);
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.refresh)).onPressed, isNull);
    await _pumpTransition(tester);
    expect(events, ['preventClose=true']);

    final controller = _Controller();
    tester.widget<InAppWebView>(find.byType(InAppWebView)).platform.params.onWebViewCreated!(controller);
    await tester.pump();
    await tester.tap(find.byTooltip('Refresh'));
    expect(controller.reloads, 1);
    await tester.tap(find.byType(BackButton));
    await _pumpTransition(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Both back actions wait for Windows to finish creating the view', (tester) async {
    final events = _mockWindow(tester);
    await _pumpWindowsManga(tester);
    for (final systemBack in [false, true]) {
      events.clear();
      await tester.tap(find.byTooltip('WebView'));
      await _pumpTransition(tester);
      final view = find.byType(InAppWebView);
      final params = tester.widget<InAppWebView>(view).platform.params;
      if (systemBack) {
        await tester.binding.handlePopRoute();
      } else {
        await tester.tap(find.byType(BackButton));
      }
      await _pumpTransition(tester);
      expect(view, findsOneWidget);
      expect(events, ['preventClose=true']);
      final controller = _Controller();
      params.onWebViewCreated!(controller);
      await _pumpTransition(tester);
      expect(controller.events, isEmpty);
      expect(view, findsNothing);
      expect(find.text('manga-title-1'), findsOneWidget);
      expect(events, ['preventClose=true', 'preventClose=false']);
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Android removes the lost renderer and returns to the manga', (tester) async {
    InAppWebViewPlatform.instance = _WebPlatform();
    const url = 'http://books.example/series/1';
    await _pumpManga(tester, url);
    await tester.tap(find.byTooltip('WebView'));
    await _pumpTransition(tester);

    final view = find.byType(InAppWebView);
    final params = tester.widget<InAppWebView>(view).platform.params;
    expect(params.initialUrlRequest?.url.toString(), url);
    final controller = _Controller();
    params.onWebViewCreated!(controller);
    params.onUpdateVisitedHistory!(controller, WebUri('$url/next'), false);
    await tester.pump();
    await tester.pump();
    params.onRenderProcessGone!(controller, RenderProcessGoneDetail(didCrash: false));
    await _pumpTransition(tester);
    expect(view, findsNothing);
    expect(controller.backs, 0);
    expect(find.text('manga-title-1'), findsOneWidget);
    expect(find.text('Load failed'), findsOneWidget);

    await tester.tap(find.byTooltip('WebView'));
    await _pumpTransition(tester);
    expect(view, findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await _pumpTransition(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('The website keeps its URL and history without refreshing the manga', (tester) async {
    const url = 'https://books.example/series/1?lang=en&next=%2Fread%3Fp%3D2#read';
    final platform = _WebPlatform();
    InAppWebViewPlatform.instance = platform;
    await _pumpManga(tester, url);
    await tester.tap(find.byIcon(Icons.open_in_new));
    await _pumpTransition(tester);

    final webView = find.byType(InAppWebView);
    final route = ModalRoute.of(tester.element(webView)) as PageRoute<dynamic>;
    expect(route.settings.name, TsukuyomiRouter.webView.name);
    expect(route.fullscreenDialog, isFalse);
    final params = tester.widget<InAppWebView>(webView).platform.params;
    expect(params.initialUrlRequest?.url.toString(), url);
    final titlePosition = tester.getTopLeft(find.text('WebView'));
    final hostPosition = tester.getTopLeft(find.text('books.example'));
    expect(hostPosition.dy, greaterThan(titlePosition.dy));
    expect(find.byIcon(Icons.chevron_left), findsNothing);

    final controller = _Controller();
    params.onWebViewCreated!(controller);
    params.onTitleChanged!(controller, 'Book');
    params.onUpdateVisitedHistory!(controller, WebUri('https://reader.example/1'), false);
    await tester.pump();
    await tester.pump();
    expect(tester.getTopLeft(find.text('Book')), titlePosition);
    expect(tester.getTopLeft(find.text('reader.example')), hostPosition);
    for (final title in ['  ', 'reader.example/1', 'https://reader.example/1']) {
      params.onTitleChanged!(controller, title);
      await tester.pump();
      expect(tester.getTopLeft(find.text('WebView')), titlePosition);
      expect(tester.getTopLeft(find.text('reader.example')), hostPosition);
    }

    expect(find.byTooltip('Go back'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.chevron_left));
    expect(controller.backs, 1);
    expect(webView, findsOneWidget);
    await tester.tap(find.byTooltip('Refresh'));
    expect(controller.reloads, 1);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(controller.backs, 2);
    expect(webView, findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await _pumpTransition(tester);
    expect(controller.backs, 2);
    expect(find.text('manga-title-1'), findsOneWidget);
    expect(webView, findsNothing);
  });
}

Future<void> _pumpWindowsManga(WidgetTester tester) async {
  final platform = _WebPlatform();
  platform.environment.version.complete('1.0');
  InAppWebViewPlatform.instance = platform;
  await _pumpManga(tester, 'https://books.example/series/1');
}

Future<void> _closeWindow(WidgetTester tester) async {
  final close = _windowChannel.codec.encodeMethodCall(const MethodCall('onEvent', {'eventName': 'close'}));
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(_windowChannel.name, close, (_) {});
  await tester.pump();
}

List<String> _mockWindow(WidgetTester tester, {bool failOnce = false, Future<void>? release}) {
  final events = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => 'support');
  messenger.setMockMethodCallHandler(_windowChannel, (call) async {
    if (call.method == 'ensureInitialized' && failOnce) {
      failOnce = false;
      throw PlatformException(code: 'initialization');
    }
    if (call.method == 'setPreventClose') {
      final prevent = call.arguments['isPreventClose'] as bool;
      events.add('preventClose=$prevent');
      if (!prevent) await release;
    }
    if (call.method == 'close') events.add('close');
    return null;
  });
  return events;
}

Future<void> _pumpManga(WidgetTester tester, String url, {TransitionBuilder? builder}) async {
  final router = TsukuyomiRouterConfig(initialLocation: '/manga/1');
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        favoriteMangasGroupBySourceProvider.overrideWith((ref) async => {}),
        mangaControllerProvider('1').overrideWith(() => _Manga(url)),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        builder: builder,
        localizationsDelegates: TsukuyomiLocalizations.localizationsDelegates,
        supportedLocales: TsukuyomiLocalizations.supportedLocales,
      ),
    ),
  );
  await _pumpTransition(tester);
}

Future<void> _pumpTransition(WidgetTester tester) async {
  // 详情页有持续动画，只等待页面切换完成
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _Manga extends MangaController {
  _Manga(this.url);

  final String url;

  @override
  Future<MangaState> build(String mangaId) async => MangaState(
    source: UpdateSourceFixture(),
    manga: mangaFixture(1).copyWith(url: url, cover: ''),
    chapters: [
      MangaChapter(chapter: chaptersFixture(1).first, download: null, downloaded: false, enabled: true, downloadPercent: null),
    ],
  );

  @override
  Future<void> refreshChapters() async => fail('Web navigation should not refresh chapters');
}

class _WebPlatform extends InAppWebViewPlatform {
  final browser = _Browser();
  final environment = _Environment();

  @override
  PlatformWebViewEnvironment createPlatformWebViewEnvironmentStatic() => environment;

  @override
  PlatformInAppBrowser createPlatformInAppBrowserStatic() => browser;

  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(PlatformInAppWebViewWidgetCreationParams params) => _WebView(params);
}

class _Environment extends PlatformWebViewEnvironment {
  _Environment() : super.implementation(const PlatformWebViewEnvironmentCreationParams());

  final version = Completer<String?>();

  @override
  Future<PlatformWebViewEnvironment> create({WebViewEnvironmentSettings? settings}) async => this;

  @override
  Future<String?> getAvailableVersion({String? browserExecutableFolder}) => version.future;
}

class _Browser extends PlatformInAppBrowser {
  _Browser() : super.implementation(const PlatformInAppBrowserCreationParams());

  String? url;

  @override
  Future<void> openWithSystemBrowser({required WebUri url}) async => this.url = url.toString();
}

class _WebView extends PlatformInAppWebViewWidget {
  _WebView(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();

  @override
  T controllerFromPlatform<T>(PlatformInAppWebViewController controller) => throw UnimplementedError();

  @override
  void dispose() {}
}

class _Controller extends Fake implements InAppWebViewController {
  final events = <String>[];
  int reloads = 0;
  int backs = 0;

  @override
  Future<void> callDevToolsProtocolMethod({required String methodName, Map<String, dynamic>? parameters}) async {
    expect(methodName, 'Emulation.setEmulatedMedia');
    final feature = parameters!['features'].single;
    expect(feature['name'], 'prefers-color-scheme');
    events.add(feature['value']);
  }

  @override
  Future<void> loadUrl({required URLRequest urlRequest, Uri? iosAllowingReadAccessTo, WebUri? allowingReadAccessTo}) async {
    events.add(urlRequest.url.toString());
  }

  @override
  Future<bool> canGoBack() async => true;

  @override
  Future<void> goBack() async => backs++;

  @override
  Future<void> reload() async => reloads++;
}
