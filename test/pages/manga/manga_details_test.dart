import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/open.dart'; // ignore: depend_on_referenced_packages
import 'package:tsukuyomi/constants/mock.dart';
import 'package:tsukuyomi/database/database.dart';
import 'package:tsukuyomi/pages/chapter/chapter_service.dart';
import 'package:tsukuyomi/pages/chapter/providers/chapter_sync_with_source.dart';
import 'package:tsukuyomi/pages/download/download_service.dart';
import 'package:tsukuyomi/pages/library/library_service.dart';
import 'package:tsukuyomi/pages/manga/manga_controller.dart';
import 'package:tsukuyomi/pages/manga/manga_repository.dart';
import 'package:tsukuyomi/pages/manga/manga_service.dart';
import 'package:tsukuyomi/pages/source/source_service.dart';
import 'package:tsukuyomi/providers/update/update_service.dart';
import 'package:tsukuyomi/providers/update/update_state.dart';
import 'package:tsukuyomi_source/tsukuyomi_source.dart';

import '../../fixtures/download_fixtures.dart';
import '../../fixtures/update_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    if (Platform.isWindows) open.overrideFor(OperatingSystem.windows, () => DynamicLibrary.open('winsqlite3.dll'));
  });

  test('A fresh library follows source and manga order across separate files', () async {
    final manga = _mangaJson();
    _mockIndex(
      [
        {'name': 'Beta', 'source': 'assets/sources/mixed/beta.dart', 'mangas': 'assets/sources/mixed/beta.json', 'enabled': true},
        {
          'name': 'Disabled',
          'source': 'assets/sources/adult/disabled.dart',
          'mangas': 'assets/sources/adult/disabled.json',
          'enabled': false,
        },
        {'name': 'alpha', 'source': 'assets/sources/clean/alpha.dart', 'mangas': 'assets/sources/clean/alpha.json', 'enabled': true},
      ],
      files: {
        'assets/sources/mixed/beta.dart': 'main() => null;',
        'assets/sources/mixed/beta.json': jsonEncode([
          {...manga, 'id': 90, 'title': 'Z'},
          {...manga, 'id': 10, 'title': 'A', 'url': 'another-url'},
        ]),
        'assets/sources/clean/alpha.dart': 'main() => null;',
        'assets/sources/clean/alpha.json': jsonEncode([manga]),
      },
    );
    final container = await _openLibrary();
    final groups = await container.read(favoriteMangasGroupBySourceProvider.future);
    expect(groups.keys.map((source) => source.name.split('\n').first), ['Beta', 'alpha']);
    expect(groups.values.first.map((book) => book.title), ['Z', 'A']);
    expect(groups.values.first.first.url, manga['url']);
    expect(groups.values.last.single.url, manga['url']);
    expect(groups.values.first.first.id, isNot(groups.values.last.single.id));
  });

  test('The public example loads when the source index is absent', () async {
    _mockIndex(null);
    final container = await _openLibrary();
    final groups = await container.read(favoriteMangasGroupBySourceProvider.future);
    expect(groups.keys.single.name, 'Example Source\nassets/example/example.dart');
    final manga = groups.values.single.single;
    expect(manga.title, 'Example Manga');
    expect(manga.auto, isFalse);
  });

  test('Missing both indexes skips the preset import', () async {
    _mockIndex(null, includeExample: false);
    final database = await getMockDatabase();
    expect(database.sources, isEmpty);
    expect(database.mangas, isEmpty);
  });

  test('An empty source index takes precedence over the public example', () async {
    _mockIndex([]);
    final database = await getMockDatabase();
    expect(database.sources, isEmpty);
    expect(database.mangas, isEmpty);
  });

  for (final (field, file) in [('source', 'missing.dart'), ('mangas', 'missing.json')]) {
    test('A missing $field asset skips the import without loading the public example', () async {
      _mockIndex([
        {..._source, field: 'assets/sources/clean/$file'},
      ]);
      final database = await getMockDatabase();
      expect(database.sources, isEmpty);
      expect(database.mangas, isEmpty);
    });
  }

  test('An existing library stays readable when a manga file contains invalid JSON', () async {
    final documents = await useTemporaryDocumentsDirectory();
    final file = File(p.join(documents.path, 'library.sqlite'));

    Future<DatabaseManga> readManga() async {
      final database = TsukuyomiDatabase.forTesting(NativeDatabase(file));
      try {
        return await database.select(database.mangaTable).getSingle();
      } finally {
        await database.close();
      }
    }

    _mockManga(_mangaJson());
    final original = await readManga();
    const path = 'assets/sources/clean/sample.json';
    final source = {..._source, 'mangas': path};
    _mockIndex([source], files: {path: '[{'});
    expect(await readManga(), original);
  });

  test('Importing a search result reuses its ID, progress and download on subsequent opens', () async {
    final book = _mangaJson()
      ..remove('description')
      ..['cover'] = '  index-cover  ';
    final entry = HttpSourceMangaDetails(url: book['url'], name: 'Search result', cover: 'cover', description: 'Synopsis', chapters: []);
    final checked = DateTime.utc(2026, 11, 15);
    final documents = await useTemporaryDocumentsDirectory();
    final file = File(p.join(documents.path, 'library.sqlite'));
    _mockIndex([_source]);
    final database = TsukuyomiDatabase.forTesting(NativeDatabase(file));
    final container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(database)]);
    final int id;
    try {
      final source = await database.select(database.sourceTable).getSingle();
      id = await container.read(mangaServiceProvider).insertSourceManga(source.id, entry);
      await container.read(mangaRepositoryProvider).updateLastCheckAt(id, checked);
      final chapter = chaptersFixture(id, total: 1).single.copyWith(progress: 7);
      await database.into(database.chapterTable).insert(chapter);
      await database.into(database.downloadTable).insert(chapter.toDownloadable(source.id));
    } finally {
      container.dispose();
      await database.close();
    }

    _mockManga(book);
    for (var i = 0; i < 2; i++) {
      final reopened = TsukuyomiDatabase.forTesting(NativeDatabase(file));
      final reader = ProviderContainer(overrides: [databaseProvider.overrideWithValue(reopened)]);
      try {
        final manga = await _read(reader);
        expect(manga.id, id);
        expect(manga.title, book['title']);
        expect(manga.cover, 'index-cover');
        expect(manga.description, entry.description);
        expect(manga.favorite, isTrue);
        expect(manga.auto, isTrue);
        expect(manga.lastCheckAt?.toUtc(), checked);
        final chapters = await reader.read(mangaRepositoryProvider).watchChapters(id).first;
        expect(chapters.single.progress, 7);
        expect((await reopened.select(reopened.downloadTable).getSingle()).chapter, chapters.single.id);
        expect(await reader.read(mangaServiceProvider).insertSourceManga(manga.source, entry), id);
      } finally {
        reader.dispose();
        await reopened.close();
      }
    }
  });

  test('Index reimport trims title edges and finds a chapter downloaded after refresh', () async {
    const title = 'First\r\n/ Second?';
    const chapterTitle = 'Part:\t1 | 2';
    _mockManga(_mangaJson()..['title'] = '\n$title \t');

    final documents = await useTemporaryDocumentsDirectory();
    final file = File(p.join(documents.path, 'library.sqlite'));
    final source = UpdateSourceFixture(
      id: MockSource.fromJson(_source).id,
      chapters: [HttpSourceChapter(url: 'chapter-url', name: '\t$chapterTitle\n', public: false)],
    );
    final database = TsukuyomiDatabase.forTesting(NativeDatabase(file));
    final container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(database)]);
    try {
      final seeded = await _read(container);
      expect(seeded.title, title);
      await container.read(chapterSyncWithSourceProvider(source, seeded)).sync();
      final refreshed = await _read(container);
      final chapter = await database.select(database.chapterTable).getSingle();
      expect((refreshed.title, chapter.title), (title, chapterTitle));

      final service = container.read(downloadServiceProvider);
      final temp = await service.getTempChapterDir(source, refreshed, chapter);
      final dir = await service.getChapterDir(source, refreshed, chapter);
      expect(p.basename(dir.parent.path), 'First Ⳇ Second？');
      expect(p.basename(dir.path), 'Part꞉ 1 ǀ 2');
      await temp.create(recursive: true);
      await File(p.join(temp.path, '001.jpg')).writeAsBytes([1, 2, 3]);
      await temp.rename(dir.path);
    } finally {
      container.dispose();
      await database.close();
    }

    final reopened = TsukuyomiDatabase.forTesting(NativeDatabase(file));
    final reader = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(reopened),
        sourceByIdProvider(source.id).overrideWith((ref) async => source),
      ],
    );
    addTearDown(() async {
      reader.dispose();
      await reopened.close();
    });
    final manga = await _read(reader);
    final chapter = await reopened.select(reopened.chapterTable).getSingle();
    expect((manga.title, chapter.title), (title, chapterTitle));
    final details = reader.listen(mangaControllerProvider(manga.id.toString()).future, (_, _) {});
    final row = (await details.read()).chapters.single;
    expect(row.downloaded, isTrue);
    expect(row.enabled, isTrue);
    final images = await reader.read(chapterImagesProvider(source, manga, chapter).future);
    expect(await File(images.single.url).readAsBytes(), [1, 2, 3]);
  });

  for (final automatic in [false, true]) {
    for (final empty in [false, true]) {
      test('Detail refresh saves metadata and preserves local state: automatic=$automatic, empty=$empty', () async {
        final container = await _seed();
        final database = container.read(databaseProvider);
        final original = await _read(container);
        await container.read(mangaServiceProvider).updateFavorite(original.id, false);
        final local = chaptersFixture(original.id, total: 1).single.copyWith(images: 12, progress: 7);
        await database.into(database.chapterTable).insert(local);
        await database.into(database.downloadTable).insert(local.toDownloadable(1));
        final chapter = HttpSourceChapter(url: local.url, name: ' Updated chapter\t', date: 'new-date', public: false);
        final source = UpdateSourceFixture(
          details: HttpSourceMangaDetails(
            url: 'canonical-url',
            name: '\nUpdated title\t',
            cover: 'updated-cover',
            status: SourceMangaStatus.completed,
            description: 'Updated synopsis',
            authors: [const SourceMangaAuthor(name: 'Carol', role: 'Writer', id: 'author-3', url: 'https://example.com/authors/3')],
            tags: [],
            chapters: empty ? [] : [chapter],
          ),
        );

        if (automatic) {
          final item = await container.read(updateServiceProvider).updateManga(source, original);
          expect(item.outcome, empty ? UpdateOutcome.chaptersEmpty : UpdateOutcome.updated);
        } else {
          final result = await container.read(chapterSyncWithSourceProvider(source, original)).sync();
          expect(result.sourceCount, empty ? 0 : 1);
        }

        final updated = await _read(container);
        expect(source.calls, 1);
        expect(updated.url, original.url);
        expect(updated.title, 'Updated title');
        expect(updated.cover, 'updated-cover');
        expect(updated.status, SourceMangaStatus.completed);
        expect(updated.description, 'Updated synopsis');
        expect(updated.authors.single.name, 'Carol');
        expect(updated.authors.single.role, 'Writer');
        expect(updated.authors.single.id, 'author-3');
        expect(updated.authors.single.url, 'https://example.com/authors/3');
        expect(updated.tags, isEmpty);
        expect(updated.languages, original.languages);
        expect(updated.favorite, isFalse);
        expect(updated.auto, original.auto);
        final savedChapter = await database.select(database.chapterTable).getSingle();
        expect(savedChapter.id, local.id);
        expect(savedChapter.title, empty ? local.title : 'Updated chapter');
        expect(savedChapter.images, 12);
        expect(savedChapter.progress, 7);
        expect(await database.select(database.downloadTable).get(), hasLength(1));
      });
    }

    test('A detail parsing failure preserves the previous record: automatic=$automatic', () async {
      final container = await _seed();
      final original = await _read(container);
      final source = UpdateSourceFixture(error: const FormatException('Invalid chapter'));

      if (automatic) {
        final item = await container.read(updateServiceProvider).updateManga(source, original);
        expect(item.outcome, UpdateOutcome.parseError);
        expect(item.message, contains('Invalid chapter'));
      } else {
        await expectLater(container.read(chapterSyncWithSourceProvider(source, original)).sync(), throwsFormatException);
      }

      expect(await _read(container), original);
    });
  }

  test('Index details persist as separate columns and local records provide the detail request', () async {
    final container = await _seed();
    final database = container.read(databaseProvider);
    final manga = await _read(container);
    expect(manga.status, SourceMangaStatus.ongoing);
    expect(manga.description, contains('\n\n'));
    expect(manga.authors, [
      const SourceMangaAuthor(name: 'Alice', role: 'Writer', id: 'author-1', url: 'https://example.com/authors/1'),
      const SourceMangaAuthor(name: 'Bob'),
    ]);
    const tag = SourceMangaTag(type: SourceMangaTagType.category, name: 'Fantasy', id: '1', url: 'https://example.com/categories/1');
    expect(manga.tags.first, tag);
    expect(manga.languages, ['ja', 'zh-Hans']);
    expect(manga.favorite, isTrue);
    expect(manga.auto, isTrue);
    final source = manga.toHttpSourceManga();
    expect((source.url, source.name, source.cover), (manga.url, manga.title, manga.cover));
    final row = await database.customSelect('SELECT * FROM manga').getSingle();
    expect(row.data.containsKey('metadata'), isFalse);
    expect(row.read<String>('status'), 'ongoing');
    expect(jsonDecode(row.read<String>('authors')), [
      {'name': 'Alice', 'role': 'Writer', 'id': 'author-1', 'url': 'https://example.com/authors/1'},
      {'name': 'Bob', 'role': null, 'id': null, 'url': null},
    ]);
    expect(jsonDecode(row.read<String>('tags')), [
      {'type': 'category', 'name': 'Fantasy', 'id': '1', 'url': 'https://example.com/categories/1'},
      {'type': 'tag', 'name': 'Adventure', 'id': null, 'url': null},
    ]);
    expect(jsonDecode(row.read<String>('languages')), ['ja', 'zh-Hans']);
  });

  test('Source patches preserve omitted details and independently updated user state', () async {
    final container = await _seed();
    final service = container.read(mangaServiceProvider);
    final repository = container.read(mangaRepositoryProvider);
    final original = await _read(container);
    final checked = DateTime.utc(2026, 11, 15);
    await repository.updateLastCheckAt(original.id, checked);
    await repository.updateManga(MangaTableCompanion(id: Value(original.id), auto: const Value(false)));
    await service.updateFavorite(original.id, false);
    await service.insertSourceManga(original.source, HttpSourceManga(url: original.url, name: 'New title', cover: 'new-cover'));
    final updated = await _read(container);
    expect(updated.title, 'New title');
    expect(updated.cover, 'new-cover');
    expect(updated.authors, original.authors);
    expect(updated.tags, original.tags);
    expect(updated.languages, original.languages);
    expect(updated.description, original.description);
    expect(updated.status, original.status);
    expect(updated.favorite, isFalse);
    expect(updated.auto, isFalse);
    expect(updated.lastCheckAt?.toUtc(), checked);

    final source = UpdateSourceFixture(
      details: HttpSourceMangaDetails(
        url: original.url,
        name: updated.title,
        cover: updated.cover,
        status: SourceMangaStatus.unknown,
        description: '',
        authors: [],
        tags: [],
        languages: [],
        chapters: [],
      ),
    );
    await container.read(chapterSyncWithSourceProvider(source, original)).sync();
    final cleared = await _read(container);
    _expectEmptyDetails(cleared);
    expect(cleared.favorite, isFalse);
    expect(cleared.auto, isFalse);
    expect(cleared.lastCheckAt?.toUtc(), checked);
  });

  test('Favorite changes from an older snapshot retain newly fetched details', () async {
    final container = await _seed();
    final service = container.read(mangaServiceProvider);
    final original = await _read(container);
    final source = UpdateSourceFixture(
      details: HttpSourceMangaDetails(
        url: original.url,
        name: 'New title',
        cover: 'new-cover',
        status: SourceMangaStatus.completed,
        description: 'New description',
        authors: [const SourceMangaAuthor(name: 'New author', url: 'https://example.com/authors/2')],
        tags: [const SourceMangaTag(type: SourceMangaTagType.other, name: 'New tag', url: 'https://example.com/tags/2')],
        languages: ['zxx'],
        chapters: [],
      ),
    );
    await container.read(chapterSyncWithSourceProvider(source, original)).sync();
    final fetched = await _read(container);
    expect(fetched.authors.single.url, 'https://example.com/authors/2');
    expect(fetched.tags.single.url, 'https://example.com/tags/2');
    await service.updateFavorite(original.id, !original.favorite);
    expect(await _read(container), fetched.copyWith(favorite: false));
  });

  test('New source records and index records without details use database defaults', () async {
    final container = await _seed(omitDetails: true);
    final database = container.read(databaseProvider);
    final original = await _read(container);
    _expectEmptyDetails(original);
    final service = container.read(mangaServiceProvider);
    final sourceManga = HttpSourceManga(url: 'new-url', name: 'New title', cover: 'new-cover');
    final id = await service.insertSourceManga(original.source, sourceManga);
    final inserted = await container.read(mangaRepositoryProvider).queryManga(id);
    _expectEmptyDetails(inserted);
    expect(inserted.favorite, isFalse);
    expect(inserted.auto, isFalse);
    expect(inserted.lastCheckAt, null);
    expect(await container.read(mangaRepositoryProvider).queryManga(original.id), original);
    expect(await database.select(database.mangaTable).get(), hasLength(2));
  });

  test('Concurrent first opens and a later reopen share one manga record', () async {
    final container = await _seed();
    final service = container.read(mangaServiceProvider);
    final database = container.read(databaseProvider);
    final source = (await _read(container)).source;
    final manga = HttpSourceManga(url: 'new-url', name: 'New title', cover: 'new-cover');

    final ids = await Future.wait([service.insertSourceManga(source, manga), service.insertSourceManga(source, manga)]);
    expect(ids.last, ids.first);
    final otherId = await service.insertSourceManga(source + 1, manga);
    expect(otherId, isNot(ids.first));
    expect(await service.insertSourceManga(source, manga), ids.first);
    await expectLater(database.into(database.mangaTable).insert(manga.toInsertable(source)), throwsA(isA<SqliteException>()));
    final rows = await (database.select(database.mangaTable)..where((row) => row.url.equals(manga.url))).get();
    expect(rows.map((row) => row.id), unorderedEquals([ids.first, otherId]));
  });

  test('Reopening a favorite search result after a detail URL change keeps its ID and chapters', () async {
    final container = await _seed();
    const title = '星海  纪事？';
    final entry = HttpSourceManga(url: 'search-url', name: '\n $title \t', cover: ' \t ');
    final source = UpdateSourceFixture(
      details: HttpSourceMangaDetails(
        url: 'detail-url',
        name: '\t$title\n',
        cover: '\n cover \t',
        chapters: [HttpSourceChapter(url: 'chapter-url', name: 'Chapter')],
      ),
    );
    final service = container.read(mangaServiceProvider);
    final repository = container.read(mangaRepositoryProvider);
    final updates = container.read(updateServiceProvider);
    final id = await service.insertSourceManga(source.id, entry);
    final inserted = await repository.queryManga(id);
    expect((inserted.title, inserted.cover), (title, ''));
    await service.updateFavorite(id, true);
    final first = await updates.updateManga(source, await repository.queryManga(id));
    expect(first.outcome, UpdateOutcome.updated);
    expect(first.mangaTitle, title);
    final chapters = await repository.watchChapters(id).first;
    expect(chapters.single.url, 'chapter-url');

    final reopenedId = await service.insertSourceManga(source.id, entry);
    expect(reopenedId, id);
    final reopened = await repository.queryManga(reopenedId);
    expect(reopened.title, title);
    expect(reopened.cover, 'cover');
    expect(reopened.favorite, isTrue);
    expect(reopened.toHttpSourceManga().url, entry.url);
    final second = await updates.updateManga(source, reopened);
    expect(second.outcome, UpdateOutcome.noUpdate);
    expect(await repository.watchChapters(reopenedId).first, chapters);
  });

  test('Source entries carrying details persist their metadata on insert and update', () async {
    final container = await _seed();
    final service = container.read(mangaServiceProvider);
    final repository = container.read(mangaRepositoryProvider);
    final original = await _read(container);
    for (final url in ['new-url', original.url]) {
      final SourceManga entry = HttpSourceMangaDetails(
        url: url,
        name: 'Source title',
        cover: 'source-cover',
        status: SourceMangaStatus.completed,
        description: 'Source synopsis',
        authors: [const SourceMangaAuthor(name: 'Source author')],
        tags: [],
        chapters: [],
      );
      final id = await service.insertSourceManga(original.source, entry);
      final saved = await repository.queryManga(id);
      expect((saved.title, saved.cover), ('Source title', 'source-cover'));
      expect(saved.status, SourceMangaStatus.completed);
      expect(saved.description, 'Source synopsis');
      expect(saved.authors, [const SourceMangaAuthor(name: 'Source author')]);
      expect(saved.tags, isEmpty);
      expect(saved.languages, url == original.url ? original.languages : <String>[]);
    }
  });

  test('Every status and tag type retain stable JSON codes in SQLite', () async {
    final container = await _seed();
    final database = container.read(databaseProvider);
    final original = await _read(container);
    final repository = container.read(mangaRepositoryProvider);
    final tags = [for (final type in SourceMangaTagType.values) SourceMangaTag(type: type, name: 'Shared tag')];
    for (final status in SourceMangaStatus.values) {
      final details = HttpSourceMangaDetails(
        url: original.url,
        name: original.title,
        cover: original.cover,
        status: status,
        tags: tags,
        chapters: [],
      );
      await repository.updateManga(details.toUpdatable(original.id));
      final manga = await _read(container);
      expect(manga.status, status);
      expect(manga.tags, tags);
      final row = await database.customSelect('SELECT status, tags FROM manga').getSingle();
      expect(row.read<String>('status'), status.toJson());
      expect(jsonDecode(row.read<String>('tags')), tags.map((tag) => tag.toJson()).toList());
    }
  });

  test('Invalid details cannot update an existing manga or insert a new one', () async {
    final container = await _seed();
    final original = await _read(container);
    final source = UpdateSourceFixture(
      details: HttpSourceMangaDetails(
        url: original.url,
        name: 'Invalid update',
        cover: 'new-cover',
        description: 'New description',
        languages: ['zh_hans'],
        chapters: [],
      ),
    );
    await expectLater(container.read(chapterSyncWithSourceProvider(source, original)).sync(), throwsFormatException);
    final repository = container.read(mangaRepositoryProvider);
    final update = MangaTableCompanion(id: Value(original.id), languages: const Value(['pt-br']));
    await expectLater(repository.updateManga(update), throwsFormatException);
    expect(await _read(container), original);

    final entry = HttpSourceMangaDetails(url: 'new-url', name: 'New title', cover: 'cover', languages: ['zh_hans'], chapters: []);
    final service = container.read(mangaServiceProvider);
    await expectLater(service.insertSourceManga(original.source, entry), throwsFormatException);
    final database = container.read(databaseProvider);
    expect(await database.select(database.mangaTable).get(), hasLength(1));
  });

  test('Mock parsing rejects unsupported tag types such as invalid_type', () {
    final json = _mangaJson();
    json['tags'] = [
      {'type': 'invalid_type', 'name': 'Adventure'},
    ];
    expect(() => MockManga.fromJson(json), throwsArgumentError);
  });

  for (final entry in [
    (column: 'status', value: 'invalid', matcher: throwsArgumentError),
    (column: 'authors', value: '{}', matcher: throwsA(isA<TypeError>())),
    (column: 'tags', value: '[{"type":"invalid_type","name":"Adventure"}]', matcher: throwsArgumentError),
    (column: 'languages', value: '["zh_hans"]', matcher: throwsFormatException),
  ]) {
    test('Malformed stored ${entry.column} reports an error instead of returning an empty value', () async {
      final container = await _seed();
      await container.read(databaseProvider).customStatement('UPDATE manga SET ${entry.column} = ?', [entry.value]);
      await expectLater(_read(container), entry.matcher);
    });
  }
}

const _detailFields = ['status', 'description', 'authors', 'tags', 'languages'];

const _source = {'name': 'Example Source', 'source': 'assets/sources/clean/sample.dart', 'enabled': true};

Map<String, dynamic> _mangaJson() {
  final mangas = jsonDecode(File('test/fixtures/example.json').readAsStringSync()) as List<dynamic>;
  return mangas.single as Map<String, dynamic>;
}

Future<ProviderContainer> _seed({bool omitDetails = false}) {
  final manga = _mangaJson();
  if (omitDetails) {
    for (final key in _detailFields) {
      manga.remove(key);
    }
  }
  _mockManga(manga);
  return _openLibrary();
}

Future<ProviderContainer> _openLibrary() async {
  final database = TsukuyomiDatabase.forTesting(NativeDatabase.memory());
  final container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(database)]);
  addTearDown(() async {
    container.dispose();
    await database.close();
  });
  await database.select(database.sourceTable).get();
  return container;
}

void _mockManga(Map<String, dynamic> manga) {
  const path = 'assets/sources/clean/sample.json';
  final source = {..._source, 'mangas': path};
  _mockIndex(
    [source],
    files: {
      path: jsonEncode([manga]),
    },
  );
}

void _mockIndex(List<dynamic>? index, {Map<String, String> files = const {}, bool includeExample = true}) {
  final assets = {
    if (index != null) 'assets/sources/index.json': jsonEncode(index),
    'assets/sources/clean/sample.dart': 'main() => null;',
    ...files,
  };
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  rootBundle.clear();
  messenger.setMockMessageHandler('flutter/assets', (message) async {
    final key = utf8.decode(message!.buffer.asUint8List(message.offsetInBytes, message.lengthInBytes));
    final content = assets[key];
    if (content != null) return ByteData.sublistView(Uint8List.fromList(utf8.encode(content)));
    if (includeExample && key.startsWith('assets/example/')) return ByteData.sublistView(await File(key).readAsBytes());
    return null;
  });
  addTearDown(() {
    rootBundle.clear();
    messenger.setMockMessageHandler('flutter/assets', null);
  });
}

Future<DatabaseManga> _read(ProviderContainer container) {
  final database = container.read(databaseProvider);
  return database.select(database.mangaTable).getSingle();
}

void _expectEmptyDetails(DatabaseManga manga) {
  expect(manga.status, SourceMangaStatus.unknown);
  expect(manga.description, isEmpty);
  expect(manga.authors, isEmpty);
  expect(manga.tags, isEmpty);
  expect(manga.languages, isEmpty);
}
