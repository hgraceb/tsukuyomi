import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:shimmer/shimmer.dart';
import 'package:tsukuyomi/core/core.dart';
import 'package:tsukuyomi/l10n/l10n.dart';
import 'package:tsukuyomi/widgets/icon/tsukuyomi_logo.dart';

/// 图片加载和失败时的占位组件
class ImagePlaceholder extends StatefulWidget {
  const ImagePlaceholder({super.key, this.onRetry});

  /// 加载失败时的重试回调
  final VoidCallback? onRetry;

  @override
  State<ImagePlaceholder> createState() => _ImagePlaceholderState();
}

class _ImagePlaceholderState extends State<ImagePlaceholder> {
  Timer? _delay;

  @override
  void initState() {
    super.initState();
    // 快速命中缓存时无需启动流光动画
    _delay = Timer(const Duration(milliseconds: 200), () {
      if (widget.onRetry == null) setState(() => _delay = null);
    });
  }

  @override
  void dispose() {
    _delay?.cancel();
    super.dispose();
  }

  Widget _buildRetryButton(VoidCallback onRetry) {
    final l10n = TsukuyomiLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: l10n.retry,
      icon: const Icon(Icons.refresh_rounded),
      color: colors.onSurfaceVariant,
      onPressed: onRetry,
    );
  }

  Widget _buildLoadingLogo(bool disableAnimations) {
    if (_delay != null) return const SizedBox.shrink();

    final color = Theme.of(context).colorScheme.primary;
    final logo = TsukuyomiLogo(size: 32.0, color: color);
    if (disableAnimations) return logo;

    final shimmer = Shimmer.fromColors(baseColor: color.withValues(alpha: 0.25), highlightColor: color, child: logo);
    return shimmer.animate().fadeIn(duration: const Duration(milliseconds: 300), curve: Curves.linear);
  }

  @override
  Widget build(BuildContext context) {
    final onRetry = widget.onRetry;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final key = ValueKey(onRetry == null ? 'loading' : 'error');
    final child = Center(key: key, child: onRetry == null ? _buildLoadingLogo(disableAnimations) : _buildRetryButton(onRetry));
    if (disableAnimations) return child;
    return TsukuyomiAnimatedSwitcher(
      duration: const Duration(milliseconds: 500),
      switchInCurve: Curves.easeIn,
      switchOutCurve: Curves.easeOut,
      child: child,
    );
  }
}
