import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:tsukuyomi/extension/extension.dart';
import 'package:tsukuyomi/l10n/l10n.dart';

import 'image_placeholder.dart';
import 'manga_cover.dart';

/// 漫画封面图片
class MangaCoverImage extends StatefulWidget {
  const MangaCoverImage({super.key, required this.cover, required this.url});

  /// 漫画封面地址
  final String cover;

  /// 漫画作品地址
  final String url;

  @override
  State<MangaCoverImage> createState() => _MangaCoverImageState();
}

class _MangaCoverImageState extends State<MangaCoverImage> {
  // 重试时重建图片，保留占位图标的动画进度
  Key _placeholderKey = GlobalKey();

  int _attempt = 0;

  Future<void> _retry(BuildContext context, ResizeImage image) async {
    // 文件缓存按地址保存，内存缓存还区分解码尺寸
    try {
      await CachedNetworkImageProvider.defaultCacheManager.removeFile(widget.cover);
    } catch (error) {
      debugPrint(error.toString());
    }
    await image.evict();
    if (context.mounted) setState(() => _attempt++);
  }

  Widget _buildFrame(BuildContext context, Widget image, int? frame, bool synchronous) {
    if (synchronous) return image;
    final loaded = frame != null;
    final status = loaded ? ImageLoadStatus.loaded : ImageLoadStatus.loading;
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 500);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        AnimatedOpacity(opacity: loaded ? 1.0 : 0.0, duration: duration, curve: Curves.easeIn, child: image),
        Center(
          child: ImagePlaceholder(key: _placeholderKey, status: status),
        ),
      ],
    );
  }

  Widget _buildRetryButton(BuildContext context, ResizeImage image) {
    final l10n = TsukuyomiLocalizations.of(context)!;
    return IconButton(
      tooltip: l10n.retry,
      icon: ImagePlaceholder(key: _placeholderKey, status: ImageLoadStatus.failed),
      onPressed: () => _retry(context, image),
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
    final provider = CachedNetworkImageProvider(widget.cover, headers: {if (widget.url.httpOrigin case final origin?) 'Referer': origin});
    final image = ResizeImage(provider, width: (kDefaultMaxCoverWidth * MediaQuery.devicePixelRatioOf(context)).round());
    return Image(
      key: ValueKey((image, _attempt)),
      fit: BoxFit.cover,
      image: image,
      filterQuality: FilterQuality.low,
      frameBuilder: _buildFrame,
      errorBuilder: (context, _, _) => Center(child: _buildRetryButton(context, image)),
    );
  }
}
