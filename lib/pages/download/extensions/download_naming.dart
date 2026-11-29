import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart';
import 'package:tsukuyomi/constants/app.dart';
import 'package:tsukuyomi/core/exception/tsukuyomi_exception.dart';

extension DownloadTitleExtension on String {
  /// 去除首尾空白字符并转换为合法的文件夹名称
  String get toValidDirectoryName {
    // 非法字符映射替换
    final map = {'\\': '⧵', '/': 'Ⳇ', ':': '꞉', '*': '⁎', '?': '？', '"': '″', '<': '˂', '>': '˃', '|': 'ǀ'};
    // 替换连续控制字符
    final trimmed = replaceAll(RegExp(r'[\x00-\x1f\x7f]+'), ' ').trim();
    // 替换非法半角字符
    final validFullWidth = trimmed.replaceAllMapped(RegExp(r'[\\/:*?"<>|]'), (m) => map[m[0]!] ?? m[0]!);
    // 替换末尾连点字符
    return validFullWidth.replaceAllMapped(RegExp(r'[. ]+$'), (m) => m[0]!.replaceAll('.', '․'));
  }

  /// 将漫画或章节标题转换为不超过 240 个 UTF-8 字节的下载目录名
  String get toDownloadDirectoryName {
    // 目录名和哈希后缀共用的字节上限
    const maxBytes = 240;
    // 去除首尾空白并替换目录名中的非法字符
    final name = toValidDirectoryName;
    // 每个 UTF-16 码元最多占 3 个 UTF-8 字节，短标题可以直接返回
    if (name.length * 3 <= maxBytes) return name;
    // 将目录名编码为 UTF-8 字节
    final bytes = utf8.encode(name);
    // 实际字节数未超过上限时保留完整目录名
    if (bytes.length <= maxBytes) return name;

    // 用完整目录名计算短哈希，区分截断后前缀相同的标题
    final suffix = '...${sha256.convert(bytes).toString().substring(0, 12)}';
    // 扣除 ASCII 后缀占用的字节，得到前缀的截断位置
    var end = maxBytes - suffix.length;
    // 检查截断位置是否落在以二进制 10 开头的 UTF-8 后续字节上
    while ((bytes[end] & 0xc0) == 0x80) {
      // 向前回退一个字节，直到找到字符起点
      end--;
    }
    // 解码保留的前缀并拼接哈希后缀
    return '${utf8.decoder.convert(bytes, 0, end)}$suffix';
  }

  /// 根据标题构造下载目录
  Directory toDownloadDirectory(String parentPath, {String prefix = ''}) {
    final name = toDownloadDirectoryName;
    if (name.isEmpty) throw const TsukuyomiDownloadException.emptyDirectoryName();
    return Directory(join(parentPath, '$prefix$name'));
  }
}

extension DownloadPageName on File {
  /// 匹配纯数字页码
  static final _pageNumber = RegExp(r'^[0-9]+$');

  /// 获取章节图片文件名中的页码
  String? get downloadPageName {
    if (path.endsWith(App.suffixTemp)) return null;
    final name = basenameWithoutExtension(path);
    return _pageNumber.hasMatch(name) ? name : null;
  }
}
