import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shimmer/shimmer.dart';
import 'package:tsukuyomi/l10n/l10n.dart';
import 'package:tsukuyomi/widgets/widgets.dart';

import '../../fixtures/cover_cache.dart';

void main() {
  const cover = 'https://example.test/cover.jpg';
  const url = 'https://example.test/book';

  Future<void> showCovers(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: TsukuyomiLocalizations.localizationsDelegates,
        supportedLocales: TsukuyomiLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    );
    await tester.pump(Duration.zero);
  }

  testWidgets('Different card sizes share a cover decode width that follows the display pixel ratio', (tester) async {
    tester.view.devicePixelRatio = 1.5;
    addTearDown(tester.view.resetDevicePixelRatio);
    final requests = mockCoverRequests();
    const image = MangaCoverImage(cover: cover, url: url);
    await showCovers(
      tester,
      const Row(
        children: [
          SizedBox(width: 100.0, child: image),
          SizedBox(width: 160.0, child: image),
        ],
      ),
    );
    final images = find.byType(CachedNetworkImage);
    expect(tester.widgetList<CachedNetworkImage>(images).map((image) => image.memCacheWidth), [264, 264]);
    expect(requests, [cover]);

    tester.view.devicePixelRatio = 2.0;
    await tester.pumpAndSettle();
    expect(tester.widgetList<CachedNetworkImage>(images).map((image) => image.memCacheWidth), [352, 352]);
  });

  testWidgets('A slow cover cross-fades the logo into retry and a missing cover skips the request', (tester) async {
    double opacityOf(Finder target) {
      final fades = find.ancestor(of: target, matching: find.byType(FadeTransition));
      return tester.widgetList<FadeTransition>(fades).fold(1.0, (opacity, fade) => opacity * fade.opacity.value);
    }

    final pending = StreamController<FileResponse>();
    final requests = mockCoverRequests(response: pending.stream);
    await showCovers(
      tester,
      const Row(
        children: [
          MangaCoverImage(cover: cover, url: url),
          MangaCoverImage(cover: '', url: url),
        ],
      ),
    );
    expect(requests, [cover]);
    expect(find.byIcon(Icons.image_outlined), findsOneWidget);

    final logo = find.byType(TsukuyomiLogo);
    await tester.pump(const Duration(milliseconds: 199));
    expect(logo, findsNothing);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.byType(Shimmer), findsOneWidget);
    await tester.pump(Duration.zero);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getSize(logo), const Size.square(32.0));
    expect(tester.widget<TsukuyomiLogo>(logo).color, Theme.of(tester.element(logo)).colorScheme.primary);

    pending.addError(StateError('Offline'));
    await pending.close();
    await tester.pump(Duration.zero);
    expect(logo, findsOneWidget);
    expect(opacityOf(logo), 1.0);
    final retry = find.byIcon(Icons.refresh_rounded);
    expect(opacityOf(retry), 0.0);
    await tester.pump(const Duration(milliseconds: 250));
    final progress = Curves.easeIn.transform(0.5);
    expect(opacityOf(logo), closeTo(1.0 - progress, 0.01));
    expect(opacityOf(retry), closeTo(progress, 0.01));
    await tester.pumpAndSettle();
    expect(logo, findsNothing);
    expect(retry, findsOneWidget);
  });

  testWidgets('A quick failure never starts the delayed logo during the transition', (tester) async {
    final pending = StreamController<FileResponse>();
    mockCoverRequests(response: pending.stream);
    await showCovers(tester, const MangaCoverImage(cover: cover, url: url));
    await tester.pump(const Duration(milliseconds: 180));
    pending.addError(StateError('Offline'));
    await pending.close();
    await tester.pump(Duration.zero);
    await tester.pump(const Duration(milliseconds: 75));
    expect(find.byType(TsukuyomiLogo), findsNothing);
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('Reduced motion replaces the static logo immediately on failure', (tester) async {
    final pending = StreamController<FileResponse>();
    mockCoverRequests(response: pending.stream);
    await showCovers(
      tester,
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: MangaCoverImage(cover: cover, url: url),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(TsukuyomiLogo), findsOneWidget);
    expect(find.byType(Shimmer), findsNothing);

    pending.addError(StateError('Offline'));
    await pending.close();
    await tester.pump(Duration.zero);
    expect(find.byType(TsukuyomiLogo), findsNothing);
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
  });

  testWidgets('Retry on a narrow cover only requests that cover and tapping the title opens the book', (tester) async {
    final requests = mockCoverRequests();
    var opened = 0;
    const other = 'https://example.test/other.jpg';
    const title = 'Two lines\nof title';
    await showCovers(
      tester,
      Row(
        children: [
          for (final address in [cover, other]) ...[
            SizedBox(
              width: 100.0,
              height: 152.0,
              child: MangaCover(
                title: title,
                onTap: () => opened++,
                image: MangaCoverImage(cover: address, url: url),
              ),
            ),
          ],
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(requests, [cover, other]);
    await tester.tap(find.byIcon(Icons.refresh_rounded).first);
    await tester.pumpAndSettle();
    expect(requests, [cover, other, cover]);
    expect(opened, 0);
    await tester.tapAt(tester.getCenter(find.text(title).first));
    expect(opened, 1);
  });

  testWidgets('A failed cover reloads only after its list item has been disposed', (tester) async {
    final requests = mockCoverRequests();
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await showCovers(
      tester,
      ListView.builder(
        controller: scroll,
        itemExtent: 152.0,
        itemCount: 20,
        itemBuilder: (_, index) => index == 0 ? const MangaCoverImage(cover: cover, url: url) : const SizedBox.shrink(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);

    // 刚滚出屏幕的卡片仍在列表缓存内
    scroll.jumpTo(160.0);
    await tester.pumpAndSettle();
    scroll.jumpTo(0.0);
    await tester.pumpAndSettle();
    expect(requests, [cover]);

    scroll.jumpTo(1200.0);
    await tester.pumpAndSettle();
    expect(find.byType(MangaCoverImage, skipOffstage: false), findsNothing);
    scroll.jumpTo(0.0);
    await tester.pumpAndSettle();
    expect(requests, [cover, cover]);
  });
}
