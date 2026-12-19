import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsukuyomi/core/core.dart';
import 'package:tsukuyomi/database/database.dart' show DatabaseManga, DatabaseSource;
import 'package:tsukuyomi/l10n/l10n.dart';
import 'package:tsukuyomi/pages/library/library_service.dart';
import 'package:tsukuyomi/pages/search/search_page.dart';
import 'package:tsukuyomi/pages/source/source_service.dart';
import 'package:tsukuyomi/providers/platform/platform_metadata_provider.dart';
import 'package:tsukuyomi/widgets/widgets.dart';
import 'package:tsukuyomi_source/tsukuyomi_source.dart';

import '../../fixtures/cover_cache.dart';

void main() {
  const installed = DatabaseSource(id: 1, name: 'Example', source: '');

  Future<void> search(WidgetTester tester, _SearchSource source, {Stream<List<DatabaseManga>>? favorites}) async {
    mockCoverRequests();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          keyboardVisibleProvider.overrideWithValue(false),
          statusBarHeightProvider.overrideWithValue(0),
          sourcesStreamProvider.overrideWith((ref) => Stream.value([installed])),
          favoriteMangasStreamProvider.overrideWith((ref) => favorites ?? Stream.value([])),
          sourceByIdProvider(installed.id).overrideWith((ref) async => source),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: TsukuyomiLocalizations.localizationsDelegates,
          supportedLocales: TsukuyomiLocalizations.supportedLocales,
          home: SearchPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'example');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
  }

  testWidgets('Search results use titles and cover URLs without surrounding whitespace', (tester) async {
    const title = '星海  纪事？';
    const cover = 'https://example.test/cover';
    final manga = HttpSourceManga(url: '/manga', name: '\n $title \t', cover: '\t $cover \n');
    await search(tester, _SearchSource(installed.id, mangas: [manga]));
    expect(find.text(title), findsOneWidget);
    expect(manga.name, title);
    expect(coverProviders(tester).single.url, cover);
  });

  testWidgets('Search covers send only the origin of the manga URL', (tester) async {
    final manga = HttpSourceManga(url: 'https://books.example/manga', name: 'Example', cover: 'http://cdn.example/cover');
    await search(tester, _SearchSource(installed.id, mangas: [manga]));
    expect(coverProviders(tester).single.headers, {'Referer': 'https://books.example'});
  });

  testWidgets('Search covers use the physical size of the result card', (tester) async {
    tester.view.devicePixelRatio = 1.5;
    addTearDown(tester.view.resetDevicePixelRatio);
    final manga = HttpSourceManga(url: '/manga', name: 'Example', cover: 'https://example.test/cover');
    await search(tester, _SearchSource(installed.id, mangas: [manga]));
    expect(coverImages(tester).single.size, const Size(160.0, 240.0));
  });

  testWidgets('An empty first page and a failed request have distinct, actionable retry buttons', (tester) async {
    final source = _SearchSource(installed.id);
    await search(tester, source);

    final empty = find.widgetWithIcon(IconButton, Icons.search_off_outlined);
    const noResults = TsukuyomiSourceException.mangasNotFound('search');
    expect(find.textContaining(noResults.toString()), findsOneWidget);
    expect(tester.widget<IconButton>(empty).tooltip, 'Retry');
    expect(tester.widget<IconButton>(empty).color, isNull);
    source.error = StateError('offline');
    await tester.tap(empty);
    await tester.pumpAndSettle();

    final failed = find.widgetWithIcon(IconButton, Icons.refresh_outlined);
    expect(find.textContaining('offline'), findsOneWidget);
    expect(tester.widget<IconButton>(failed).color, Theme.of(tester.element(failed)).colorScheme.error);
    source.error = null;
    await tester.tap(failed);
    await tester.pumpAndSettle();
    expect(empty, findsOneWidget);
  });

  testWidgets('A failed source can be retried again while the previous error is fading out', (tester) async {
    const delay = Duration(milliseconds: 60);
    final source = _SearchSource(installed.id, delay: delay)..error = StateError('offline');
    await search(tester, source);
    expect(source.requests, 1);

    final retry = find.widgetWithIcon(IconButton, Icons.refresh_outlined);
    final position = tester.getCenter(retry);
    for (final count in [2, 3]) {
      await tester.tapAt(position);
      await tester.pump();
      await tester.pump(delay);
      await tester.pump(const Duration(milliseconds: 120));
      expect(source.requests, count);
    }
    await tester.pumpAndSettle();
    expect(retry, findsOneWidget);

    source.error = null;
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(source.requests, 4);
    expect(find.byIcon(Icons.search_off_outlined), findsOneWidget);
  });

  testWidgets('Library badges follow the source and URL when a manga is added or removed', (tester) async {
    const favorite = DatabaseManga(id: 1, source: 2, url: '/b', title: '', cover: '', favorite: true, auto: false, lastCheckAt: null);
    final favorites = StreamController<List<DatabaseManga>>()..add([favorite]);
    addTearDown(favorites.close);
    final mangas = [for (final url in ['/a', '/b']) HttpSourceManga(url: url, name: 'Example', cover: '')];
    await search(tester, _SearchSource(installed.id, mangas: mangas), favorites: favorites.stream);
    expect(find.byType(LibraryBooksIcon), findsNothing);
    final covers = find.byType(MangaCover);
    final first = tester.widget<MangaCover>(covers.first);

    final saved = favorite.copyWith(source: installed.id);
    favorites.add([saved]);
    await tester.pumpAndSettle();
    expect(tester.widget<MangaCover>(covers.first), same(first));
    final books = find.byType(LibraryBooksIcon);
    expect(find.descendant(of: covers.first, matching: books), findsNothing);
    final badge = find.descendant(of: covers.at(1), matching: books);
    expect(tester.getSize(find.ancestor(of: badge, matching: find.byType(Positioned)).first), const Size.square(20.0));
    final icon = tester.element(badge);
    expect(IconTheme.of(icon).color, Theme.of(icon).colorScheme.onSecondary);

    final second = tester.widget<MangaCover>(covers.at(1));
    favorites.add([saved.copyWith(title: 'Updated title')]);
    await tester.pumpAndSettle();
    expect(tester.widget<MangaCover>(covers.first), same(first));
    expect(tester.widget<MangaCover>(covers.at(1)), same(second));

    favorites.add([]);
    await tester.pumpAndSettle();
    expect(find.byType(LibraryBooksIcon), findsNothing);
  });
}

class _SearchSource extends Fake implements HttpSource {
  _SearchSource(this.id, {this.mangas = const [], this.delay});

  @override
  final int id;

  final List<HttpSourceManga> mangas;

  final Duration? delay;

  int requests = 0;

  Object? error;

  @override
  Map<String, String> getRequestHeaders() => const {'Referer': 'https://reader.example', 'User-Agent': 'Test reader'};

  @override
  Future<HttpSourceMangaEntries> getMangaEntries(SourceQuery query) async {
    requests++;
    if (delay case final delay?) await Future<void>.delayed(delay);
    if (error case final error?) throw error;
    return HttpSourceMangaEntries(mangas: mangas);
  }
}
