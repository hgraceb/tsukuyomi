import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:shimmer/shimmer.dart';
import 'package:tsukuyomi/widgets/icon/tsukuyomi_logo.dart';

/// 加载图片时显示的流光图标
class LoadingLogo extends StatefulWidget {
  const LoadingLogo({super.key});

  @override
  State<LoadingLogo> createState() => _LoadingLogoState();
}

class _LoadingLogoState extends State<LoadingLogo> {
  Timer? _delay;

  @override
  void initState() {
    super.initState();
    // 快速命中缓存时无需启动流光动画
    _delay = Timer(const Duration(milliseconds: 200), () => setState(() => _delay = null));
  }

  @override
  void dispose() {
    _delay?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_delay != null) return const SizedBox.shrink();

    final color = Theme.of(context).colorScheme.primary;
    final logo = TsukuyomiLogo(size: 32.0, color: color);
    if (MediaQuery.disableAnimationsOf(context)) return logo;

    final shimmer = Shimmer.fromColors(baseColor: color.withValues(alpha: 0.25), highlightColor: color, child: logo);
    return shimmer.animate().fadeIn(duration: const Duration(milliseconds: 150));
  }
}
