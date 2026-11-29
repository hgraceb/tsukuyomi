import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart'; // ignore: depend_on_referenced_packages
import 'package:tsukuyomi/constants/constants.dart';
import 'package:tsukuyomi/pages/chapter/chapter_service.dart';
import 'package:tsukuyomi/pages/download/download_directory.dart';
import 'package:tsukuyomi/pages/download/download_service.dart';
import 'package:tsukuyomi/pages/download/providers/downloaded_info_provider.dart';
import 'package:tsukuyomi/source/delegate/source_stub.dart';

import '../../fixtures/update_fixtures.dart';

void main() {
  final title = 'A${'字' * 96}XYZ';
  final name = 'A${'字' * 74}...b199c447493c';

  test('Keep titles through 240 UTF-8 bytes and hash the full title above the limit', () {
    final ascii = 'a' * 240;
    final emoji = '📖' * 60;
    expect(downloadDirectoryName(ascii), ascii);
    expect(downloadDirectoryName(emoji), emoji);
    expect(downloadDirectoryName('${ascii}a'), startsWith('${'a' * 225}...'));
    expect(utf8.encode(downloadDirectoryName('${ascii}a')).length, 240);
    expect(downloadDirectoryName('${ascii}b'), isNot(downloadDirectoryName('${ascii}a')));
    expect(downloadDirectoryName('$emoji📖'), startsWith('${'📖' * 56}...'));
    expect(downloadDirectoryName(title), name);
    expect(utf8.encode(name).length, 238);
  });

  group('Download directories', () {
    late ProviderContainer container;
    final source = NoInstalledSource(1);
    final manga = mangaFixture(1);
    final firstChapter = chaptersFixture(manga.id).first;

    setUp(() async {
      final documents = await Directory.systemTemp.createTemp('tsukuyomi-download-');
      final paths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _DownloadPaths(documents.path);
      container = ProviderContainer();
      addTearDown(() async {
        container.dispose();
        PathProviderPlatform.instance = paths;
        await documents.delete(recursive: true);
      });
    });

    test('Resolve the temporary chapter path under the shortened manga directory', () async {
      final service = container.read(downloadServiceProvider);
      final temp = await service.getTempChapterDir(source, manga.copyWith(title: title), firstChapter);
      expect(p.basename(temp.parent.path), name);
      expect(p.basename(temp.path), '${App.prefixTemp}${firstChapter.title}');
    });

    test('Download, rename, rescan and read a shortened chapter directory offline', () async {
      final chapter = firstChapter.copyWith(title: '話' * 81);
      final service = container.read(downloadServiceProvider);
      final mangaDir = await service.getMangaDir(source, manga);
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

class _DownloadPaths extends PathProviderPlatform {
  _DownloadPaths(this.path);

  final String path;

  @override
  Future<String> getApplicationDocumentsPath() async => path;
}
