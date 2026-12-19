import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:tsukuyomi/extension/extension.dart';
import 'package:tsukuyomi/l10n/l10n.dart';

import 'cover_image_provider.dart';
import 'image_placeholder.dart';
import 'manga_cover.dart';

const double _kDefaultCoverHeight = kDefaultMaxCoverWidth / kCoverAspectRatio;

/// 漫画封面图片
class MangaCoverImage extends StatefulWidget {
  const MangaCoverImage({super.key, required this.cover, required this.url, this.height = _kDefaultCoverHeight});

  /// 漫画封面地址
  final String cover;

  /// 漫画作品地址
  final String url;

  /// 逻辑像素高度
  final double height;

  @override
  State<MangaCoverImage> createState() => _MangaCoverImageState();
}

class _MangaCoverImageState extends State<MangaCoverImage> {
  // 重试时重建图片，保留占位图标的动画进度
  Key _placeholderKey = GlobalKey();

  int _attempt = 0;

  CoverImageProvider _getImage(BuildContext context) {
    final provider = CachedNetworkImageProvider(widget.cover, headers: {if (widget.url.httpOrigin case final origin?) 'Referer': origin});
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final size = Size(widget.height * kCoverAspectRatio, widget.height);
    final image = CoverImageProvider(provider, size: size * ratio);
    if (widget.height >= _kDefaultCoverHeight || imageCache.statusForKey(image).tracked) return image;

    // 小图尚未加载时，复用已缓存或正在加载的默认尺寸封面
    final large = CoverImageProvider(provider, size: const Size(kDefaultMaxCoverWidth, _kDefaultCoverHeight) * ratio);
    return imageCache.statusForKey(large).tracked ? large : image;
  }

  Future<void> _retry(BuildContext context) async {
    try {
      await CachedNetworkImageProvider.defaultCacheManager.removeFile(widget.cover);
    } catch (error) {
      debugPrint(error.toString());
    }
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

  @override
  void didUpdateWidget(MangaCoverImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cover != widget.cover) _placeholderKey = GlobalKey();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.cover.isEmpty) return Center(child: Icon(Icons.image_outlined, color: Theme.of(context).colorScheme.onSurfaceVariant));
    final image = _getImage(context);
    return Image(
      key: ValueKey((image, _attempt)),
      fit: BoxFit.cover,
      image: image,
      filterQuality: FilterQuality.low,
      frameBuilder: _buildFrame,
      errorBuilder: (context, _, _) => _CoverRetryButton(image: image, placeholderKey: _placeholderKey, onPressed: () => _retry(context)),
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
