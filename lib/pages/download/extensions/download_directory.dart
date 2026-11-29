import 'dart:io';

import 'package:path/path.dart' as p;

extension DownloadDirectoryExtension on Directory {
  /// 获取可枚举 Windows 长路径的目录
  Directory get forListing {
    if (!Platform.isWindows) return this;
    const prefix = r'\\?\';
    final path = p.normalize(absolute.path);
    if (path.startsWith(prefix) || path.startsWith(r'\\.\')) return this;
    return Directory(path.startsWith(r'\\') ? path.replaceFirst(r'\\', r'\\?\UNC\') : '$prefix$path');
  }
}
