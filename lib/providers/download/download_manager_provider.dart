import 'dart:async';
import 'dart:developer';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:path/path.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:tsukuyomi/constants/constants.dart';
import 'package:tsukuyomi/core/core.dart';
import 'package:tsukuyomi/database/database.dart';
import 'package:tsukuyomi/extension/extension.dart';
import 'package:tsukuyomi/pages/chapter/chapter_service.dart';
import 'package:tsukuyomi/pages/download/download_service.dart';
import 'package:tsukuyomi/pages/download/extensions/download_naming.dart';
import 'package:tsukuyomi/pages/source/source_service.dart';
import 'package:tsukuyomi_source/tsukuyomi_source.dart';

part 'download_manager_provider.g.dart';

@Riverpod(keepAlive: true)
class DownloadQueue extends _$DownloadQueue {
  @override
  List<DownloadTask> build() {
    ref.onDispose(() {
      for (final task in state) {
        task.cancel();
      }
    });
    return [];
  }

  void addTask(DownloadTask downloadTask) {
    state = [...state, downloadTask];
  }

  bool remove(DownloadTask downloadTask) {
    final tasks = [...state];
    final removed = tasks.remove(downloadTask);
    if (removed) state = tasks;
    return removed;
  }
}

class DownloadTask {
  DownloadTask({required this.ref, required this.source, required this.manga, required this.chapter, required this.download});

  final DownloadManagerRef ref;

  final DioHttpSource source;

  final DatabaseManga manga;

  final DatabaseChapter chapter;

  DatabaseDownload download;

  bool _canceled = false;

  /// 保存漫画章节图片
  Future<void> _saveImageFile(HttpSourceImage image, Directory dir, String name) async {
    final fileFromCache = await source.getImageCacheManager(image)?.getFileFromCache(image.url);
    final cachedImage = fileFromCache?.file;
    final String path;
    final File temp;
    if (cachedImage != null && await cachedImage.length() > 0) {
      path = join(dir.path, '$name${extension(cachedImage.path)}');
      temp = await cachedImage.copy('$path${App.suffixTemp}');
    } else {
      final bytes = await source.getImageBytes(image);
      if (bytes.data.isEmpty) throw TsukuyomiDownloadException.emptyImageData(chapter.title, name);
      final repaint = await source.getRepaintBytes(bytes);
      if (repaint.data.isEmpty) throw TsukuyomiDownloadException.emptyImageData(chapter.title, name);
      path = join(dir.path, '$name.${repaint.type}');
      temp = await File('$path${App.suffixTemp}').writeAsBytes(repaint.data, flush: true);
    }
    await temp.rename(path);
  }

  /// 获取漫画章节图片列表
  Future<List<HttpSourceImage>> _getChapterImages() async {
    // 检查任务是否已经取消
    if (_canceled) throw const TsukuyomiDownloadException.canceled();
    // 获取章节图片列表数据
    final images = await ref.read(chapterImagesProvider(source, manga, chapter).future);
    // 转换图片的类型并返回
    return images.cast<HttpSourceImage>();
  }

  /// 更新下载信息
  Future<void> _updateDownload(DatabaseDownload download, {bool check = true}) async {
    // 检查任务是否已取消
    if (check && _canceled) throw const TsukuyomiDownloadException.canceled();
    // 更新数据库下载信息
    final updated = await ref.read(downloadServiceProvider).updateDownload(this.download = download);
    // 检查数据库更新结果
    if (check && !updated) throw const TsukuyomiDownloadException.databaseError('UPDATE');
  }

  /// 枚举章节临时目录中的文件
  Stream<File> _listPageFiles(Directory temp) async* {
    var directory = temp;
    if (Platform.isWindows) {
      // Windows 枚举长目录需要显式使用扩展路径
      const prefix = r'\\?\';
      final path = normalize(temp.absolute.path);
      if (!path.startsWith(prefix) && !path.startsWith(r'\\.\')) {
        final extendedPath = path.startsWith(r'\\') ? path.replaceFirst(r'\\', r'\\?\UNC\') : '$prefix$path';
        directory = Directory(extendedPath);
      }
    }
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is File) yield entity;
    }
  }

  /// 检查已保存的连续页数
  Future<int?> _savedPageCount(Directory temp, List<String> names) async {
    final saved = <String>[];
    await for (final file in _listPageFiles(temp)) {
      if (file.downloadPageName case final name?) {
        saved.add(name);
      } else if (file.path.endsWith(App.suffixTemp)) {
        await file.delete();
      }
    }
    saved.sort();
    return listEquals(saved, names.take(saved.length).toList()) ? saved.length : null;
  }

  /// 准备章节临时目录并返回已保存的页数
  Future<int> _prepareChapterDir(Directory temp, List<String> names) async {
    // 检查章节临时目录是否存在
    final exists = await temp.exists();
    // 总页数一致时核对已保存的页码
    final saved = exists && names.length == download.total ? await _savedPageCount(temp, names) : null;
    // 检查任务是否已经取消
    if (_canceled) throw const TsukuyomiDownloadException.canceled();
    // 页码连续时返回可复用的页数
    if (saved != null) return saved;
    // 总页数变化或已保存的页码异常时清空临时目录
    if (exists) await temp.delete(recursive: true);
    // 创建章节临时目录
    await temp.create(recursive: true);
    // 从第一页开始下载
    return 0;
  }

  /// 下载章节图片
  Future<void> _downloadChapter(DownloadService downloadService) async {
    final dir = await downloadService.getChapterDir(source, manga, chapter);
    // 已存在则跳过下载
    if (dir.existsSync()) return;
    // 获取章节图片列表
    final images = await _getChapterImages();
    // 如果章节图片列表获取失败
    if (images.isEmpty) throw TsukuyomiDownloadException.emptyImageList(chapter.title);
    // 获取临时下载文件夹
    final temp = await downloadService.getTempChapterDir(source, manga, chapter);
    // 调整图片文件名宽度
    final width = (images.length + 1).toString().length;
    // 不包含文件后缀的本地图片文件名，如：001
    final names = [for (var page = 1; page <= images.length; page++) '$page'.padLeft(width, '0')];
    // 获取已保存的连续页数
    final progress = await _prepareChapterDir(temp, names);
    // 页数或进度变化时更新下载记录
    if (images.length != download.total || progress != download.progress) {
      await _updateDownload(download.copyWith(progress: progress, total: images.length));
    }
    // 从下一页继续下载
    for (var index = progress; index < images.length; index++) {
      // 请求图片数据并保存到本地
      await _saveImageFile(images[index], temp, names[index]);
      // 更新章节下载进度
      await _updateDownload(download.copyWith(progress: index + 1));
    }
    // 按可续传页数更新进度
    download = download.copyWith(progress: await _savedPageCount(temp, names) ?? 0);
    // 检查章节图片是否齐全
    if (download.progress != images.length) throw TsukuyomiDownloadException.invalidPageNumbers(chapter.title);
    // 检查任务是否已经取消
    if (_canceled) throw const TsukuyomiDownloadException.canceled();
    // 将临时目录改名为正式章节目录
    await temp.rename(dir.path);
  }

  /// 开始下载任务
  void start(VoidCallback callback) async {
    // TODO 设置最小要求的磁盘空间大小，如：200MB
    try {
      // 更新章节下载信息
      await _updateDownload(download.copyWith(error: null));
      // 获取下载服务
      final downloadService = ref.read(downloadServiceProvider);
      // 下载章节图片
      await _downloadChapter(downloadService);
      // 更新已下载章节信息
      await downloadService.refreshDownloadedByChapter(source, manga, chapter);
      // 删除已完成的下载任务
      await downloadService.deleteDownload(download);
    } catch (error, stackTrace) {
      // TODO 重试处理
      try {
        // 更新章节下载状态
        await _updateDownload(
          download.copyWith(
            // TODO 优化错误信息获取、处理错误信息中包含特殊链接需要解码的情况
            error: error.toString(),
          ),
          check: false,
        );
      } catch (e, s) {
        // 章节状态更新出错 TODO 致命错误，永久减少一次并发下载次数
        log('Download fatal error', error: e, stackTrace: s);
        return;
      }
      // TODO 错误处理、以漫画源为维度进行指数退避延迟，避免同一漫画源连续多次请求下载失败
      log('Download error', error: error, stackTrace: stackTrace);
    }
    // 下载结束（成功或者失败）
    callback();
  }

  /// 取消下载任务 TODO 删除临时文件夹
  Future<void> cancel() async {
    if (_canceled) return;
    _canceled = true;
  }
}

class DownloadManager {
  DownloadManager._({required this.ref}) {
    _queue = ref.read(downloadQueueProvider);
    ref.listen(downloadQueueProvider, (previous, next) => _queue = next);
  }

  final DownloadManagerRef ref;

  /// 当前添加中的下载队列总数
  int _downloads = 0;

  /// 当前是否处于暂停下载状态
  bool _paused = false;

  /// 最大并发下载章节数，默认同一个漫画源只能并发下载一个章节
  final int _maxConcurrent = 3;

  /// 当前正在下载的章节队列
  late List<DownloadTask> _queue;

  /// 添加下载任务
  void _startTask(DownloadTask task) {
    // 将下载任务添加到队列中
    ref.read(downloadQueueProvider.notifier).addTask(task);
    // 开始下载
    task.start(() {
      ref.read(downloadQueueProvider.notifier).remove(task);
      next();
    });
  }

  /// 添加下载队列
  Future<void> _startDownloads() async {
    // 并发下载数已达上限
    if (_queue.length >= _maxConcurrent) return;
    // 避免重复添加下载任务
    if (_downloads++ != 0) return;
    // 筛选下载数据
    for (final entry in await ref.read(downloadServiceProvider).queryDownloadsPartitionBySource(_maxConcurrent)) {
      // 重新判断并发下载数
      if (_queue.length >= _maxConcurrent) break;
      // 如果漫画源已有下载任务在队列中
      if (_queue.any((task) => task.source.id == entry.download.source)) continue;
      // 获取漫画源
      final source = await ref.read(sourceByIdProvider(entry.download.source).future);
      // 如果不是在线漫画源 TODO 处理其他漫画源，如：_StubSource
      if (source is! DioHttpSource) continue;
      // 创建新的下载任务并将自动开始下载
      _startTask(DownloadTask(ref: ref, source: source, manga: entry.manga, chapter: entry.chapter, download: entry.download));
    }
    // 如果有其他下载队列请求被跳过则重新添加一次
    if (_downloads-- != 1) {
      _downloads = 0;
      await _startDownloads();
    }
  }

  /// 取消单个下载任务
  Future<void> remove(DatabaseDownload download) async {
    for (final task in _queue) {
      if (task.download.chapter == download.chapter) {
        unawaited(task.cancel());
      }
    }
  }

  /// 继续下载
  Future<void> next() async {
    if (_paused) return;
    await start();
  }

  /// 开始下载 TODO 优化代码逻辑
  Future<void> start() async {
    // 取消当前暂停状态
    _paused = false;
    await _startDownloads();
  }

  Future<void> stop() async {
    // TODO 暂停所有下载任务
  }
}

@Riverpod(keepAlive: true)
DownloadManager downloadManager(DownloadManagerRef ref) {
  return DownloadManager._(ref: ref);
}
