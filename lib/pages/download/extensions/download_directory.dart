import 'dart:io';

import 'package:path/path.dart' show normalize;

extension DownloadDirectoryExtension on Directory {
  /// 获取支持 Windows 扩展路径的目录
  Directory get _withExtendedPath {
    if (!Platform.isWindows) return this;
    const prefix = r'\\?\';
    final path = normalize(absolute.path);
    if (path.startsWith(prefix) || path.startsWith(r'\\.\')) return this;
    return Directory(path.startsWith(r'\\') ? path.replaceFirst(r'\\', r'\\?\UNC\') : '$prefix$path');
  }

  /// 异步遍历指定类型的目录条目
  Stream<T> listEntries<T extends FileSystemEntity>() async* {
    await for (final entry in _withExtendedPath.list(followLinks: false)) {
      if (entry is T) yield entry;
    }
  }

  /// 同步遍历指定类型的目录条目
  Iterable<T> listEntriesSync<T extends FileSystemEntity>() {
    return _withExtendedPath.listSync(followLinks: false).whereType<T>();
  }
}
