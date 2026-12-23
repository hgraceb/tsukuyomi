import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/material.dart';

part 'package:tsukuyomi_patch/src/flutter/material/refresh_indicator.dart';

/// - 自定义 [scrollController] 以解决与可滚动组件一起使用时的视差问题
class PatchedRefreshIndicator extends RefreshIndicator {
  const PatchedRefreshIndicator({
    super.key,
    required super.child,
    super.displacement,
    super.edgeOffset,
    required super.onRefresh,
    super.color,
    super.backgroundColor,
    super.notificationPredicate,
    super.semanticsLabel,
    super.semanticsValue,
    super.strokeWidth,
    super.triggerMode,
    super.elevation,
    required this.scrollController,
  });

  const PatchedRefreshIndicator.adaptive({
    super.key,
    required super.child,
    super.displacement,
    super.edgeOffset,
    required super.onRefresh,
    super.color,
    super.backgroundColor,
    super.notificationPredicate,
    super.semanticsLabel,
    super.semanticsValue,
    super.strokeWidth,
    super.triggerMode,
    super.elevation,
    required this.scrollController,
  });

  final ScrollController scrollController;

  @override
  PatchedRefreshIndicatorState createState() => PatchedRefreshIndicatorState();
}

class PatchedRefreshIndicatorState extends RefreshIndicatorState {
  @override
  bool _handleScrollNotification(ScrollNotification notification) {
    final dragging = _status == RefreshIndicatorStatus.drag || _status == RefreshIndicatorStatus.armed;
    if (dragging && notification is ScrollUpdateNotification && widget.notificationPredicate(notification)) {
      // 开始惯性滚动时，按松手时的下拉距离判断是否刷新
      if (notification.dragDetails == null) {
        return super._handleScrollNotification(ScrollEndNotification(metrics: notification.metrics, context: context));
      }
      // 指示器收回前，抵消列表的滚动位移
      if (_positionController.value > 0.0) {
        widget.scrollController.position.correctBy(-notification.scrollDelta!);
      }
    }
    return super._handleScrollNotification(notification);
  }

  @override
  void _checkDragOffset(double containerExtent) {
    assert(_status == RefreshIndicatorStatus.drag || _status == RefreshIndicatorStatus.armed);
    double newValue = _dragOffset! / (containerExtent * _kDragContainerExtentPercentage);

    // region Tsukuyomi: 解除复位限制并允许重复显示指示器
    // ```
    // if (_status == RefreshIndicatorStatus.armed) {
    //   newValue = math.max(newValue, 1.0 / _kDragSizeFactorLimit);
    // }
    // _positionController.value = clampDouble(newValue, 0.0, 1.0); // This triggers various rebuilds.
    // if (_status == RefreshIndicatorStatus.drag &&
    //     _valueColor.value!.alpha == _effectiveValueColor.alpha) {
    //   _status = RefreshIndicatorStatus.armed;
    //   widget.onStatusChange?.call(_status);
    // }
    // ```
    _positionController.value = clampDouble(newValue, 0.0, 1.0);
    final valueAlpha = (_valueColor.value!.a * 255.0).round().clamp(0, 255);
    final effectiveAlpha = (_effectiveValueColor.a * 255.0).round().clamp(0, 255);
    if (_status == RefreshIndicatorStatus.drag && valueAlpha == effectiveAlpha) {
      _status = RefreshIndicatorStatus.armed;
      widget.onStatusChange?.call(_status);
    }
    // endregion Tsukuyomi
  }

  @override
  PatchedRefreshIndicator get widget {
    return super.widget as PatchedRefreshIndicator;
  }
}
