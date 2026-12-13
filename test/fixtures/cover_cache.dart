import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsukuyomi/widgets/image/manga_cover_image.dart';

Iterable<ResizeImage> coverImages(WidgetTester tester) {
  final images = find.descendant(of: find.byType(MangaCoverImage), matching: find.byType(Image));
  return tester.widgetList<Image>(images).map((image) => image.image as ResizeImage);
}

Iterable<CachedNetworkImageProvider> coverProviders(WidgetTester tester) {
  return coverImages(tester).map((image) => image.imageProvider as CachedNetworkImageProvider);
}

/// 离线模拟封面加载并记录请求地址
List<String> mockCoverRequests({Stream<FileResponse>? response}) {
  final previous = CachedNetworkImageProvider.defaultCacheManager;
  final cache = _CoverCache(response);
  CachedNetworkImageProvider.defaultCacheManager = cache;
  addTearDown(() => CachedNetworkImageProvider.defaultCacheManager = previous);
  return cache.requests;
}

class _CoverCache extends Fake implements BaseCacheManager {
  _CoverCache(this.response);

  final Stream<FileResponse>? response;
  final requests = <String>[];

  @override
  Stream<FileResponse> getFileStream(String url, {String? key, Map<String, String>? headers, bool withProgress = false}) {
    requests.add(url);
    return response ?? Stream.error(StateError('Cover unavailable'));
  }
}
