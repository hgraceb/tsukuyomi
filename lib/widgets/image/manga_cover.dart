import 'package:flutter/material.dart';

/// 带书名的漫画封面
class MangaCover extends StatelessWidget {
  const MangaCover({super.key, required this.image, required this.title, required this.onTap, this.margin});

  final Widget image;

  final String title;

  final VoidCallback onTap;

  final EdgeInsetsGeometry? margin;

  static const _gradient = LinearGradient(
    begin: Alignment(0.0, 1.0 / 3.0),
    end: Alignment.bottomCenter,
    stops: [0.0, 0.0625, 0.125, 0.25, 0.5, 1.0],
    colors: [Colors.transparent, Color(0x02000000), Color(0x09000000), Color(0x1d000000), Color(0x50000000), Color(0xaa000000)],
  );

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Card(
        borderOnForeground: false,
        clipBehavior: Clip.antiAliasWithSaveLayer,
        margin: margin,
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            image,
            // 处理像素对齐，让渐变略微超出封面再由卡片裁剪
            const Positioned.fill(
              left: -1.0,
              right: -1.0,
              bottom: -1.0,
              child: DecoratedBox(decoration: BoxDecoration(gradient: _gradient)),
            ),
            Positioned(
              left: 8.0,
              right: 8.0,
              bottom: 8.0,
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.0,
                  height: 1.5,
                  fontWeight: FontWeight.w500,
                  shadows: [Shadow(color: Colors.black, blurRadius: 4.0)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
