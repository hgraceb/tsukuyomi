import 'package:flutter_test/flutter_test.dart';
import 'package:tsukuyomi/source/network/source_cookie_session.dart';

void main() {
  const baseUrl = 'https://example.com';
  final uri = Uri.parse('$baseUrl/books/1');
  final api = Uri.parse('https://api.example.com/books/1');
  late SourceCookieSession session;
  late SourceCookieClient client;

  setUp(() {
    session = SourceCookieSession();
    addTearDown(session.dispose);
    client = session.client;
  });

  Future<void> save(Uri target, List<String> headers) async {
    final request = await client.read(target);
    await client.save(target, request.generation, headers, baseHost: uri.host);
  }

  Future<String?> header(String url) async => (await client.read(Uri.parse(url))).header;

  test('Different sites can use the same cookie name independently', () async {
    final other = Uri.parse('https://other.test/books/1');
    await save(uri, ['id=first']);
    expect((await client.read(other)).header, isNull);
    await save(other, ['id=second']);
    expect((await client.read(uri)).header, 'id=first');
    expect((await client.read(other)).header, 'id=second');
  });

  test('Paths match complete case-sensitive segments and longer paths come first', () async {
    await save(uri, ['id=root; Path=/', 'id=books', 'page=1; Path=/books/1/']);
    expect(await header('$baseUrl/books/1/detail'), 'page=1; id=books; id=root');
    expect(await header('$baseUrl/books'), 'id=books; id=root');
    expect(await header('$baseUrl/bookshelf'), 'id=root');
    expect(await header('$baseUrl/Books'), 'id=root');
    expect(await header(baseUrl), 'id=root');
  });

  test('Only domain cookies reach subdomains and Secure cookies stay on HTTPS', () async {
    await save(uri, [
      'host=only; Path=/; HttpOnly',
      'shared=1; Domain=.Example.com; Path=/; Secure',
      'other=1; Domain=other.test; Path=/',
      'child=1; Domain=api.example.com; Path=/',
      'parent=1; Domain=com; Path=/',
    ]);
    expect((await client.read(api)).header, 'shared=1');
    expect(await header('http://example.com/'), 'host=only');
    expect(await header('http://api.example.com/'), isNull);
    expect(await header('https://other.test/'), isNull);
    expect(await header('https://notexample.com/'), isNull);
  });

  test('Parent domains stay within the source site and inherit the request directory', () async {
    await save(api, ['shared=1; Domain=example.com']);
    expect(await header('$baseUrl/books/2'), 'shared=1');
    expect(await header(baseUrl), isNull);
    final other = Uri.parse('https://artist.example.co.uk/');
    await client.save(other, 0, ['id=1; Domain=co.uk'], baseHost: 'example.co.uk');
    expect(await header('https://other.co.uk/'), isNull);
  });

  test('Default paths cannot supply the explicit root path required by host cookies', () async {
    final root = Uri.parse(baseUrl);
    await save(root, ['__Host-missing=1; Secure', '__Host-valid=1; Secure; Path=/']);
    expect(await header(baseUrl), '__Host-valid=1');
  });

  test('An HTTP response cannot replace a secure cookie', () async {
    await save(uri, ['id=original; Path=/; Secure']);
    await save(uri.replace(scheme: 'http'), ['id=other; Path=/']);
    expect(await header(baseUrl), 'id=original');
  });

  test('Expired cookies are removed and invalid headers do not block other updates', () async {
    await save(uri, ['id=1', 'item=1', 'name=old']);
    await save(uri, [
      'id=; Max-Age=0',
      'item=; Expires=Wed, 21 Oct 2015 07:28:00 GMT',
      'not a cookie',
      'name=new; Max-Age=60; Expires=Wed, 21 Oct 2015 07:28:00 GMT',
    ]);
    expect((await client.read(uri)).header, 'name=new');
  });

  test('Clearing a site rejects late responses without affecting other sites', () async {
    final other = Uri.parse('https://other.test/');
    final first = await client.read(uri);
    final second = await client.read(api);
    await client.save(uri, first.generation, ['a=1']);
    await client.save(api, second.generation, ['b=2; Domain=example.com', 'local=2'], baseHost: uri.host);
    await save(other, ['c=3']);
    expect((await client.read(uri)).header, 'a=1; b=2');
    expect((await client.read(api)).header, contains('local=2'));

    await session.clear(Uri.parse(baseUrl));
    expect((await client.read(uri)).header, isNull);
    expect((await client.read(api)).header, isNull);
    await save(uri, ['a=next']);
    await client.save(uri, first.generation, ['a=late']);
    await client.save(api, second.generation, ['b=late; Domain=example.com'], baseHost: uri.host);
    expect((await client.read(uri)).header, 'a=next');
    expect((await client.read(other)).header, 'c=3');
  });
}
