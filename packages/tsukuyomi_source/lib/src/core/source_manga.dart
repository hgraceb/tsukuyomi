part of 'source_manga_details.dart';

/// 漫画源漫画数据
sealed class SourceManga {
  SourceManga({
    required this.url,
    required String name,
    required String cover,
  }) : assert(name.trim().isNotEmpty),
       name = name.trim(),
       cover = cover.trim();

  /// 漫画地址
  final String url;

  /// 漫画名称
  final String name;

  /// 漫画封面
  final String cover;
}
