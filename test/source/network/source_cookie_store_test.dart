import 'package:flutter_test/flutter_test.dart';
import 'package:tsukuyomi/source/network/source_cookie_store.dart';

void main() {
  const baseUrl = 'https://example.com';
  final uri = Uri.parse('$baseUrl/books/1');
  final api = Uri.parse('https://api.example.com/books/1');
  late SourceCookieStore store;

  setUp(() {
    store = SourceCookieStore()..addSite(Uri.parse(baseUrl));
  });

  void save(Uri target, List<String> headers) => store.save(target, store.read(target).generation, headers);

  String? header(String url) => store.read(Uri.parse(url)).header;

  test('Different sites can use the same cookie name independently', () {
    final other = Uri.parse('https://other.test/books/1');
    store.addSite(other);
    save(uri, ['id=first']);
    expect(store.read(other).header, isNull);
    save(other, ['id=second']);
    expect(store.read(uri).header, 'id=first');
    expect(store.read(other).header, 'id=second');
  });

  test('Paths match complete case-sensitive segments and longer paths come first', () {
    save(uri, ['id=root; Path=/', 'id=books', 'page=1; Path=/books/1/']);
    expect(header('$baseUrl/books/1/detail'), 'page=1; id=books; id=root');
    expect(header('$baseUrl/books'), 'id=books; id=root');
    expect(header('$baseUrl/bookshelf'), 'id=root');
    expect(header('$baseUrl/Books'), 'id=root');
    expect(header(baseUrl), 'id=root');
  });

  test('Only domain cookies reach subdomains and Secure cookies stay on HTTPS', () {
    save(uri, [
      'host=only; Path=/; HttpOnly',
      'shared=1; Domain=.Example.com; Path=/; Secure',
      'other=1; Domain=other.test; Path=/',
      'child=1; Domain=api.example.com; Path=/',
      'parent=1; Domain=com; Path=/',
    ]);
    expect(store.read(api).header, 'shared=1');
    expect(header('http://example.com/'), 'host=only');
    expect(header('http://api.example.com/'), isNull);
    expect(header('https://other.test/'), isNull);
    expect(header('https://notexample.com/'), isNull);
  });

  test('Expired cookies are removed and invalid headers do not block other updates', () {
    save(uri, ['id=1', 'item=1', 'name=old']);
    save(uri, [
      'id=; Max-Age=0',
      'item=; Expires=Wed, 21 Oct 2015 07:28:00 GMT',
      'not a cookie',
      'name=new; Max-Age=60; Expires=Wed, 21 Oct 2015 07:28:00 GMT',
    ]);
    expect(store.read(uri).header, 'name=new');
  });

  test('Clearing a site rejects late responses without affecting other sites', () {
    final other = Uri.parse('https://other.test/');
    store.addSite(api);
    final first = store.read(uri);
    final second = store.read(api);
    store.save(uri, first.generation, ['a=1']);
    store.save(api, second.generation, ['b=2; Domain=example.com']);
    save(other, ['c=3']);
    expect(store.read(uri).header, 'a=1; b=2');

    store.clear(api);
    expect(store.read(uri).header, isNull);
    save(uri, ['a=next']);
    store.save(uri, first.generation, ['a=late']);
    store.save(api, second.generation, ['b=late; Domain=example.com']);
    expect(store.read(uri).header, 'a=next');
    expect(store.read(other).header, 'c=3');
  });
}
