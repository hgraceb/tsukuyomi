import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// 等比缩小图片至刚好铺满封面
class CoverImageProvider extends ImageProvider<CoverImageProvider> {
  const CoverImageProvider(this.imageProvider, {required this.size});

  /// 原始网络图片
  final CachedNetworkImageProvider imageProvider;

  /// 封面目标尺寸（物理像素）
  final Size size;

  ui.TargetImageSize _getTargetSize(int width, int height) {
    final scale = math.max(size.width / width, size.height / height);
    if (scale >= 1.0) return const ui.TargetImageSize();
    return ui.TargetImageSize(width: (width * scale).round(), height: (height * scale).round());
  }

  @override
  Future<CoverImageProvider> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(CoverImageProvider key, ImageDecoderCallback decode) {
    final completer = imageProvider.loadImage(imageProvider, (buffer, {getTargetSize}) => decode(buffer, getTargetSize: _getTargetSize));
    // 沿用 ResizeImage 的处理，卡片移出屏幕后也要清除首帧加载失败的缓存
    completer.addEphemeralErrorListener((_, _) => scheduleMicrotask(() => imageCache.evict(key)));
    return completer;
  }

  @override
  bool operator ==(Object other) => other is CoverImageProvider && imageProvider == other.imageProvider && size == other.size;

  @override
  int get hashCode => Object.hash(imageProvider, size);
}
