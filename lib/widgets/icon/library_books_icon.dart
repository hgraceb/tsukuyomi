import 'package:flutter/widgets.dart';

import 'icon.dart';

/// 三本书脊组成的书架图标
class LibraryBooksIcon extends StatelessWidget {
  const LibraryBooksIcon({super.key, this.filled = true});

  final bool filled;

  @override
  Widget build(BuildContext context) {
    return IconBuilder(
      builder: (color) => _LibraryBooksPainter(color: color, filled: filled),
    );
  }
}

class _LibraryBooksPainter extends IconPainter {
  _LibraryBooksPainter({required super.color, required this.filled});

  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    super.paint(canvas, size);
    final paint = fillPaint;
    void drawBook(Rect rect) {
      final book = RRect.fromRectAndRadius(rect, const Radius.circular(0.85));
      if (filled) {
        canvas.drawRRect(book, paint);
      } else {
        final inside = RRect.fromRectAndRadius(rect.deflate(1.25), const Radius.circular(0.3));
        canvas.drawDRRect(book, inside, paint);
      }
    }

    drawBook(const Rect.fromLTWH(2.0, 6.0, 4.0, 15.0));
    drawBook(const Rect.fromLTWH(8.0, 3.0, 4.5, 18.0));
    canvas.save();
    canvas.translate(13.5, 6.0);
    canvas.rotate(-0.30);
    drawBook(const Rect.fromLTWH(0.0, 0.0, 4.3, 15.7));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LibraryBooksPainter oldDelegate) => filled != oldDelegate.filled || super.shouldRepaint(oldDelegate);
}
