import 'package:flutter/widgets.dart';
import 'package:tsukuyomi/widgets/widgets.dart';

part 'tsukuyomi_logo_data.dart';

/// 应用图标
class TsukuyomiLogo extends IconBuilder {
  const TsukuyomiLogo({super.key, super.size, super.color}) : super(builder: _TsukuyomiLogoPainter.new);

  /// 从应用图标过渡到刷新箭头
  TsukuyomiLogo.refresh({super.key, super.size, super.color, required double progress})
    : assert(progress >= 0.0 && progress <= 1.0),
      super(builder: (color) => _TsukuyomiLogoPainter(color, progress));
}

class _TsukuyomiLogoPainter extends IconPainter {
  _TsukuyomiLogoPainter(Color color, [this.progress = 0.0]) : super(color: color);

  final double progress;

  static final _logoPath = _logo.toPath();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    super.paint(canvas, size);
    if (progress == 0.0) return canvas.drawPath(_logoPath, fillPaint);

    // 羽毛先合成箭头，再随圆环转到右上角
    final path = _logo.lerp(_refresh, Curves.decelerate.transform(progress));
    canvas.translate(_center.dx, _center.dy);
    canvas.rotate(-_angle * progress);
    canvas.translate(-_center.dx, -_center.dy);
    canvas.drawPath(path, fillPaint);
  }

  @override
  bool shouldRepaint(_TsukuyomiLogoPainter oldDelegate) => progress != oldDelegate.progress || super.shouldRepaint(oldDelegate);
}
