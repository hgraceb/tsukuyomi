import 'package:flutter_test/flutter_test.dart';
import 'package:tsukuyomi/extension/extension_url.dart';

void main() {
  test('HTTP origins omit the path, query and fragment', () {
    expect('https://books.example/series/1?lang=en#cover'.httpOrigin, 'https://books.example');
    expect('http://books.example:8080/series/1'.httpOrigin, 'http://books.example:8080');
  });

  test('Only HTTP or HTTPS URLs with a host have an HTTP origin', () {
    for (final url in ['/relative', 'file://example.test/cover.jpg', 'https:///cover.jpg']) {
      expect(url.httpOrigin, isNull, reason: url);
    }
  });
}
