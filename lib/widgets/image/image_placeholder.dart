import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import 'package:tsukuyomi/widgets/icon/tsukuyomi_logo.dart';

/// 图片加载和失败时的占位图标
class ImagePlaceholder extends StatefulWidget {
  const ImagePlaceholder({super.key, this.failed = false});

  /// 图片是否加载失败
  final bool failed;

  @override
  State<ImagePlaceholder> createState() => _ImagePlaceholderState();
}

class _ImagePlaceholderState extends State<ImagePlaceholder> {
  static const _duration = Duration(milliseconds: 300);

  Timer? _delay;

  @override
  void initState() {
    super.initState();
    // 快速命中缓存时无需启动流光动画
    if (!widget.failed) {
      _delay = Timer(const Duration(milliseconds: 200), () => setState(() => _delay = null));
    }
  }

  @override
  void didUpdateWidget(ImagePlaceholder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.failed) {
      _delay?.cancel();
      _delay = null;
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    super.dispose();
  }

  Widget _buildIcon(BuildContext context, double value, Widget? child) {
    final colors = Theme.of(context).colorScheme;
    if (value == 1.0) return Icon(Icons.refresh_rounded, color: colors.onSurfaceVariant);
    if (MediaQuery.disableAnimationsOf(context)) return TsukuyomiLogo(size: 32.0, color: colors.primary);

    // 正反向播放在同一进度使用相同的轮廓
    final progress = Curves.easeInOutCubic.transform(value);
    final size = lerpDouble(32.0, 24.0, progress)!;
    final color = Color.lerp(colors.primary, colors.onSurfaceVariant, progress)!;
    return Shimmer.fromColors(
      baseColor: Color.lerp(colors.primary.withValues(alpha: 0.25), colors.onSurfaceVariant, progress)!,
      highlightColor: color,
      child: TsukuyomiLogo.refresh(size: size, color: color, progress: progress),
    );
  }

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : _duration;
    final icon = TweenAnimationBuilder<double>(
      tween: Tween(end: widget.failed ? 1.0 : 0.0),
      duration: duration,
      builder: _buildIcon,
    );
    final visible = _delay == null;
    return AnimatedOpacity(duration: duration, opacity: visible ? 1.0 : 0.0, child: visible ? icon : null);
  }
}
