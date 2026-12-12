import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsukuyomi/core/core.dart';
import 'package:tsukuyomi/l10n/l10n.dart';
import 'package:tsukuyomi/pages/library/library_page.dart';
import 'package:tsukuyomi/pages/library/library_service.dart';
import 'package:tsukuyomi/pages/source/source_repository.dart';
import 'package:tsukuyomi/pages/source/source_service.dart';
import 'package:tsukuyomi/widgets/image/manga_cover.dart';

import '../../fixtures/cover_cache.dart';
import '../../fixtures/update_fixtures.dart';

void main() {
  testWidgets('Favorites remain visible and open by manga ID when another source cannot initialize', (tester) async {
    mockCoverRequests();
    const cover = 'https://cdn.example/22.jpg';
    var sourceLoads = 0;
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (context, state) => const LibraryPage()),
        GoRoute(
          name: TsukuyomiRouter.manga.name,
          path: '/manga/:mangaId',
          builder: (context, state) => Text('detail-${state.params['mangaId']}'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          favoriteMangasStreamProvider.overrideWith(
            (ref) => Stream.value([
              mangaFixture(11),
              mangaFixture(22, source: 2).copyWith(url: 'https://books.example:8443/series/22?lang=en#info', cover: cover),
              mangaFixture(33, source: 3),
              mangaFixture(44, source: 4),
            ]),
          ),
          sourceRepositoryProvider.overrideWithValue(_Sources()),
          sourceByIdProvider(1).overrideWith((ref) async => UpdateSourceFixture()),
          sourceByIdProvider(2).overrideWith((ref) async {
            sourceLoads++;
            throw const FormatException('Invalid source script');
          }),
          sourceByIdProvider(3).overrideWith((ref) async => UpdateSourceFixture(id: 3)),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: TsukuyomiLocalizations.localizationsDelegates,
          supportedLocales: TsukuyomiLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.widgetList<Tab>(find.byType(Tab)).map((tab) => tab.text), ['A', 'B', 'C', '4']);
    expect(tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage).first).httpHeaders, isEmpty);
    await tester.tap(find.text('B'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(MangaCover, 'manga-title-22').hitTestable(), findsOneWidget);
    final image = find.byWidgetPredicate((widget) => widget is CachedNetworkImage && widget.imageUrl == cover);
    expect(tester.widget<CachedNetworkImage>(image).httpHeaders, {'Referer': 'https://books.example:8443'});
    expect(sourceLoads, 0);
    await tester.tap(find.text('C'));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.text('manga-title-33')));
    await tester.pumpAndSettle();
    expect(find.text('detail-33'), findsOneWidget);
  });
}

class _Sources extends Fake implements SourceRepository {
  @override
  Future<Map<int, String>> querySourceNames(Iterable<int> sourceIds) async => {1: 'A', 2: 'B', 3: 'C'};
}
