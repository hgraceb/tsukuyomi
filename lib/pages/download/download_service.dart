import 'dart:io';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:tsukuyomi/database/database.dart';
import 'package:tsukuyomi/pages/chapter/chapter_repository.dart';
import 'package:tsukuyomi/pages/download/download_repository.dart';
import 'package:tsukuyomi/pages/download/providers/download_path_provider.dart';
import 'package:tsukuyomi/providers/providers.dart';
import 'package:tsukuyomi_source/tsukuyomi_source.dart';

import 'providers/downloaded_info_provider.dart';

part 'download_service.freezed.dart';
part 'download_service.g.dart';

class DownloadService {
  DownloadService._({required this.ref});

  final DownloadServiceRef ref;

  /// 获取漫画下载文件夹路径
  Future<Directory> getMangaDir(Source source, DatabaseManga manga) {
    return ref.read(downloadMangaPathProvider(source, manga).future);
  }

  /// 获取章节下载文件夹路径
  Future<Directory> getChapterDir(Source source, DatabaseManga manga, DatabaseChapter chapter) {
    return ref.read(downloadChapterPathProvider(source, manga, chapter).future);
  }

  /// 获取章节临时文件夹路径
  Future<Directory> getTempChapterDir(Source source, DatabaseManga manga, DatabaseChapter chapter) {
    return ref.read(downloadChapterTempPathProvider(source, manga, chapter).future);
  }

  /// 更新章节下载数据
  Future<bool> updateDownload(DatabaseDownload download) async {
    return ref.read(downloadRepositoryProvider).updateDownload(download);
  }

  /// 重试单个失败任务
  Future<void> retryDownload(DatabaseDownload download) async {
    await ref.read(downloadRepositoryProvider).clearDownloadError(download);
    await ref.read(downloadManagerProvider).next();
  }

  /// 重试全部失败任务
  Future<void> retryFailedDownloads() async {
    final manager = ref.read(downloadManagerProvider);
    final count = await ref.read(downloadRepositoryProvider).clearDownloadErrors();
    if (count > 0) await manager.next();
  }

  /// 删除章节下载数据
  Future<int> deleteDownload(DatabaseDownload download) async {
    await ref.read(downloadManagerProvider).remove(download);
    return ref.read(downloadRepositoryProvider).deleteDownload(download);
  }

  /// 插入章节下载数据
  Future<void> insertDownload(int source, DatabaseChapter chapter) async {
    await ref.read(downloadRepositoryProvider).insertDownload(chapter.toDownloadable(source));
    await ref.read(downloadManagerProvider).next();
  }

  /// 将未下载的公开章节加入下载队列
  Future<DownloadEnqueueResult> enqueueAutoDownloads(Source source, DatabaseManga manga) async {
    if (!manga.favorite || !manga.auto) return const DownloadEnqueueResult();
    final keepAlive = ref.keepAlive();
    try {
      final chapterRepository = ref.read(chapterRepositoryProvider);
      final downloadRepository = ref.read(downloadRepositoryProvider);
      final chapters = await chapterRepository.queryChaptersByMangaId(manga.id);
      final downloads = await downloadRepository.queryDownloadsByManga(manga.id);
      final downloadsByChapter = {for (final download in downloads) download.chapter: download};
      final counts = <DownloadEnqueue, int>{};
      final failedChapters = <String, String>{};
      for (final chapter in chapters..sort((a, b) => a.id.compareTo(b.id))) {
        try {
          final download = downloadsByChapter[chapter.id];
          final directory = chapter.public ? await getChapterDir(source, manga, chapter) : null;
          final DownloadEnqueue outcome;
          if (directory == null) {
            outcome = DownloadEnqueue.skippedUnavailable;
          } else if (await directory.exists()) {
            outcome = DownloadEnqueue.skippedDownloaded;
          } else if (download == null) {
            final inserted = await downloadRepository.insertDownload(chapter.toDownloadable(source.id));
            outcome = inserted ? DownloadEnqueue.enqueued : DownloadEnqueue.skippedQueued;
          } else if (download.error == null) {
            outcome = DownloadEnqueue.skippedQueued;
          } else if (await downloadRepository.clearDownloadError(download)) {
            outcome = DownloadEnqueue.enqueued;
          } else if (await downloadRepository.hasDownload(download)) {
            outcome = DownloadEnqueue.skippedQueued;
          } else if (await directory.exists()) {
            outcome = DownloadEnqueue.skippedDownloaded;
          } else {
            throw StateError('Download no longer exists: ${chapter.url}');
          }
          counts[outcome] = (counts[outcome] ?? 0) + 1;
        } catch (error) {
          failedChapters[chapter.url] = error.toString();
        }
      }
      return DownloadEnqueueResult(
        enqueuedCount: counts[DownloadEnqueue.enqueued] ?? 0,
        skippedDownloaded: counts[DownloadEnqueue.skippedDownloaded] ?? 0,
        skippedQueued: counts[DownloadEnqueue.skippedQueued] ?? 0,
        skippedUnavailable: counts[DownloadEnqueue.skippedUnavailable] ?? 0,
        failedChapters: failedChapters,
      );
    } finally {
      keepAlive.close();
    }
  }

  /// 更新漫画下载状态
  Future<void> refreshDownloadedByManga(Source source, DatabaseManga manga) async {
    final chaptersDirectory = await getMangaDir(source, manga);
    ref.invalidate(downloadedChaptersProvider(chaptersDirectory.path));
  }

  /// 更新章节下载状态
  Future<void> refreshDownloadedByChapter(Source source, DatabaseManga manga, DatabaseChapter chapter) async {
    final chaptersDirectory = await getMangaDir(source, manga);
    final imagesDirectory = await getChapterDir(source, manga, chapter);
    ref.read(downloadedChaptersProvider(chaptersDirectory.path).notifier).update(chapter.title);
    ref.invalidate(downloadedImagesProvider(imagesDirectory.path));
  }

  /// 根据漫画源进行分区并查询每个分区内优先级最高的章节下载数据
  Future<List<DownloadWithExtra>> queryDownloadsPartitionBySource(int limit) {
    final downloadRepository = ref.read(downloadRepositoryProvider);
    return downloadRepository.queryDownloadsPartitionBySource(limit);
  }
}

@riverpod
DownloadService downloadService(DownloadServiceRef ref) {
  return DownloadService._(ref: ref);
}

@riverpod
Stream<List<DownloadWithExtra>> downloadsStream(DownloadsStreamRef ref) {
  return ref.read(downloadRepositoryProvider).watchDownloads();
}

@riverpod
Stream<List<DatabaseDownload>> downloadsStreamByManga(DownloadsStreamByMangaRef ref, int mangaId) {
  return ref.read(downloadRepositoryProvider).watchDownloadsByManga(mangaId);
}

@riverpod
Future<List<DownloadTask>> downloadingByManga(DownloadingByMangaRef ref, int mangaId) async {
  return ref.watch(downloadQueueProvider).where((it) => it.manga.id == mangaId).toList(growable: false);
}

@riverpod
Future<Set<String>> downloadedByManga(DownloadedByMangaRef ref, Source source, DatabaseManga manga) async {
  final link = ref.keepAlive();
  try {
    // 漫画下载路径
    final directory = await ref.watch(downloadMangaPathProvider(source, manga).future);
    // 监听下载漫画
    return ref.watch(downloadedChaptersProvider(directory.path));
  } finally {
    link.close();
  }
}

@riverpod
Future<List<LocalSourceImage>> downloadedByChapter(
  DownloadedByChapterRef ref,
  Source source,
  DatabaseManga manga,
  DatabaseChapter chapter,
) async {
  final link = ref.keepAlive();
  try {
    // 章节下载路径
    final directory = await ref.watch(downloadChapterPathProvider(source, manga, chapter).future);
    // 监听下载章节
    return ref.watch(downloadedImagesProvider(directory.path));
  } finally {
    link.close();
  }
}

enum DownloadEnqueue {
  enqueued,
  skippedDownloaded,
  skippedQueued,
  skippedUnavailable,
}

@freezed
class DownloadEnqueueResult with _$DownloadEnqueueResult {
  const factory DownloadEnqueueResult({
    @Default(0) int enqueuedCount,
    @Default(0) int skippedDownloaded,
    @Default(0) int skippedQueued,
    @Default(0) int skippedUnavailable,
    @Default({}) Map<String, String> failedChapters,
  }) = _DownloadEnqueueResult;
}
