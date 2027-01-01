import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsukuyomi/core/core.dart';
import 'package:tsukuyomi/l10n/l10n.dart';
import 'package:tsukuyomi/pages/library/library_service.dart';
import 'package:tsukuyomi/pages/manga/manga_controller.dart';
import 'package:webview_all/webview_all.dart';
import 'package:webview_platform_interface/webview_platform_interface.dart';

import '../../fixtures/update_fixtures.dart';

void main() {
  late _WebPlatform platform;

  setUp(() {
    platform = _WebPlatform();
    WebViewPlatform.instance = platform;
  });

  testWidgets('A manga without a web URL has no website action', (tester) async {
    await _pumpManga(tester, '123,456');
    expect(find.text('manga-title-1'), findsOneWidget);
    expect(find.byIcon(Icons.open_in_new), findsNothing);
  });

  testWidgets('Platform routes cannot supply the website URL', (tester) async {
    const url = 'https://books.example/series/1';
    tester.platformDispatcher.defaultRouteNameTestValue = '/webview?url=${Uri.encodeQueryComponent(url)}';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    await _pumpManga(tester, url);
    expect(platform.controllers, isEmpty);

    for (final path in ['/webview/about:blank', '/webview/${Uri.encodeComponent(url)}']) {
      await tester.binding.handlePushRoute(path);
      await _pumpTransition(tester);
      expect(platform.controllers, isEmpty, reason: path);
    }
  });

  testWidgets('Removing the manga closes its website and allows reopening it', (tester) async {
    await _pumpManga(tester, 'https://books.example/series/1');
    await tester.tap(find.byTooltip('WebView'));
    await _pumpTransition(tester);
    await tester.binding.handlePushRoute('/');
    await _pumpTransition(tester);
    expect(platform.controllers.single.closes, 1);

    await tester.binding.handlePushRoute('/manga/1');
    await _pumpTransition(tester);
    await tester.tap(find.byTooltip('WebView'));
    await _pumpTransition(tester);
    expect(platform.controllers, hasLength(2));
    expect(find.byType(WebViewWidget), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await _pumpTransition(tester);
  });

  testWidgets('Missing WebView2 opens the runtime website without leaving the manga', (tester) async {
    _mockRuntime(tester, Future.value(null));
    final websites = _mockLauncher(tester);
    await _pumpManga(tester, 'https://books.example/series/1');
    await tester.tap(find.byTooltip('WebView'));
    await _pumpTransition(tester);

    expect(websites, ['https://developer.microsoft.com/microsoft-edge/webview2']);
    expect(find.text('manga-title-1'), findsOneWidget);
    expect(platform.controllers, isEmpty);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Leaving the manga during the runtime check cancels both website actions', (tester) async {
    final websites = _mockLauncher(tester);
    for (final result in ['1.0', null]) {
      final version = Completer<String?>();
      _mockRuntime(tester, version.future);
      await _pumpManga(tester, 'https://books.example/series/1');
      await tester.tap(find.byTooltip('WebView'));
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      version.complete(result);
      await _pumpTransition(tester);
      expect(platform.controllers, isEmpty);
      expect(websites, isEmpty);
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Repeated taps during the runtime check open one website', (tester) async {
    final version = Completer<String?>();
    _mockRuntime(tester, version.future);
    await _pumpManga(tester, 'https://books.example/series/1');
    final button = find.byTooltip('WebView');
    await tester.tap(button);
    await tester.tap(button);
    version.complete('1.0');
    await _pumpTransition(tester);
    expect(find.byType(WebViewWidget, skipOffstage: false), findsOneWidget);
    expect(platform.controllers.single.params.sessionMode, WebViewSessionMode.shared);

    await tester.tap(find.byType(BackButton));
    await _pumpTransition(tester);
    expect(platform.controllers.single.closes, 1);
    expect(find.text('manga-title-1'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('The website keeps the back button visible and checks history on each tap', (tester) async {
    _mockRuntime(tester, Future.value('1.0'));
    final ready = Completer<void>();
    platform.ready = ready.future;
    await _pumpManga(tester, 'https://books.example/series/1');
    await tester.tap(find.byTooltip('WebView'));
    await _pumpTransition(tester);
    final back = find.widgetWithIcon(IconButton, Icons.chevron_left);
    expect(tester.widget<IconButton>(back).onPressed, isNull);

    ready.complete();
    await _pumpTransition(tester);
    final controller = platform.controllers.single;
    await tester.tap(back);
    await tester.pump();
    expect(controller.backs, 0);

    // 同一网址也能新增历史，页面没有收到网址或加载状态变化通知
    controller.hasHistory = true;
    await tester.tap(back);
    await tester.pump();
    expect(controller.backs, 1);

    controller.hasHistory = false;
    await tester.tap(back);
    await tester.pump();
    expect(controller.backs, 1);
    expect(find.byType(WebViewWidget), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await _pumpTransition(tester);
    expect(controller.closes, 1);
  }, variant: TargetPlatformVariant.all());

  testWidgets(
    'Back during creation leaves immediately and releases the late session without loading',
    (tester) async {
      _mockRuntime(tester, Future.value('1.0'));
      await _pumpManga(tester, 'https://books.example/series/1');
      for (final systemBack in [false, true]) {
        final ready = Completer<void>();
        platform.ready = ready.future;
        await tester.tap(find.byTooltip('WebView'));
        await _pumpTransition(tester);
        final controller = platform.controllers.last;
        if (systemBack) {
          await tester.binding.handlePopRoute();
          await _pumpTransition(tester);
        } else {
          await tester.tap(find.byType(BackButton));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
        }
        ready.complete();
        await tester.pump();
        expect(controller.closes, 1);
        expect(controller.url, isNull);
        await _pumpTransition(tester);
        expect(find.text('manga-title-1'), findsOneWidget);
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('Repeated refresh taps retry a failed session once and then reload the website', (tester) async {
    final first = Completer<void>();
    platform.ready = first.future;
    await _pumpManga(tester, 'https://books.example/series/1');
    await tester.tap(find.byTooltip('WebView'));
    await _pumpTransition(tester);
    first.completeError(PlatformException(code: 'creation'));
    await _pumpTransition(tester);
    expect(find.text('Load failed'), findsOneWidget);
    expect(platform.controllers.single.closes, 1);

    final second = Completer<void>();
    platform.ready = second.future;
    await tester.tap(find.byTooltip('Refresh'));
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pump();
    expect(platform.controllers, hasLength(2));
    expect(find.text('Load failed'), findsNothing);
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.refresh)).onPressed, isNull);
    second.complete();
    await _pumpTransition(tester);
    expect(find.byType(WebViewWidget), findsOneWidget);
    await tester.tap(find.byTooltip('Refresh'));
    expect(platform.controllers.last.reloads, 1);
    await tester.binding.handlePopRoute();
    await _pumpTransition(tester);
    expect(platform.controllers.last.closes, 1);
  });

  for (final failClose in [false, true]) {
    testWidgets('A failed initial request allows a retry when session cleanup ${failClose ? 'fails' : 'succeeds'}', (tester) async {
      final ready = Completer<void>();
      platform.ready = ready.future;
      await _pumpManga(tester, 'https://books.example/series/1');
      await tester.tap(find.byTooltip('WebView'));
      await _pumpTransition(tester);
      final first = platform.controllers.single;
      first.failLoad = true;
      first.failClose = failClose;
      ready.complete();
      await _pumpTransition(tester);
      expect(first.closes, 1);
      expect(find.text('Load failed'), findsOneWidget);

      await tester.tap(find.byTooltip('Refresh'));
      await _pumpTransition(tester);
      expect(find.byType(WebViewWidget), findsOneWidget);
      platform.controllers.last.failClose = failClose;
      await tester.tap(find.byType(BackButton));
      await _pumpTransition(tester);
      expect(find.text('manga-title-1'), findsOneWidget);
      expect(first.closes, 1);
      expect(platform.controllers.last.closes, 1);
    });
  }

  testWidgets(
    'Android returns to the manga after losing the renderer and can reopen the website',
    (tester) async {
      const url = 'http://books.example/series/1';
      await _pumpManga(tester, url);
      await tester.tap(find.byTooltip('WebView'));
      await _pumpTransition(tester);
      final controller = platform.controllers.single;
      expect(controller.url.toString(), url);
      controller.hasHistory = true;
      controller.navigation.finished('$url/next');
      await tester.pump();
      controller.onFailure(
        const WebViewProcessFailure(kind: WebViewProcessFailureKind.rendererExited, recovery: WebViewProcessRecovery.recreate),
      );
      await _pumpTransition(tester);
      expect(find.byType(WebViewWidget), findsNothing);
      expect(controller.backs, 0);
      expect(controller.closes, 1);
      expect(find.text('manga-title-1'), findsOneWidget);
      expect(find.text('Load failed'), findsOneWidget);

      await tester.tap(find.byTooltip('WebView'));
      await _pumpTransition(tester);
      expect(find.byType(WebViewWidget), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await _pumpTransition(tester);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('The website keeps its URL and history without refreshing the manga', (tester) async {
    const url = 'https://books.example/series/1?lang=en&next=%2Fread%3Fp%3D2#read';
    await _pumpManga(tester, url);
    await tester.tap(find.byIcon(Icons.open_in_new));
    await _pumpTransition(tester);

    final webView = find.byType(WebViewWidget);
    final route = ModalRoute.of(tester.element(webView)) as PageRoute<dynamic>;
    expect(route, isA<CupertinoPageRoute<void>>());
    expect(GoRouter.of(tester.element(webView)).location, '/manga/1');
    expect(route.fullscreenDialog, isFalse);
    final controller = platform.controllers.single;
    expect(controller.url.toString(), url);
    final titlePosition = tester.getTopLeft(find.text('WebView'));
    final hostPosition = tester.getTopLeft(find.text('books.example'));
    expect(hostPosition.dy, greaterThan(titlePosition.dy));
    expect(find.byIcon(Icons.chevron_left), findsOneWidget);

    final navigation = controller.navigation;
    navigation.progress(50);
    navigation.title('Book');
    controller.hasHistory = true;
    navigation.change(const UrlChange(url: 'https://reader.example/1'));
    await tester.pump();
    await tester.pump();
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 0.5);
    expect(tester.getTopLeft(find.text('Book')), titlePosition);
    expect(tester.getTopLeft(find.text('reader.example')), hostPosition);
    navigation.progress(100);
    for (final title in ['  ', 'reader.example/1', 'https://reader.example/1']) {
      navigation.title(title);
      await tester.pump();
      expect(tester.getTopLeft(find.text('WebView')), titlePosition);
      expect(tester.getTopLeft(find.text('reader.example')), hostPosition);
    }
    expect(find.byType(LinearProgressIndicator), findsNothing);

    // Android 跨域跳转收到 HTTP 204 时仍会通知加载完成，当前网页没有切换
    navigation.finished('https://cancelled.example/');
    await tester.pump();
    await tester.pump();
    expect(find.text('reader.example'), findsOneWidget);
    expect(find.text('cancelled.example'), findsNothing);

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
    expect(controller.closes, 1);
    expect(find.text('manga-title-1'), findsOneWidget);
    expect(webView, findsNothing);
  });
}

void _mockRuntime(WidgetTester tester, Future<String?> version) {
  const name = 'com.abandoft.pigeon.webview_all_windows.WindowsWebViewHostApi.getWebViewVersion';
  const channel = BasicMessageChannel<Object?>(name, StandardMessageCodec());
  tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler(channel, (_) async => [await version]);
}

List<String> _mockLauncher(WidgetTester tester) {
  const launcher = MethodChannel('plugins.flutter.io/url_launcher');
  final websites = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(launcher, (call) async {
    websites.add(call.arguments['url']);
    return true;
  });
  return websites;
}

Future<void> _pumpManga(WidgetTester tester, String url) async {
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

class _WebPlatform extends WebViewPlatform {
  final controllers = <_Controller>[];
  Future<void>? ready;

  @override
  Future<WebViewSessionCapabilities> getSessionCapabilities() async => WebViewSessionCapabilities(canClose: true);

  @override
  PlatformWebViewController createPlatformWebViewController(PlatformWebViewControllerCreationParams params) {
    final controller = _Controller(params, ready);
    controllers.add(controller);
    return controller;
  }

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(PlatformNavigationDelegateCreationParams params) => _Navigation(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(PlatformWebViewWidgetCreationParams params) => _WebView(params);
}

class _WebView extends PlatformWebViewWidget {
  _WebView(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _Navigation extends PlatformNavigationDelegate {
  _Navigation(super.params) : super.implementation();

  late TitleChangeCallback title;
  late ProgressCallback progress;
  late PageEventCallback finished;
  late UrlChangeCallback change;

  @override
  Future<void> setOnTitleChange(TitleChangeCallback callback) async => title = callback;

  @override
  Future<void> setOnProgress(ProgressCallback callback) async => progress = callback;

  @override
  Future<void> setOnPageFinished(PageEventCallback callback) async => finished = callback;

  @override
  Future<void> setOnUrlChange(UrlChangeCallback callback) async => change = callback;
}

class _Controller extends PlatformWebViewController {
  _Controller(super.params, this.ready) : super.implementation();

  final Future<void>? ready;
  late _Navigation navigation;
  late FutureOr<void> Function(WebViewProcessFailure) onFailure;
  Uri? url;
  bool failLoad = false;
  bool failClose = false;
  bool hasHistory = false;
  int closes = 0;
  int reloads = 0;
  int backs = 0;

  @override
  Future<void> prepareSession() async => ready;

  @override
  Future<void> closeWebViewSession() async {
    closes++;
    if (failClose) throw PlatformException(code: 'close');
  }

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async => expect(javaScriptMode, JavaScriptMode.unrestricted);

  @override
  Future<void> setOnProcessFailed(FutureOr<void> Function(WebViewProcessFailure)? callback) async => onFailure = callback!;

  @override
  Future<void> setPlatformNavigationDelegate(PlatformNavigationDelegate handler) async => navigation = handler as _Navigation;

  @override
  Future<void> loadRequest(LoadRequestParams params) async {
    if (failLoad) throw PlatformException(code: 'load');
    url = params.uri;
  }

  @override
  Future<bool> canGoBack() async => hasHistory;

  @override
  Future<void> goBack() async => backs++;

  @override
  Future<void> reload() async => reloads++;
}
