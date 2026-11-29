import 'dart:io';

import 'package:path/path.dart';
import 'package:tsukuyomi/constants/app.dart';

extension FileExtension on File {
  /// 匹配纯数字页码
  static final _pageNumber = RegExp(r'^[0-9]+$');

  /// 获取章节图片文件名中的页码
  String? get downloadPageName {
    if (path.endsWith(App.suffixTemp)) return null;
    final name = basenameWithoutExtension(path);
    return _pageNumber.hasMatch(name) ? name : null;
  }
}
