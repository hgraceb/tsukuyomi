import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:tsukuyomi/extension/extension.dart';
import 'package:tsukuyomi/l10n/l10n.dart';

import 'cover_image_provider.dart';
import 'image_placeholder.dart';
import 'manga_cover.dart';

/// 漫画封面图片
class MangaCoverImage extends StatefulWidget {
  const MangaCoverImage({
    super.key,
    required this.cover,
    required this.url,
    this.height = kDefaultMaxCoverWidth / kCoverAspectRatio,
    this.builder,
  });

  /// 漫画封面地址
  final String cover;

  /// 漫画作品地址
  final String url;

  /// 逻辑像素高度
  final double height;

  /// 自定义的布局
  final Widget Function(Widget cover, Widget? image)? builder;

  @override
  State<MangaCoverImage> createState() => _MangaCoverImageState();
}

class _MangaCoverImageState extends State<MangaCoverImage> {
  // 重试时重建图片，保留占位图标的动画进度
  Key _placeholderKey = GlobalKey();

  int _attempt = 0;

  Future<void> _retry(BuildContext context) async {
    try {
      await CachedNetworkImageProvider.defaultCacheManager.removeFile(widget.cover);
    } catch (error) {
      debugPrint(error.toString());
    }
    if (context.mounted) setState(() => _attempt++);
  }

  Widget _buildCover(Widget cover, [Widget? image]) {
    return widget.builder?.call(cover, image) ?? cover;
  }

  Widget _buildError(BuildContext context, CoverImageProvider image) {
    final retry = _CoverRetryButton(image: image, placeholderKey: _placeholderKey, onPressed: () => _retry(context));
    return _buildCover(retry);
  }

  Widget _buildFrame(BuildContext context, Widget image, int? frame, bool synchronous) {
    if (synchronous) return _buildCover(image, image);
    final loaded = frame != null;
    final status = loaded ? ImageLoadStatus.loaded : ImageLoadStatus.loading;
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 500);
    final fade = AnimatedOpacity(opacity: loaded ? 1.0 : 0.0, duration: duration, curve: Curves.easeIn, child: image);
    final cover = Stack(
      fit: StackFit.passthrough,
      children: [
        fade,
        Center(
          child: ImagePlaceholder(key: _placeholderKey, status: status),
        ),
      ],
    );
    return _buildCover(cover, fade);
  }

  @override
  void didUpdateWidget(MangaCoverImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cover != widget.cover) _placeholderKey = GlobalKey();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.cover.isEmpty) {
      final color = Theme.of(context).colorScheme.onSurfaceVariant;
      return _buildCover(Center(child: Icon(Icons.image_outlined, color: color)));
    }
    final provider = CachedNetworkImageProvider(widget.cover, headers: {if (widget.url.httpOrigin case final origin?) 'Referer': origin});
    final height = widget.height * MediaQuery.devicePixelRatioOf(context);
    final image = CoverImageProvider(provider, size: Size(height * kCoverAspectRatio, height));
    return Image(
      key: ValueKey((image, _attempt)),
      fit: BoxFit.cover,
      image: image,
      filterQuality: FilterQuality.low,
      frameBuilder: _buildFrame,
      errorBuilder: (context, _, _) => _buildError(context, image),
    );
  }
}

class _CoverRetryButton extends StatefulWidget {
  const _CoverRetryButton({required this.image, required this.placeholderKey, required this.onPressed});

  final CoverImageProvider image;

  final Key placeholderKey;

  final VoidCallback onPressed;

  @override
  State<_CoverRetryButton> createState() => _CoverRetryButtonState();
}

class _CoverRetryButtonState extends State<_CoverRetryButton> {
  @override
  void initState() {
    super.initState();
    // 仅在首次显示重试按钮时清除缩放缓存，避免重建时误删其他卡片的新图
    widget.image.evict();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = TsukuyomiLocalizations.of(context)!;
    return Center(
      child: IconButton(
        tooltip: l10n.retry,
        icon: ImagePlaceholder(key: widget.placeholderKey, status: ImageLoadStatus.failed),
        onPressed: widget.onPressed,
      ),
    );
  }
}
