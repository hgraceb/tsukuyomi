import 'package:flutter_test/flutter_test.dart';
import 'package:tsukuyomi/extension/extension_url.dart';

void main() {
  test('Referer omits the origin on an HTTPS to HTTP downgrade', () {
    const secure = 'https://books.example/series/1?lang=en';
    const plain = 'http://books.example/series/1';
    const httpsCover = 'https://cdn.example/cover.jpg';
    const httpCover = 'http://cdn.example/cover.jpg';

    expect(secure.refererFor(httpCover), isNull);
    expect(secure.refererFor(httpsCover), 'https://books.example');
    expect(plain.refererFor(httpCover), 'http://books.example');
    expect(plain.refererFor(httpsCover), 'http://books.example');
  });

  test('Referer requires valid HTTP URLs and ports', () {
    const cover = 'https://cdn.example/cover.jpg';
    const invalid = [
      '/relative',
      'file:///cover.jpg',
      'https://books.example:-1',
      'https://books.example:65536',
      'https://books.example:99999999999999999999',
    ];
    for (final url in invalid) {
      expect(url.refererFor(cover), isNull, reason: url);
      expect(cover.refererFor(url), isNull, reason: url);
    }
    expect('https://books.example:65535/series/1'.refererFor(cover), 'https://books.example:65535');
  });
}
