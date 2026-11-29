import 'package:path/path.dart';
import 'package:tsukuyomi/constants/constants.dart';

/// 匹配纯数字页码
final _pageNumber = RegExp(r'^[0-9]+$');

/// 获取章节图片的页码文件名
String? downloadPageName(String path) {
  if (path.endsWith(App.suffixTemp)) return null;
  final name = basenameWithoutExtension(path);
  return _pageNumber.hasMatch(name) ? name : null;
}
