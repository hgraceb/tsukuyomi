import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsukuyomi/widgets/image/cover_image_provider.dart';
import 'package:tsukuyomi/widgets/image/manga_cover_image.dart';

Iterable<CoverImageProvider> coverImages(WidgetTester tester) {
  final images = find.descendant(of: find.byType(MangaCoverImage), matching: find.byType(Image));
  return tester.widgetList<Image>(images).map((image) => image.image as CoverImageProvider);
}

Iterable<CachedNetworkImageProvider> coverProviders(WidgetTester tester) {
  return coverImages(tester).map((image) => image.imageProvider);
}

/// 离线模拟封面加载并记录请求地址
List<String> mockCoverRequests({Stream<FileResponse>? response, Future<void> Function(String)? onRemove}) {
  final previous = CachedNetworkImageProvider.defaultCacheManager;
  final cache = CoverCache(response: response, onRemove: onRemove);
  CachedNetworkImageProvider.defaultCacheManager = cache;
  addTearDown(() => CachedNetworkImageProvider.defaultCacheManager = previous);
  return cache.requests;
}

class CoverCache extends Fake implements BaseCacheManager {
  CoverCache({this.response, this.onRemove});

  final Stream<FileResponse>? response;
  final Future<void> Function(String)? onRemove;
  final requests = <String>[];

  @override
  Future<void> removeFile(String key) async => onRemove?.call(key);

  @override
  Stream<FileResponse> getFileStream(String url, {String? key, Map<String, String>? headers, bool withProgress = false}) {
    requests.add(url);
    return response ?? Stream.error(StateError('Cover unavailable'));
  }
}
