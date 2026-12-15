import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import 'package:tsukuyomi/core/core.dart';

enum ImageLoadStatus { loading, loaded, failed }

/// 图片加载和失败时的占位图标
class ImagePlaceholder extends StatefulWidget {
  const ImagePlaceholder({super.key, required this.status, this.logoSize = 32.0});

  /// 图片加载状态
  final ImageLoadStatus status;

  /// 加载图标尺寸
  final double logoSize;

  @override
  State<ImagePlaceholder> createState() => _ImagePlaceholderState();
}

class _ImagePlaceholderState extends State<ImagePlaceholder> {
  Timer? _delay;

  void _delayLogo() {
    // 快速命中缓存时无需启动流光动画
    _delay = Timer(const Duration(milliseconds: 200), () => setState(() => _delay = null));
  }

  @override
  void initState() {
    super.initState();
    if (widget.status == ImageLoadStatus.loading) _delayLogo();
  }

  @override
  void didUpdateWidget(ImagePlaceholder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.status == oldWidget.status) return;
    _delay?.cancel();
    _delay = null;
    if (oldWidget.status == ImageLoadStatus.loaded && widget.status == ImageLoadStatus.loading) _delayLogo();
  }

  @override
  void dispose() {
    _delay?.cancel();
    super.dispose();
  }

  Widget _buildIcon(BuildContext context, double value, Widget? child) {
    final colors = Theme.of(context).colorScheme;
    if (value == 1.0) return Icon(Icons.refresh_rounded, color: colors.onSurfaceVariant);
    if (MediaQuery.disableAnimationsOf(context)) return TsukuyomiLogo(size: widget.logoSize, color: colors.primary);

    // 正反向播放在同一进度使用相同的轮廓
    final progress = Curves.easeInOutCubic.transform(value);
    final size = lerpDouble(widget.logoSize, IconTheme.of(context).size, progress)!;
    final color = Color.lerp(colors.primary, colors.onSurfaceVariant, progress)!;
    return Shimmer.fromColors(
      baseColor: Color.lerp(colors.primary.withValues(alpha: 0.25), colors.onSurfaceVariant, progress)!,
      highlightColor: color,
      child: TsukuyomiLogo.refresh(size: size, color: color, progress: progress),
    );
  }

  Widget _buildTransition(Widget child, Animation<double> animation) {
    // 让 AnimatedSwitcher 按轮次分配 Key，避免连续淡出时重复使用 ValueKey(null)
    return FadeTransition(opacity: animation, child: child);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _delay == null && widget.status != ImageLoadStatus.loaded;
    final tween = Tween(end: widget.status == ImageLoadStatus.failed ? 1.0 : 0.0);
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 300);
    final icon = TweenAnimationBuilder<double>(tween: tween, duration: duration, builder: _buildIcon);
    return AnimatedSwitcher(duration: duration, transitionBuilder: _buildTransition, child: visible ? icon : null);
  }
}
