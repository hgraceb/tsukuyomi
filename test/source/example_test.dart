import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsukuyomi/constants/assets.dart';
import 'package:tsukuyomi/constants/mock.dart';
import 'package:tsukuyomi/source/source.dart';
import 'package:tsukuyomi_eval/tsukuyomi_eval.dart';
import 'package:tsukuyomi_source/tsukuyomi_source.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late IsolateDioHttpSource source;
  late HttpSourceManga manga;

  setUpAll(() async {
    final index = jsonDecode(await File(Assets.exampleIndex).readAsString()) as List<dynamic>;
    final entry = MockSource.fromJson(index.single);
    final script = await File(entry.source).readAsString();
    final delegate = await eval('$script\nmain() => TsukuyomiSource();', libraries: evalLibraries) as ObjInstance;
    SharedPreferences.setMockInitialValues({});
    source = IsolateDioHttpSource(delegate: delegate, preferences: await SharedPreferences.getInstance());

    final mangas = jsonDecode(await File(entry.mangas!).readAsString()) as List<dynamic>;
    final preset = MockManga.fromJson(mangas.single);
    manga = HttpSourceManga(url: preset.url, name: preset.title, cover: preset.cover);
  });

  test('The example search includes the preset manga and stops after three pages', () async {
    HttpSourceQuery? query = HttpSourceQuery(keyword: manga.name);
    for (final number in [1, 2, 3]) {
      expect(query?.page, number);
      final entries = await source.getMangaEntries(query!);
      expect(entries.mangas.map((item) => item.name), ['Example Manga Sea', 'Example Manga Mountain', 'Example Manga Forest']);
      expect(entries.mangas.first.url, manga.url);
      expect(entries.mangas.map((item) => item.cover), [
        manga.cover,
        'https://picsum.photos/id/564/800/1200',
        'https://picsum.photos/id/83/800/1200',
      ]);
      query = entries.nextQuery;
    }
    expect(query, isNull);
  });

  test('The example manga has one hundred chapters in latest-first order', () async {
    final chapters = (await source.getMangaDetails(manga)).chapters;
    expect(chapters, hasLength(100));
    expect(chapters.map((chapter) => chapter.url).toSet(), hasLength(100));
    expect((chapters.first.url, chapters.first.name), ('99,${manga.url}', 'Example Chapter 99'));
    expect((chapters.last.url, chapters.last.name), ('0,${manga.url}', 'Example Chapter 0'));
    expect(DateTime.tryParse(chapters.first.date), isNotNull);
    expect(chapters.every((chapter) => chapter.date == chapters.first.date && chapter.public), isTrue);
  });

  test('The example chapter uses the preset image IDs in order without the chapter number', () async {
    final details = await source.getMangaDetails(manga);
    final result = await source.getChapterImages(details.chapters.first);
    expect(result.images.map((image) => image.url), [for (final id in manga.url.split(',')) 'https://picsum.photos/id/$id/800/1200']);
  });
}
