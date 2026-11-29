import 'dart:convert';

import 'package:crypto/crypto.dart';

extension StringExtension on String {
  /// 去除首尾空白字符并转换为合法的文件夹名称
  String get toValidDirectoryName {
    // 非法字符映射替换
    final map = {'\\': '⧵', '/': 'Ⳇ', ':': '꞉', '*': '⁎', '?': '？', '"': '″', '<': '˂', '>': '˃', '|': 'ǀ'};
    // 去除首尾空白字符
    final trimmed = trim();
    // 替换非法半角字符
    final validFullWidth = trimmed.replaceAllMapped(RegExp(r'[\\/:*?"<>|]'), (m) => map[m[0]!] ?? m[0]!);
    // 替换末尾连点字符
    return validFullWidth.replaceAllMapped(RegExp(r'[. ]+$'), (m) => m[0]!.replaceAll('.', '․'));
  }

  /// 生成不超过 240 个 UTF-8 字节的下载目录名
  String get toDownloadDirectoryName {
    const maxBytes = 240;
    final name = toValidDirectoryName;
    // 每个 UTF-16 码元最多占 3 个 UTF-8 字节，短标题可以直接返回
    if (name.length * 3 <= maxBytes) return name;
    final bytes = utf8.encode(name);
    if (bytes.length <= maxBytes) return name;

    final suffix = '...${sha256.convert(bytes).toString().substring(0, 12)}';
    var end = maxBytes - suffix.length;
    // 如果截断位置位于 UTF-8 字符内部，退回到该字符的起点
    while ((bytes[end] & 0xc0) == 0x80) {
      end--;
    }
    return '${utf8.decoder.convert(bytes, 0, end)}$suffix';
  }
}
