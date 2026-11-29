import 'dart:async';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:tsukuyomi/pages/download/download_service.dart';
import 'package:tsukuyomi/pages/download/extensions/download_naming.dart';
import 'package:tsukuyomi/pages/manga/manga_service.dart';
import 'package:tsukuyomi/pages/source/source_service.dart';
import 'package:tsukuyomi/providers/update/update_report_store.dart';
import 'package:tsukuyomi/providers/update/update_state.dart';

part 'update_progress_provider.freezed.dart';
part 'update_progress_provider.g.dart';

/// 当前报告内的轻量进度结果，不持有章节列表或数据订阅
class UpdateProgressCache {
  UpdateProgressCache(this.sessionId, {this.onErrorChanged});

  final String? sessionId;

  final void Function()? onErrorChanged;

  final _items = <int, UpdateProgress>{};

  Set<int> _mangaIds = {};

  /// 重新读取时保留已确认的计数，读取失败仍需更新错误反馈
  UpdateProgress update(int mangaId, UpdateProgress progress) {
    final previous = _items[mangaId];
    final snapshot = previous != null && previous.hasValue ? previous : progress;
    final value = progress.hasValue ? progress : snapshot.copyWith(hasError: previous?.hasError == true || progress.hasError);
    if (_mangaIds.contains(mangaId) && (value.hasValue || value.hasError)) {
      _items[mangaId] = value;
      if ((previous?.hasError ?? false) != value.hasError) onErrorChanged?.call();
    }
    return value;
  }

  /// 优先显示原有失败结果，其次显示进度读取警告
  UpdateOutcome outcomeFor(UpdateReportItem item) {
    if (item.outcome.isFailure || !item.outcome.canReadProgress) return item.outcome;
    return _items[item.mangaId]?.hasError == true ? UpdateOutcome.progressError : item.outcome;
  }

  /// 按完整报告清理已移除条目，筛选和排序不影响保留范围
  void retain(UpdateReport? report) {
    _mangaIds = report != null && report.sessionId == sessionId ? report.items.map((item) => item.mangaId).toSet() : {};
    _items.removeWhere((mangaId, _) => !_mangaIds.contains(mangaId));
  }

  void clear() {
    _items.clear();
    _mangaIds.clear();
  }
}

/// 由更新页持有当前轮次的结果，旧轮次只能写入自己的实例
@riverpod
UpdateProgressCache updateProgressCache(UpdateProgressCacheRef ref, String? sessionId) {
  var active = true;
  final cache = UpdateProgressCache(sessionId, onErrorChanged: () => scheduleMicrotask(() => active ? ref.notifyListeners() : null));
  ref.listen(updateReportStoreProvider, (_, report) => cache.retain(report), fireImmediately: true);
  ref.onDispose(() {
    active = false;
    cache.clear();
  });
  return cache;
}

/// 行在屏幕内时监听数据，离屏后只在报告中保留最后一次统计结果
@riverpod
UpdateProgress updateProgress(UpdateProgressRef ref, UpdateProgressCache cache, int mangaId) {
  final chapters = ref.watch(chaptersStreamByMangaProvider(mangaId));
  final downloaded = ref.watch(updateDownloadedChaptersProvider(mangaId));
  final chapterList = chapters.unwrapPrevious().valueOrNull;
  final directoryNames = downloaded.unwrapPrevious().valueOrNull;
  final publicChapters = chapterList?.where((chapter) => chapter.public);
  final publicNames = publicChapters?.map((chapter) => chapter.title.toDownloadDirectoryName);
  final completed = directoryNames == null ? null : publicNames?.where(directoryNames.contains).length;
  final hasError = chapters.hasError || downloaded.hasError;
  final progress = UpdateProgress(downloaded: completed, public: publicChapters?.length, total: chapterList?.length, hasError: hasError);
  return cache.update(mangaId, progress);
}

/// 按漫画 id 监听本地已下载章节
@riverpod
Future<Set<String>> updateDownloadedChapters(UpdateDownloadedChaptersRef ref, int mangaId) async {
  final link = ref.keepAlive();
  try {
    final manga = await ref.watch(mangaStreamByIdProvider(mangaId).future);
    final source = await ref.watch(sourceByIdProvider(manga.source).future);
    return await ref.watch(downloadedByMangaProvider(source, manga).future);
  } finally {
    link.close();
  }
}

@freezed
class UpdateProgress with _$UpdateProgress {
  const UpdateProgress._();

  const factory UpdateProgress({
    /// 已下载章节数
    @Default(null) int? downloaded,

    /// 公开章节总数
    @Default(null) int? public,

    /// 全部章节总数
    @Default(null) int? total,

    /// 进度读取失败
    @Default(false) bool hasError,
  }) = _UpdateProgress;

  bool get hasValue => downloaded != null && public != null && total != null;
}
