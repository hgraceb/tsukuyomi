import 'package:flutter/material.dart';
import 'package:tsukuyomi/widgets/icon/library_books_icon.dart';

/// 漫画封面默认最大逻辑像素宽度
const double kDefaultMaxCoverWidth = 176.0;

/// 漫画封面宽高比
const double kCoverAspectRatio = 2 / 3;

/// 漫画封面
class MangaCover extends StatelessWidget {
  const MangaCover({super.key, required this.image, required this.title, required this.onTap, this.showLibraryBadge = false});

  final Widget image;

  final String title;

  final VoidCallback onTap;

  final bool showLibraryBadge;

  static const _maxLines = 2;

  static const _padding = EdgeInsets.fromLTRB(9.0, 32.0, 9.0, 9.0);

  static const _titleStyle = TextStyle(
    color: Colors.white,
    fontSize: 13.0,
    height: 1.5,
    fontWeight: FontWeight.w500,
    shadows: [Shadow(color: Colors.black, blurRadius: 4.0)],
  );

  static const _gradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: [0.0, 0.12, 0.24, 0.48, 0.64, 0.8, 1.0],
    colors: [
      Color(0x00000000),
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
    final fontSize = MediaQuery.textScalerOf(context).scale(_titleStyle.fontSize!);
    final lineHeight = (fontSize * _titleStyle.height!).roundToDouble();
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
              child: IgnorePointer(
                child: Container(
                  alignment: Alignment.bottomLeft,
                  padding: _padding,
                  decoration: const BoxDecoration(gradient: _gradient),
                  constraints: BoxConstraints(minHeight: _padding.vertical + lineHeight * _maxLines),
                  child: Text(title, maxLines: _maxLines, overflow: TextOverflow.ellipsis, style: _titleStyle),
                ),
              ),
            ),
            if (showLibraryBadge) const Positioned(top: 4.0, left: 4.0, child: _LibraryBadge()),
          ],
        ),
      ),
    );
  }
}

class _LibraryBadge extends StatelessWidget {
  const _LibraryBadge();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(3.0),
      decoration: BoxDecoration(color: colors.secondary, borderRadius: BorderRadius.circular(6.0)),
      child: IconTheme(
        data: IconThemeData(size: 14.0, color: colors.onSecondary),
        child: const LibraryBooksIcon(),
      ),
    );
  }
}
