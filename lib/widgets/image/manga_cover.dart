import 'package:flutter/material.dart';

/// 带书名的漫画封面
class MangaCover extends StatelessWidget {
  const MangaCover({super.key, required this.image, required this.title, required this.onTap});

  final Widget image;

  final String title;

  final VoidCallback onTap;

  static const _gradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: [0.0, 0.12, 0.24, 0.48, 0.64, 0.8, 1.0],
    colors: [
      Colors.transparent,
      Color(0x05000000),
      Color(0x19000000),
      Color(0x5e000000),
      Color(0x8b000000),
      Color(0xa9000000),
      Color(0xbe000000),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Card(
        borderOnForeground: false,
        clipBehavior: Clip.antiAliasWithSaveLayer,
        margin: EdgeInsets.zero,
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            image,
            // 处理像素对齐，让渐变略微超出封面再由卡片裁剪
            Positioned(
              left: -1.0,
              right: -1.0,
              bottom: -1.0,
              child: Container(
                decoration: const BoxDecoration(gradient: _gradient),
                padding: const EdgeInsets.fromLTRB(9.0, 32.0, 9.0, 9.0),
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
            ),
          ],
        ),
      ),
    );
  }
}
