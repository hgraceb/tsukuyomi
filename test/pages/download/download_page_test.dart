import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsukuyomi/core/core.dart';
import 'package:tsukuyomi/database/database.dart' show DatabaseDownload;
import 'package:tsukuyomi/l10n/l10n.dart';
import 'package:tsukuyomi/pages/download/download_repository.dart';
import 'package:tsukuyomi/pages/download/download_service.dart';
import 'package:tsukuyomi/pages/library/library_service.dart';
import 'package:tsukuyomi/pages/search/search_page.dart';
import 'package:tsukuyomi/pages/source/source_service.dart';
import 'package:tsukuyomi/providers/providers.dart';

import '../../fixtures/update_fixtures.dart';

void main() {
  testWidgets('Opening search after visiting updates and failed downloads has no conflicting heroes', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final router = TsukuyomiRouterConfig();
    addTearDown(router.dispose);
    const download = DatabaseDownload(source: 1, manga: 1, chapter: 10001, total: 10, progress: 4, error: 'failed');
    final item = DownloadWithExtra(download: download, chapter: chaptersFixture(1).first, manga: mangaFixture(1));
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(await SharedPreferences.getInstance()),
        keyboardVisibleProvider.overrideWithValue(false),
        statusBarHeightProvider.overrideWithValue(0),
        favoriteMangasGroupBySourceProvider.overrideWith((ref) async => {(id: 1, name: 'Sample'): []}),
        sourcesStreamProvider.overrideWith((ref) => Stream.value([])),
        downloadsStreamProvider.overrideWith((ref) => Stream.value([item])),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          theme: TsukuyomiTheme(container.read(themePredefinedProvider).first).themeData,
          locale: const Locale('en'),
          localizationsDelegates: TsukuyomiLocalizations.localizationsDelegates,
          supportedLocales: TsukuyomiLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.update_outlined));
    await tester.pump();
    expect(find.byType(FloatingActionButton), findsOneWidget);

    await tester.tap(find.byIcon(Icons.download_outlined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byTooltip('Retry all'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.collections_bookmark_outlined));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.search));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(find.byType(SearchPage), findsOneWidget);
  });
}
