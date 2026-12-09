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

  test('Referer requires HTTP or HTTPS URLs with a host', () {
    const cover = 'https://cdn.example/cover.jpg';
    for (final url in ['/relative', 'file://example.test/cover.jpg', 'https:///cover.jpg']) {
      expect(url.refererFor(cover), isNull, reason: url);
      expect(cover.refererFor(url), isNull, reason: url);
    }
  });
}
