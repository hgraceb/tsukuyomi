import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:tsukuyomi/constants/constants.dart';
import 'package:tsukuyomi/core/exception/tsukuyomi_exception.dart';
import 'package:tsukuyomi/pages/chapter/chapter_service.dart';
import 'package:tsukuyomi/pages/download/download_service.dart';
import 'package:tsukuyomi/pages/download/providers/download_path_provider.dart';
import 'package:tsukuyomi/pages/download/providers/downloaded_info_provider.dart';
import 'package:tsukuyomi/source/delegate/source_stub.dart';

import '../../../fixtures/download_fixtures.dart';
import '../../../fixtures/update_fixtures.dart';

void main() {
  group('Download directories', () {
    late ProviderContainer container;
    final source = NoInstalledSource(1);
    final manga = mangaFixture(1);
    final firstChapter = chaptersFixture(manga.id).first;

    setUp(() async {
      await useTemporaryDocumentsDirectory();
      container = ProviderContainer();
      addTearDown(container.dispose);
    });

    test('Reject an empty directory name before joining the parent path or adding the temporary prefix', () async {
      final service = container.read(downloadServiceProvider);
      final error = throwsA(isA<DownloadEmptyDirectoryName>());
      await expectLater(service.getMangaDir(source, manga.copyWith(title: ' \t')), error);
      await expectLater(service.getTempChapterDir(source, manga, firstChapter.copyWith(title: '\x7f')), error);
    });

    test('Resolve the temporary chapter path under the shortened manga directory', () async {
      final longTitle = manga.copyWith(title: 'A${'字' * 96}XYZ');
      final temp = await container.read(downloadChapterTempPathProvider(source, longTitle, firstChapter).future);
      final name = p.basename(temp.parent.path);
      expect(name, 'A${'字' * 74}...b199c447493c');
      expect(utf8.encode(name).length, 238);
      expect(p.basename(temp.path), '${App.prefixTemp}${firstChapter.title}');
    });

    test('Scan downloaded chapters and read pages in order from long Windows paths', () async {
      final longManga = manga.copyWith(title: 'm' * 240);
      final service = container.read(downloadServiceProvider);
      final chapterDir = await service.getChapterDir(source, longManga, firstChapter);
      expect(chapterDir.parent.path.length, greaterThanOrEqualTo(260));
      await chapterDir.create(recursive: true);
      final second = await File(p.join(chapterDir.path, '002.jpg')).writeAsBytes([2]);
      final first = await File(p.join(chapterDir.path, '001.jpg')).writeAsBytes([1]);

      final chapters = await container.read(downloadedByMangaProvider(source, longManga).future);
      expect(chapters, {p.basename(chapterDir.path)});
      final images = await container.read(chapterImagesProvider(source, longManga, firstChapter).future);
      expect(images.map((image) => image.url), [first.path, second.path]);
      expect(await File(images.first.url).readAsBytes(), [1]);
    }, skip: !Platform.isWindows);

    test('Download, rescan and read a shortened chapter offline under a sanitized source directory', () async {
      final source = _TestSource();
      final chapter = firstChapter.copyWith(title: '話' * 81);
      final service = container.read(downloadServiceProvider);
      final mangaDir = await service.getMangaDir(source, manga);
      expect(p.basename(mangaDir.parent.path), 'Test꞉Source');
      final chapterDir = await service.getChapterDir(source, manga, chapter);
      final chapterName = p.basename(chapterDir.path);
      expect(utf8.encode(chapterName).length, 240);
      final temp = await service.getTempChapterDir(source, manga, chapter);
      expect(p.basename(temp.path), '${App.prefixTemp}$chapterName');
      expect(utf8.encode(p.basename(temp.path)).length, 248);
      await temp.create(recursive: true);
      await File(p.join(temp.path, '001.jpg')).writeAsBytes([1, 2, 3]);
      await File(p.join(temp.path, '003.jpg')).writeAsBytes([3]);
      await File(p.join(temp.path, '002.webp')).writeAsBytes([2]);
      expect((await service.getTempChapterDir(source, manga, chapter)).path, temp.path);

      final downloaded = downloadedChaptersProvider(mangaDir.path);
      final subscription = container.listen(downloaded, (_, _) {});
      final beforeDownload = subscription.read();
      await temp.rename(chapterDir.path);
      await service.refreshDownloadedByChapter(source, manga, chapter);
      expect(beforeDownload, isEmpty);
      expect(subscription.read(), {chapterName});
      container.invalidate(downloaded);
      expect(subscription.read(), {chapterName});
      final images = await container.read(chapterImagesProvider(source, manga, chapter).future);
      expect(images.map((image) => p.basename(image.url)), ['001.jpg', '002.webp', '003.jpg']);
      expect(await File(images.first.url).readAsBytes(), [1, 2, 3]);

      final beforeRemoval = subscription.read();
      await chapterDir.delete(recursive: true);
      await service.refreshDownloadedByChapter(source, manga, chapter);
      expect(beforeRemoval, {chapterName});
      expect(subscription.read(), isEmpty);
    });
  });
}

class _TestSource extends NoInstalledSource {
  _TestSource() : super(1);

  @override
  String get name => 'Test:Source';
}
