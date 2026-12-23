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
    if (dragging && widget.notificationPredicate(notification)) {
      // 松手后即使进入惯性滚动，也按最后一次拖动的位置判断
      if (notification is OverscrollNotification && notification.dragDetails == null) return false;
      final ballistic = notification is ScrollUpdateNotification && notification.dragDetails == null;
      if (ballistic || notification is ScrollEndNotification) {
        if (_status == RefreshIndicatorStatus.armed) {
          _show();
        } else {
          _dismiss(RefreshIndicatorStatus.canceled);
        }
        return false;
      }
      // 指示器收回前，抵消列表的滚动位移
      if (notification is ScrollUpdateNotification && _positionController.value > 0.0) {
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

    // 拉到指示器刷新时的停留位置即可刷新，推回该位置上方则取消
    final status = _positionFactor.value >= 1.0 ? RefreshIndicatorStatus.armed : RefreshIndicatorStatus.drag;
    if (_status == status) return;
    _status = status;
    widget.onStatusChange?.call(status);
    // endregion Tsukuyomi
  }

  @override
  PatchedRefreshIndicator get widget {
    return super.widget as PatchedRefreshIndicator;
  }
}
