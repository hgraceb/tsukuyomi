import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';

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
