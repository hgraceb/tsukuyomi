import 'dart:math' as math;
import 'dart:ui';

/// 支持形状插值的闭合图标路径
class IconPath {
  final _contours = <List<Offset>>[];

  void moveTo(double x, double y) => _contours.add([Offset(x, y)]);

  void lineTo(double x, double y, {List<double> splits = const []}) {
    final start = _contours.last.last;
    cubicTo(start.dx, start.dy, x, y, x, y, splits: splits);
  }

  /// 按原曲线的参数位置拆分，保持轮廓不变
  void cubicTo(double x1, double y1, double x2, double y2, double x, double y, {List<double> splits = const []}) {
    final contour = _contours.last;
    var a = contour.last;
    var b = Offset(x1, y1);
    var c = Offset(x2, y2);
    final d = Offset(x, y);
    var start = 0.0;
    for (final split in splits) {
      assert(start < split && split < 1.0);
      // 每次只拆分上一段剩下的曲线
      final t = (split - start) / (1.0 - start);
      final ab = Offset.lerp(a, b, t)!;
      final bc = Offset.lerp(b, c, t)!;
      final cd = Offset.lerp(c, d, t)!;
      final left = Offset.lerp(ab, bc, t)!;
      final right = Offset.lerp(bc, cd, t)!;
      a = Offset.lerp(left, right, t)!;
      b = right;
      c = cd;
      contour.addAll([ab, left, a]);
      start = split;
    }
    contour.addAll([b, c, d]);
  }

  void rotate(double angle, {required Offset center}) {
    final sin = math.sin(angle);
    final cos = math.cos(angle);
    for (final contour in _contours) {
      for (var i = 0; i < contour.length; i++) {
        final Offset(:dx, :dy) = contour[i] - center;
        contour[i] = center + Offset(dx * cos - dy * sin, dx * sin + dy * cos);
      }
    }
  }

  Path toPath() => lerp(this, 0.0);

  /// 对应轮廓逐点插值，单个点表示轮廓收拢的位置
  Path lerp(IconPath target, double t) {
    assert(_contours.length == target._contours.length);
    final path = Path()..fillType = PathFillType.evenOdd;
    for (var i = 0; i < _contours.length; i++) {
      final from = _contours[i];
      final to = target._contours[i];
      assert(from.length == to.length || to.length == 1);
      Offset point(int index) => Offset.lerp(from[index], to.length == 1 ? to.first : to[index], t)!;

      final start = point(0);
      path.moveTo(start.dx, start.dy);
      for (var j = 1; j < from.length; j += 3) {
        final a = point(j);
        final b = point(j + 1);
        final c = point(j + 2);
        path.cubicTo(a.dx, a.dy, b.dx, b.dy, c.dx, c.dy);
      }
      path.close();
    }
    return path;
  }
}
