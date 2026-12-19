import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shimmer/shimmer.dart';
import 'package:tsukuyomi/core/core.dart';
import 'package:tsukuyomi/l10n/l10n.dart';
import 'package:tsukuyomi/widgets/image/cover_image_provider.dart';
import 'package:tsukuyomi/widgets/widgets.dart';

import '../../fixtures/cover_cache.dart';

void main() {
  const cover = 'https://example.test/cover.jpg';
  const url = 'https://example.test/book';

  CoverImageProvider coverKey(WidgetTester tester) {
    return CoverImageProvider(const CachedNetworkImageProvider(cover), size: const Size(176.0, 264.0) * tester.view.devicePixelRatio);
  }

  Future<void> cacheCover(WidgetTester tester, CoverImageProvider key) async {
    final image = await tester.runAsync(() => createTestImage());
    imageCache.putIfAbsent(key, () => OneFrameImageStreamCompleter(Future.value(ImageInfo(image: image!))));
    addTearDown(() => imageCache.evict(key));
    await tester.pump();
  }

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

  Future<ScrollController> showCoverList(WidgetTester tester) async {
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
    return scroll;
  }

  testWidgets('Different card sizes share a cover target size that follows the display pixel ratio', (tester) async {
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
    expect(coverImages(tester).map((image) => image.size), const [Size(264.0, 396.0), Size(264.0, 396.0)]);
    expect(requests, [cover]);

    tester.view.devicePixelRatio = 2.0;
    await tester.pumpAndSettle();
    expect(coverImages(tester).map((image) => image.size), const [Size(352.0, 528.0), Size(352.0, 528.0)]);
  });

  testWidgets('A smaller cover reuses the default cover without reading the file again', (tester) async {
    final key = coverKey(tester);
    await cacheCover(tester, key);
    final requests = mockCoverRequests();

    await showCovers(tester, const MangaCoverImage(cover: cover, url: url, height: 160.0));
    expect(requests, isEmpty);
    expect(coverImages(tester).single, key);
    expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
  });

  testWidgets('A smaller cover shares a pending request and can retry after failure', (tester) async {
    final requests = mockCoverRequests();
    await showCovers(
      tester,
      const Row(
        children: [
          MangaCoverImage(cover: cover, url: url),
          MangaCoverImage(cover: cover, url: url, height: 160.0),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(requests, [cover]);
    expect(find.byIcon(Icons.refresh_rounded), findsNWidgets(2));

    await tester.tap(find.byIcon(Icons.refresh_rounded).last);
    await tester.pumpAndSettle();
    expect(requests, [cover, cover]);
  });

  testWidgets('A cached small cover is used only for its own size', (tester) async {
    tester.view.devicePixelRatio = 1.5;
    addTearDown(tester.view.resetDevicePixelRatio);
    const small = CoverImageProvider(CachedNetworkImageProvider(cover), size: Size(160.0, 240.0));
    await cacheCover(tester, small);
    final requests = mockCoverRequests();

    await showCovers(tester, const MangaCoverImage(cover: cover, url: url));
    await tester.pumpAndSettle();
    expect(requests, [cover]);

    await cacheCover(tester, coverKey(tester));
    await showCovers(tester, const MangaCoverImage(cover: cover, url: url, height: 160.0));
    expect(coverImages(tester).single, small);
    expect(requests, [cover]);
  });

  for (final delay in [100, 500]) {
    testWidgets('A cover loaded in ${delay}ms only fades out a visible logo', (tester) async {
      final key = coverKey(tester);
      final frame = Completer<ImageInfo>.sync();
      imageCache.putIfAbsent(key, () => OneFrameImageStreamCompleter(frame.future));
      addTearDown(() => imageCache.evict(key));
      final image = await tester.runAsync(() => createTestImage());

      await showCovers(tester, const MangaCoverImage(cover: cover, url: url));
      for (var elapsed = 0; elapsed < delay; elapsed += 100) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      frame.complete(ImageInfo(image: image!));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      final logo = find.byType(TsukuyomiLogo);
      if (delay < 200) {
        expect(logo, findsNothing);
      } else {
        final fade = find.ancestor(of: logo, matching: find.byType(FadeTransition));
        expect(tester.widget<FadeTransition>(fade.first).opacity.value, closeTo(Curves.easeInOutCubic.transform(0.5), 0.01));
      }
      await tester.pumpAndSettle();
      expect(logo, findsNothing);
      expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
    });
  }

  testWidgets('A cover can finish loading again while the previous logo is fading out', (tester) async {
    const loading = ImagePlaceholder(status: ImageLoadStatus.loading);
    const loaded = ImagePlaceholder(status: ImageLoadStatus.loaded);
    final logo = find.byType(TsukuyomiLogo);

    await showCovers(tester, loading);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 300));
    expect(logo, findsOneWidget);
    await showCovers(tester, loaded);

    // 上一轮淡出结束前再次加载并显示封面
    await tester.pump(const Duration(milliseconds: 30));
    await showCovers(tester, loading);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 30));
    await showCovers(tester, loaded);
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(logo, findsNothing);
  });

  testWidgets('Retry waits for the failed cover file to be removed before requesting it again', (tester) async {
    final removed = Completer<void>();
    final requests = mockCoverRequests(
      onRemove: (key) {
        expect(key, cover);
        return removed.future;
      },
    );
    await showCovers(tester, const MangaCoverImage(cover: cover, url: url));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.refresh_rounded));
    await tester.pump();
    expect(requests, [cover]);

    removed.complete();
    await tester.pumpAndSettle();
    expect(requests, [cover, cover]);
  });

  Future<(ScrollController, List<String>)> failCoverRefresh(WidgetTester tester) async {
    final key = coverKey(tester);
    final image = await tester.runAsync(() => createTestImage());
    final stream = OneFrameImageStreamCompleter(Future.value(ImageInfo(image: image!)));
    imageCache.putIfAbsent(key, () => stream);
    addTearDown(() => imageCache.evict(key));

    final requests = mockCoverRequests();
    final scroll = await showCoverList(tester);
    expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
    stream.reportError(exception: StateError('Refresh failed'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
    expect(requests, isEmpty);
    return (scroll, requests);
  }

  testWidgets('Retry reloads a resized cover whose refresh failed after the first frame', (tester) async {
    final (_, requests) = await failCoverRefresh(tester);

    await tester.tap(find.byIcon(Icons.refresh_rounded));
    await tester.pumpAndSettle();
    expect(requests, [cover]);
  });

  testWidgets('Scrolling back reloads a resized cover whose refresh failed after the first frame', (tester) async {
    final (scroll, requests) = await failCoverRefresh(tester);
    scroll.jumpTo(1200.0);
    await tester.pumpAndSettle();
    expect(find.byType(MangaCoverImage, skipOffstage: false), findsNothing);
    expect(requests, isEmpty);

    scroll.jumpTo(0.0);
    await tester.pumpAndSettle();
    expect(requests, [cover]);
  });

  testWidgets('Rebuilding a failed card preserves the new cover shared by another card', (tester) async {
    final image = await tester.runAsync(() => createTestImage());
    final requests = mockCoverRequests();

    Widget cards(int count) => Row(
      children: [
        for (var i = 0; i < count; i++) MangaCoverImage(cover: cover, url: '$url/$i'),
      ],
    );

    await showCovers(tester, cards(1));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);

    final key = await coverImages(tester).single.obtainKey(ImageConfiguration.empty);
    imageCache.putIfAbsent(key, () => OneFrameImageStreamCompleter(Future.value(ImageInfo(image: image!))));
    addTearDown(() => imageCache.evict(key));
    await showCovers(tester, cards(2));
    await tester.pumpAndSettle();
    expect(requests, [cover]);
    expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);

    await showCovers(tester, cards(2));
    expect(imageCache.containsKey(key), isTrue);
  });

  testWidgets('A slow cover morphs into retry on failure and back into the logo on retry', (tester) async {
    final pending = StreamController<FileResponse>.broadcast();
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
    final retry = find.byIcon(Icons.refresh_rounded);
    await tester.pump(const Duration(milliseconds: 199));
    expect(logo, findsNothing);
    await tester.pump(const Duration(milliseconds: 1));
    final shimmer = tester.state(find.byType(Shimmer));
    await tester.pump(const Duration(milliseconds: 300));
    final colors = Theme.of(tester.element(logo)).colorScheme;
    expect(tester.getSize(logo), const Size.square(32.0));
    expect(tester.widget<TsukuyomiLogo>(logo).color, colors.primary);

    pending.addError(StateError('Offline'));
    await tester.pump();
    expect(tester.state(find.byType(Shimmer)), same(shimmer));
    expect(retry, findsNothing);
    await tester.pump(const Duration(milliseconds: 150));
    final progress = Curves.easeInOutCubic.transform(0.5);
    final halfway = tester.getSize(logo);
    expect(halfway.width, closeTo(32.0 - 8.0 * progress, 0.01));
    expect(tester.widget<TsukuyomiLogo>(logo).color, Color.lerp(colors.primary, colors.onSurfaceVariant, progress));
    await tester.pump(const Duration(milliseconds: 150));
    expect(logo, findsNothing);
    expect(retry, findsOneWidget);

    await tester.tap(retry);
    await tester.pump();
    expect(requests, [cover, cover]);
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.getSize(logo), halfway);
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.getSize(logo), const Size.square(32.0));
    expect(retry, findsNothing);

    pending.addError(StateError('Still offline'));
    await pending.close();
    await tester.pumpAndSettle();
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

  testWidgets('Replacing a failed cover starts a new loading delay instead of reversing the retry icon', (tester) async {
    mockCoverRequests();
    await showCovers(tester, const MangaCoverImage(cover: cover, url: url));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);

    final pending = StreamController<FileResponse>();
    mockCoverRequests(response: pending.stream);
    await showCovers(tester, const MangaCoverImage(cover: 'https://example.test/other.jpg', url: url));
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byIcon(Icons.refresh_rounded), findsNothing);
    expect(find.byType(TsukuyomiLogo), findsNothing);
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(TsukuyomiLogo), findsOneWidget);

    pending.addError(StateError('Offline'));
    await pending.close();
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
    final scroll = await showCoverList(tester);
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

  testWidgets('A cover that fails after scrolling off screen reloads on return', (tester) async {
    final pending = StreamController<FileResponse>.broadcast();
    final requests = mockCoverRequests(response: pending.stream);
    final scroll = await showCoverList(tester);
    scroll.jumpTo(1200.0);
    await tester.pumpAndSettle();
    expect(find.byType(MangaCoverImage, skipOffstage: false), findsNothing);

    pending.addError(StateError('Offline'));
    await tester.pump();
    scroll.jumpTo(0.0);
    await tester.pump();
    expect(requests, [cover, cover]);

    pending.addError(StateError('Offline'));
    await pending.close();
    await tester.pumpAndSettle();
  });
}
