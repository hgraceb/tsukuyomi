import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tsukuyomi/pages/download/extensions/download_naming.dart';

void main() {
  test('Map reserved characters and trailing dots while preserving internal dots', () {
    expect(r'  Vol.1\/:*?"<>|...  '.toValidDirectoryName, 'Vol.1⧵Ⳇ꞉⁎？″˂˃ǀ․․․');
  });

  test('Replace each run of ASCII controls with one space and trim the ends', () {
    for (final separator in ['\n', '\r\n', '\t', '\x00\x1f\x7f']) {
      expect('\x00Part  1${separator}End\x7f'.toDownloadDirectoryName, 'Part  1 End');
    }
  });

  test('Keep titles through 240 UTF-8 bytes and hash the full title above the limit', () {
    final ascii = 'a' * 240;
    final emoji = '📖' * 60;
    expect(ascii.toDownloadDirectoryName, ascii);
    expect(emoji.toDownloadDirectoryName, emoji);
    expect('${ascii}a'.toDownloadDirectoryName, startsWith('${'a' * 225}...'));
    expect(utf8.encode('${ascii}a'.toDownloadDirectoryName).length, 240);
    expect('${ascii}b'.toDownloadDirectoryName, isNot('${ascii}a'.toDownloadDirectoryName));
    expect('$emoji📖'.toDownloadDirectoryName, startsWith('${'📖' * 56}...'));
  });

  test('Apply the byte limit and hash to the mapped directory name', () {
    expect(('?' * 80).toDownloadDirectoryName, '？' * 80);
    final expected = '${'？' * 75}...0467ce8638eb';
    expect(('?' * 81).toDownloadDirectoryName, expected);
    expect(('？' * 81).toDownloadDirectoryName, expected);
  });
}
