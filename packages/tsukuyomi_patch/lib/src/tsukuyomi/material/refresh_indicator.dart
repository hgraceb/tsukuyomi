import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

part 'package:tsukuyomi_patch/src/flutter/material/refresh_indicator.dart';

/// - 同一次拖动中可反复拉出和收回指示器，指示器收回前列表保持不动
/// - 以指示器刷新时的停留位置为阈值，松手前推回该位置上方可取消刷新
/// - 下拉距离达到阈值的 40% 后逐渐展开圆弧，箭头随拖动近似匀速转动
/// - 通过图标透明度渐变提示能否松手刷新，每次拉到阈值都触发振动
/// - 根据松手时的下拉距离判断是否刷新，忽略后续惯性滚动
/// - 主动刷新时直接显示图标原色，跳过透明度渐变和振动反馈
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
  /// 刷新图标的明暗过渡
  late final _opacityController = AnimationController(vsync: this)..addListener(_updateIndicator);

  /// 拖动停止后继续更新图标颜色
  void _updateIndicator() {
    if (_status != null) setState(() {});
  }

  /// 刷新圆弧的下拉进度
  double _indicatorValue(double progress) {
    if (_dragOffset == 0.0) return RefreshIndicatorState._threeQuarterTween.evaluate(_positionController);

    // 将 Flutter 展开圆弧的进度区间 0.1-0.33 对应到下拉距离的 40%-100%
    if (progress <= 0.4) return progress * 0.25;
    if (progress >= 1.0) return 0.33 + (progress - 1.0) * 0.5;

    // 补偿圆弧增长时的变速，让箭头尖端近似匀速转动
    const curve = Cubic(0.13, 0.4, 0.74, 0.2);
    return 0.1 + 0.23 * curve.transform((progress - 0.4) / 0.6);
  }

  @override
  PatchedRefreshIndicator get widget {
    return super.widget as PatchedRefreshIndicator;
  }

  @override
  void initState() {
    super.initState();
    _value = _positionFactor.drive(Animatable.fromCallback(_indicatorValue));
  }

  @override
  void dispose() {
    _opacityController.dispose();
    super.dispose();
  }

  @override
  Future<void> show({bool atTop = true}) {
    // 主动刷新直接显示原色，不提示松手
    _opacityController.value = 1.0;
    return super.show(atTop: atTop);
  }

  @override
  void _setupColorTween() {
    final color = widget.color ?? Theme.of(context).colorScheme.primary;
    final dimmed = color.withValues(alpha: color.a * 0.3);
    _valueColor = _opacityController.drive(ColorTween(begin: dimmed, end: color));
  }

  @override
  bool _shouldStart(ScrollNotification notification) {
    if (!super._shouldStart(notification)) return false;
    _opacityController.reset();
    return true;
  }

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
    _positionController.value = clampDouble(newValue, 0.0, 1.0);

    // 拉到指示器刷新时的停留位置即可刷新，推回该位置上方则取消
    final armed = _positionFactor.value >= 1.0;
    final status = armed ? RefreshIndicatorStatus.armed : RefreshIndicatorStatus.drag;
    if (_status == status) return;
    _status = status;
    if (armed) unawaited(HapticFeedback.selectionClick());
    _opacityController.animateTo(armed ? 1.0 : 0.0, duration: const Duration(milliseconds: 300), curve: const _RefreshOpacityCurve());
    widget.onStatusChange?.call(status);
  }
}

/// 刷新图标的透明度曲线
class _RefreshOpacityCurve extends Curve {
  const _RefreshOpacityCurve();

  @override
  double transformInternal(double t) => (1.0 - math.cos(math.pi * t)) / 2.0;
}
