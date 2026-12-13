import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:tsukuyomi/extension/extension.dart';
import 'package:tsukuyomi/l10n/l10n.dart';

import 'image_placeholder.dart';
import 'manga_cover.dart';

/// 漫画封面图片
class MangaCoverImage extends StatefulWidget {
  const MangaCoverImage({super.key, required this.cover, required this.url});

  /// 封面地址
  final String cover;

  /// 作品地址
  final String url;

  @override
  State<MangaCoverImage> createState() => _MangaCoverImageState();
}

class _MangaCoverImageState extends State<MangaCoverImage> {
  // 重试时重建图片，保留占位图标的动画进度
  Key _placeholderKey = GlobalKey();

  Key? _imageKey;

  void _retry() => setState(() => _imageKey = UniqueKey());

  Widget _buildRetryButton(BuildContext context) {
    final l10n = TsukuyomiLocalizations.of(context)!;
    return IconButton(
      tooltip: l10n.retry,
      icon: ImagePlaceholder(key: _placeholderKey, failed: true),
      onPressed: _retry,
    );
  }

  @override
  void didUpdateWidget(MangaCoverImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cover != widget.cover) _placeholderKey = GlobalKey();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.cover.isEmpty) return Center(child: Icon(Icons.image_outlined, color: Theme.of(context).colorScheme.onSurfaceVariant));
    return CachedNetworkImage(
      key: _imageKey,
      imageUrl: widget.cover,
      httpHeaders: {if (widget.url.httpOrigin case final origin?) 'Referer': origin},
      memCacheWidth: (kDefaultMaxCoverWidth * MediaQuery.devicePixelRatioOf(context)).round(),
      fit: BoxFit.cover,
      fadeOutDuration: Duration.zero,
      placeholder: (_, _) => Center(child: ImagePlaceholder(key: _placeholderKey)),
      errorWidget: (context, _, _) => Center(child: _buildRetryButton(context)),
    );
  }
}
