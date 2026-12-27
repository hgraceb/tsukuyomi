import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsukuyomi/core/core.dart';
import 'package:tsukuyomi/l10n/l10n.dart';
import 'package:tsukuyomi/pages/library/library_service.dart';
import 'package:tsukuyomi/pages/manga/manga_controller.dart';
import 'package:tsukuyomi/pages/webview/webview_page.dart';

import '../../fixtures/update_fixtures.dart';

void main() {
  testWidgets('A manga without a web URL has no website action', (tester) async {
    await _pumpManga(tester, '123,456');
    expect(find.text('manga-title-1'), findsOneWidget);
    expect(find.byIcon(Icons.open_in_new), findsNothing);
  });

  testWidgets('Missing WebView2 opens the runtime website without leaving the manga', (tester) async {
    final platform = _WebPlatform();
    InAppWebViewPlatform.instance = platform;
    await _pumpManga(tester, 'https://books.example/series/1');
    await tester.tap(find.byTooltip('WebView'));
    await _pumpTransition(tester);

    expect(platform.browser.url, 'https://developer.microsoft.com/microsoft-edge/webview2');
    expect(find.text('manga-title-1'), findsOneWidget);
    expect(find.byType(InAppWebView), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Windows follows the app theme without reloading', (tester) async {
    const url = 'https://books.example/series/1';
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => 'support');
    messenger.setMockMethodCallHandler(const MethodChannel('window_manager'), (_) async => null);
    InAppWebViewPlatform.instance = _WebPlatform();
    final page = WebViewPage(url: Uri.parse(url));

    Future<void> pumpTheme(ThemeData theme) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          localizationsDelegates: TsukuyomiLocalizations.localizationsDelegates,
          supportedLocales: TsukuyomiLocalizations.supportedLocales,
          home: page,
        ),
      );
      await tester.pumpAndSettle();
    }

    await pumpTheme(ThemeData.dark());
    final params = tester.widget<InAppWebView>(find.byType(InAppWebView)).platform.params;
    expect(params.initialUrlRequest, isNull);
    final controller = _Controller();
    params.onWebViewCreated!(controller);
    await tester.pump();
    expect(controller.events, ['dark', url]);

    await pumpTheme(ThemeData.light());
    expect(controller.events, ['dark', url, 'light']);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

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
    final controller = _Controller();
    params.onWebViewCreated!(controller);
    params.onTitleChanged!(controller, 'Book');
    params.onUpdateVisitedHistory!(controller, WebUri('https://reader.example/1'), false);
    await tester.pump();
    await tester.pump();
    expect(find.text('Book'), findsOneWidget);
    expect(find.text('reader.example'), findsOneWidget);
    await tester.tap(find.byTooltip('Refresh'));
    expect(controller.reloads, 1);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(controller.backs, 1);
    expect(webView, findsOneWidget);

    await tester.tap(find.byType(CloseButton));
    await _pumpTransition(tester);
    expect(find.text('manga-title-1'), findsOneWidget);
    expect(webView, findsNothing);
  });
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

class _WebPlatform extends InAppWebViewPlatform {
  final browser = _Browser();

  @override
  PlatformWebViewEnvironment createPlatformWebViewEnvironmentStatic() => _Environment();

  @override
  PlatformInAppBrowser createPlatformInAppBrowserStatic() => browser;

  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(PlatformInAppWebViewWidgetCreationParams params) => _WebView(params);
}

class _Environment extends PlatformWebViewEnvironment {
  _Environment() : super.implementation(const PlatformWebViewEnvironmentCreationParams());

  @override
  Future<PlatformWebViewEnvironment> create({WebViewEnvironmentSettings? settings}) async => this;

  @override
  Future<String?> getAvailableVersion({String? browserExecutableFolder}) async => null;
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
