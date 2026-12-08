part of 'package:tsukuyomi_source/src/core/source_query.dart';

/// 网络漫画源查询数据
class HttpSourceQuery extends SourceQuery {
  HttpSourceQuery({
    super.page,
    required super.keyword,
    this.url,
    this.extra,
  }) : assert(url == null || url.trim().isNotEmpty);

  /// 当前页的查询地址
  final String? url;

  /// 当前页的附加数据
  final Object? extra;

  /// 下一页的查询数据
  HttpSourceQuery nextPage({String? url, Object? extra}) => HttpSourceQuery(page: page + 1, keyword: keyword, url: url, extra: extra);
}
