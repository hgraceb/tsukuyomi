import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsukuyomi/core/core.dart';
import 'package:tsukuyomi/l10n/l10n.dart';
import 'package:tsukuyomi/pages/library/library_page.dart';
import 'package:tsukuyomi/pages/library/library_service.dart';
import 'package:tsukuyomi/pages/source/source_repository.dart';
import 'package:tsukuyomi/pages/source/source_service.dart';

import '../../fixtures/update_fixtures.dart';

void main() {
  testWidgets('Favorites remain visible and open by manga ID when another source cannot initialize', (tester) async {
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
              mangaFixture(22, source: 2),
              mangaFixture(33, source: 3),
              mangaFixture(44, source: 4),
            ]),
          ),
          sourceRepositoryProvider.overrideWithValue(_Sources()),
          sourceByIdProvider(1).overrideWith((ref) async => UpdateSourceFixture()),
          sourceByIdProvider(2).overrideWith((ref) async => throw const FormatException('Invalid source script')),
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
    await tester.tap(find.text('B'));
    await tester.pumpAndSettle();
    expect(find.byType(Card).hitTestable(), findsOneWidget);
    await tester.tap(find.text('C'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Card).hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('detail-33'), findsOneWidget);
  });
}

class _Sources extends Fake implements SourceRepository {
  @override
  Future<Map<int, String>> querySourceNames(Iterable<int> sourceIds) async => {1: 'A\na.dart', 2: 'B\nb.dart', 3: 'C'};
}
