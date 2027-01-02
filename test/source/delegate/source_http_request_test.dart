import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart'; // ignore: depend_on_referenced_packages
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common/sqflite.dart'; // ignore: depend_on_referenced_packages
import 'package:sqflite_common/src/factory.dart'; // ignore: depend_on_referenced_packages, implementation_imports
import 'package:tsukuyomi/core/cache/tsukuyomi_cache_manager.dart';
import 'package:tsukuyomi/database/database.dart' show DatabaseSource;
import 'package:tsukuyomi/extension/extension.dart';
import 'package:tsukuyomi/pages/source/source_repository.dart';
import 'package:tsukuyomi/pages/source/source_service.dart';
import 'package:tsukuyomi/providers/providers.dart';
import 'package:tsukuyomi/source/source.dart';
import 'package:tsukuyomi_eval/src/declaration/declaration.dart';
import 'package:tsukuyomi_eval/src/resolver.dart';
import 'package:tsukuyomi_eval/tsukuyomi_eval.dart';
import 'package:tsukuyomi_source/tsukuyomi_source.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('Sources share cookies for the same site across isolates and reloads', () async {
    final server = await serve(
      body: [1],
      contentType: 'image/png',
      cookies: {'/start': 'id=local; Path=/; HttpOnly', '/renew': 'id=renewed; Path=/'},
    );
    final preferences = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sourceRepositoryProvider.overrideWithValue(_Sources(server.baseUrl)),
        sharedPreferencesProvider.overrideWithValue(preferences),
      ],
    );
    addTearDown(container.dispose);

    Future<IsolateDioHttpSource> load(int id) async {
      final provider = sourceByIdProvider(id);
      final source = await container.read(provider.future) as IsolateDioHttpSource;
      await container.pump();
      expect(container.exists(provider), isFalse);
      expect(container.readProviderElement(sourceCookieSessionProvider).hasListeners, isFalse);
      return source;
    }

    final source = await load(1);
    final first = await source.getImageBytes(const HttpSourceImage(url: '/start'));
    expect(first.responseHeaders['set-cookie'], isNull);
    const page = HttpSourceImage(url: '/next');
    await source.getImageBytes(page);
    final other = await load(2);
    await other.getImageBytes(HttpSourceImage(url: '${server.baseUrl}/renew'));
    final reloaded = await load(1);
    expect(reloaded, isNot(same(source)));
    await reloaded.getImageBytes(page);
    container.read(sourceCookieSessionProvider).clear(Uri.parse(server.baseUrl));
    await source.getImageBytes(page);
    await other.getImageBytes(HttpSourceImage(url: '${server.baseUrl}/next'));
    expect(server.cookies, [null, 'id=local', 'id=local', 'id=renewed', null, null]);
    expect(preferences.getKeys().map(preferences.getString), everyElement('{}'));
  });

  test('Cookies use the final path after relative redirects', () async {
    final server = await serve(
      body: [1],
      contentType: 'image/png',
      cookies: {'/books/2': 'id=books'},
      redirects: {'/start': '/books/1', '/books/1': '2'},
    );
    final source = await loadRequestSource(server.baseUrl, "    throw 'unused';");
    final result = await source.getImageBytes(const HttpSourceImage(url: '/start'));
    expect(result.responseHeaders['set-cookie'], isNull);
    await source.getImageBytes(const HttpSourceImage(url: '/books/3'));
    await source.getImageBytes(const HttpSourceImage(url: '/other'));
    expect(server.cookies, [null, null, null, 'id=books', null]);
  });

  test('A redirect to another host keeps the original session separate', () async {
    final target = await serve(body: [1], contentType: 'image/png', cookies: {'/page': 'id=other; Path=/'});
    final server = await serve(
      body: [1],
      contentType: 'image/png',
      cookies: {'/login': 'id=local; Path=/'},
      redirects: {'/start': 'http://localhost:${target.server.port}/page'},
    );
    final source = await loadRequestSource(server.baseUrl, "    throw 'unused';");
    await source.getImageBytes(const HttpSourceImage(url: '/login'));
    final result = await source.getImageBytes(const HttpSourceImage(url: '/start'));
    expect(result.responseHeaders['set-cookie'], isNull);
    await source.getImageBytes(const HttpSourceImage(url: '/next'));
    expect(target.cookies.single, isNull);
    expect(server.cookies, [null, 'id=local', 'id=local']);
  });

  test('An ordinary error updates the session and explicit cookies take precedence', () async {
    final server = await serve(body: [1], contentType: 'image/png', firstStatusCode: 403, cookies: {'/start': 'id=local; Path=/'});
    final source = await loadRequestSource(server.baseUrl, '''
    await fetchBytes('/explicit', headers: {'cOoKiE': 'id=script'});
    await fetchBytes('/automatic');
    return HttpSourceMangaDetails(url: manga.url, name: manga.name, cover: manga.cover, chapters: <HttpSourceChapter>[]);
''');
    final denied = isA<DioException>().having((e) => e.response?.statusCode, 'status', 403);
    final error = denied.having((e) => e.response?.headers['set-cookie'], 'cookie', isNull);
    await expectLater(source.getImageBytes(const HttpSourceImage(url: '/start')), throwsA(error));
    await source.getMangaDetails(manga);
    expect(server.cookies, [null, 'id=script', 'id=local']);
  });

  test('JSON requests send nested data and merge request headers', () async {
    final server = await serve(body: utf8.encode('{"title":"Chapter"}'), contentType: 'application/json');
    final source = await loadRequestSource(server.baseUrl, '''
    final json = await fetchJson(
      '/search?page=2',
      method: 'POST',
      headers: {'X-Source': 'search'},
      data: {'keyword': '漫画 & +', 'paging': {'page': 2}, 'genres': ['action', 'comedy']},
    );
    return HttpSourceMangaDetails(url: manga.url, name: manga.name, cover: manga.cover, chapters: [HttpSourceChapter(url: '/chapter', name: json['title'])]);
''');
    expect((await source.getMangaDetails(manga)).chapters.single.name, 'Chapter');
    final request = server.requests.single;
    expect(request.method, 'POST');
    expect(request.uri.toString(), '/search?page=2');
    expect(request.headers.contentType?.mimeType, 'application/json');
    expect(request.headers.value('referer'), server.baseUrl);
    expect(request.headers.value('x-source'), 'search');
    expect(jsonDecode(utf8.decode(request.body)), {
      'keyword': '漫画 & +',
      'paging': {'page': 2},
      'genres': ['action', 'comedy'],
    });
  });

  test('HTML requests encode PHP form fields and keep headers local to the request', () async {
    final server = await serve(body: utf8.encode('<h1>Chapter</h1>'), contentType: 'text/html');
    final source = await loadRequestSource(server.baseUrl, '''
    final html = await fetchHtml(
      '/wp-admin/admin-ajax.php',
      method: 'POST',
      headers: {'Content-Type': 'application/x-www-form-urlencoded', 'X-Source': 'chapters'},
      data: {'action': 'manga_get_chapters', 'manga': '42', 'vars[s]': '漫画 & +', 'empty': ''},
    );
    await fetchHtml('/next');
    return HttpSourceMangaDetails(url: manga.url, name: manga.name, cover: manga.cover, chapters: [HttpSourceChapter(url: '/chapter', name: html.querySelector('h1')!.text)]);
''');
    expect((await source.getMangaDetails(manga)).chapters.single.name, 'Chapter');
    expect(server.requests, hasLength(2));
    final request = server.requests.first;
    expect(request.method, 'POST');
    expect(request.uri.path, '/wp-admin/admin-ajax.php');
    expect(request.headers.contentType?.mimeType, 'application/x-www-form-urlencoded');
    expect(request.headers.value('referer'), server.baseUrl);
    expect(request.headers.value('x-source'), 'chapters');
    expect(Uri.splitQueryString(utf8.decode(request.body)), {
      'action': 'manga_get_chapters',
      'manga': '42',
      'vars[s]': '漫画 & +',
      'empty': '',
    });
    final next = server.requests.last;
    expect(next.method, 'GET');
    expect(next.uri.path, '/next');
    expect(next.body, isEmpty);
    expect(next.headers.value('x-source'), 'default');
    expect(next.headers.contentType, isNull);
  });

  test('Byte responses preserve metadata while sending a raw string body', () async {
    final server = await serve(body: [0, 127, 255], contentType: 'image/png');
    final source = await loadRequestSource(server.baseUrl, '''
    final bytes = await fetchBytes(
      '/image',
      method: 'POST',
      headers: {'Content-Type': 'application/x-www-form-urlencoded', 'X-Source': 'image'},
      data: 'token=a%2Bb&empty=',
    );
    return HttpSourceMangaDetails(url: manga.url, name: manga.name, cover: manga.cover, chapters: [HttpSourceChapter(url: bytes.type, name: '\${bytes.statusCode}:\${bytes.data.join(",")}')]);
''');
    final chapter = (await source.getMangaDetails(manga)).chapters.single;
    expect(chapter.url, 'png');
    expect(chapter.name, '200:0,127,255');
    final request = server.requests.single;
    expect(request.method, 'POST');
    expect(request.headers.contentType?.mimeType, 'application/x-www-form-urlencoded');
    expect(request.headers.value('x-source'), 'image');
    expect(utf8.decode(request.body), 'token=a%2Bb&empty=');
  });

  test('The cache reports the final image format and length after repainting', () async {
    const imageMethods = '''
  Future<HttpSourceImageBytes> getImageBytes(HttpSourceImage image) async {
    final bytes = await fetchImageBytes(image);
    return bytes.copyWith(extra: bytes.data.last);
  }

  Future<HttpSourceImageBytes> getRepaintBytes(HttpSourceImageBytes bytes) async {
    return bytes.copyWith(type: 'gif', data: [bytes.extra as int]);
  }
''';
    final server = await serve(body: [1, 2, 3], contentType: 'image/png');
    final source = await loadRequestSource(server.baseUrl, "    throw 'unused';", methods: imageMethods);
    const image = HttpSourceImage(url: '/page.png', extra: 'request parameter');
    await useTemporaryCache();
    final cache = TsukuyomiCacheManager(source, image);
    addTearDown(cache.store.dispose);
    final response = await cache.webHelper.fileFetcher.get(image.url);
    expect(response.fileExtension, '.gif');
    expect(response.contentLength, 1);
    expect(await response.content.expand((chunk) => chunk).toList(), [3]);
    expect(server.requests, hasLength(1));
  });

  test('Repainting a corrupt page propagates the image decoding error', () async {
    const imageMethods = '''
  Future<HttpSourceImageBytes> getRepaintBytes(HttpSourceImageBytes bytes) async {
    await resolveImageBytes(bytes.data);
    return bytes;
  }
''';
    final server = await serve(body: [1, 2, 3], contentType: 'image/png');
    final source = await loadRequestSource(server.baseUrl, "    throw 'unused';", methods: imageMethods);
    await expectLater(source.getRepaintedImageBytes(const HttpSourceImage(url: '/page.png')), throwsException);
  });

  test('Default image requests pass the page metadata to repainting', () async {
    final server = await serve(body: [0, 1], contentType: 'image/png');
    final source = await loadRequestSource(server.baseUrl, "    throw 'unused';");
    for (final extra in [
      null,
      false,
      'seed',
      [1, 0],
    ]) {
      final imageBytes = await source.getImageBytes(HttpSourceImage(url: '/page.png', extra: extra));
      expect(imageBytes.type, 'png');
      expect(imageBytes.data, [0, 1]);
      expect(imageBytes.statusCode, 200);
      expect(imageBytes.extra, extra);
      expect(await source.getRepaintBytes(imageBytes), same(imageBytes));
    }
    expect(server.requests, hasLength(4));
  });

  test('Image requests can choose the repaint metadata and HTTP options', () async {
    const imageMethods = '''
  Future<HttpSourceImageBytes> getImageBytes(HttpSourceImage image) {
    return fetchImageBytes(
      HttpSourceImage(url: image.url, extra: image.url == '/raw' ? null : 'new seed'),
      method: 'POST',
      headers: {'X-Source': 'page'},
      data: 'body',
    );
  }
''';
    final server = await serve(body: [0, 1], contentType: 'image/png');
    final source = await loadRequestSource(server.baseUrl, "    throw 'unused';", methods: imageMethods);
    final replaced = await source.getImageBytes(const HttpSourceImage(url: '/page', extra: 'original'));
    final cleared = await source.getImageBytes(const HttpSourceImage(url: '/raw', extra: 'original'));
    expect(replaced.extra, 'new seed');
    expect(cleared.extra, isNull);
    expect(server.requests.map((request) => request.uri.path), ['/page', '/raw']);
    for (final request in server.requests) {
      expect(request.method, 'POST');
      expect(request.headers.value('x-source'), 'page');
      expect(utf8.decode(request.body), 'body');
    }
  });

  test('Protobuf responses accept binary request bodies and request headers', () async {
    final server = await serve(body: [8, 42], contentType: 'application/x-protobuf');
    final source = await loadRequestSource(server.baseUrl, '''
    final proto = await fetchProto(
      '/viewer',
      {'id': SourceProtoField.optionalInt32(1)},
      method: 'POST',
      headers: {'Content-Type': 'application/x-protobuf', 'X-Source': 'viewer'},
      data: Uint8List.fromList([8, 7]),
    );
    return HttpSourceMangaDetails(url: manga.url, name: manga.name, cover: manga.cover, chapters: [HttpSourceChapter(url: '/chapter', name: proto.get('id').toString())]);
''');
    expect((await source.getMangaDetails(manga)).chapters.single.name, '42');
    final request = server.requests.single;
    expect(request.method, 'POST');
    expect(request.headers.contentType?.mimeType, 'application/x-protobuf');
    expect(request.headers.value('referer'), server.baseUrl);
    expect(request.headers.value('x-source'), 'viewer');
    expect(request.body, [8, 7]);
  });

  test('A Protobuf response triggers the header replacement callback only once', () async {
    const methods = '''
  int checks = 0;
  Future<Map<String, String>> getReplaceHeaders(dynamic response) async {
    checks++;
    return <String, String>{};
  }
''';
    final server = await serve(body: [8, 42], contentType: 'application/x-protobuf');
    final source = await loadRequestSource(server.baseUrl, '''
    await fetchProto('/viewer', {'id': SourceProtoField.optionalInt32(1)});
    final chapter = HttpSourceChapter(url: '/chapter', name: checks.toString());
    return HttpSourceMangaDetails(url: manga.url, name: manga.name, cover: manga.cover, chapters: [chapter]);
''', methods: methods);
    expect((await source.getMangaDetails(manga)).chapters.single.name, '1');
    expect(server.requests, hasLength(1));
  });

  test('Reusing a Dio client keeps its interceptors and installs the source interceptors once', () async {
    final server = await serve(body: [8, 42], contentType: 'application/x-protobuf');
    final source = await loadRequestSource(server.baseUrl, "    throw 'unused';", retry: true);
    final preserved = await compute((IsolateDioHttpSource source) async {
      final client = Dio(BaseOptions(baseUrl: source.baseUrl));
      final existing = InterceptorsWrapper();
      client.interceptors.add(existing);
      await source.fetchBytes('/bytes', client: client);
      final interceptors = client.interceptors.toList();
      await source.fetchProto('/proto', {}, client: client);
      client.close();
      return interceptors.contains(existing) && listEquals(interceptors, client.interceptors);
    }, source);
    expect(preserved, isTrue);
    expect(server.requests.map((request) => request.uri.path), ['/bytes', '/bytes', '/proto', '/proto']);
  });

  test('Existing GET and bodyless POST and PUT requests keep their behavior', () async {
    final server = await serve(body: [], contentType: 'application/octet-stream');
    final source = await loadRequestSource(server.baseUrl, '''
    await fetchBytes('/get');
    await fetchBytes('/post', method: 'POST');
    await fetchProto('/put', {}, method: 'PUT');
    return HttpSourceMangaDetails(url: manga.url, name: manga.name, cover: manga.cover, chapters: <HttpSourceChapter>[]);
''');
    expect((await source.getMangaDetails(manga)).chapters, isEmpty);
    expect(server.requests.map((request) => request.method), ['GET', 'POST', 'PUT']);
    expect(server.requests.every((request) => request.body.isEmpty), isTrue);
  });

  for (final status in [200, 403]) {
    test('Verification responses ($status) stop before JSON parsing and script retries', () async {
      final server = await serve(
        body: utf8.encode('<html>verification</html>'),
        contentType: 'text/html',
        firstStatusCode: status,
        headers: {'cf-mitigated': 'challenge'},
        cookies: {'/search': 'id=updated; Path=/'},
      );
      final source = await loadRequestSource(server.baseUrl, '''
    await fetchJson('/search?token=private');
    throw 'unexpected success';
''', retry: true);
      final verification = isA<SourceVerificationRequired>().having((e) => e.requestOptions.path, 'site', server.baseUrl);
      await expectLater(source.getMangaDetails(manga), throwsA(verification.having((e) => e.response, 'response', isNull)));
      final session = await source.cookies!.read(Uri.parse(server.baseUrl));
      expect(session.header, 'id=updated');
      expect(server.requests, hasLength(1));
    });
  }

  test('Verification after redirects keeps the original request origin', () async {
    final site = await serve(
      body: utf8.encode('<html>verification</html>'),
      contentType: 'text/html',
      redirects: {'/next': '/verify?token=private'},
      headers: {'cf-mitigated': 'challenge'},
    );
    final server = await serve(body: [], contentType: 'text/html', redirects: {'/page': '${site.baseUrl}/next'});
    final source = await loadRequestSource(server.baseUrl, "    throw 'unused';", retry: true);
    final verification = isA<SourceVerificationRequired>().having((e) => e.requestOptions.path, 'site', server.baseUrl);
    await expectLater(source.getImageBytes(const HttpSourceImage(url: '/page')), throwsA(verification));
    expect(server.requests, hasLength(1));
    expect(site.requests.map((request) => request.uri.path), ['/next', '/verify']);
  });

  test('A plain 403 preserves the original HTTP error', () async {
    final server = await serve(body: utf8.encode('<html>forbidden</html>'), contentType: 'text/html', firstStatusCode: 403);
    final source = await loadRequestSource(server.baseUrl, "    throw 'unused';");
    await source.cookies!.save(Uri.parse(server.baseUrl), 0, ['id=local; Path=/']);
    final forbidden = isA<DioException>().having((e) => e.response?.statusCode, 'status', 403);
    final error = forbidden.having((e) => e.requestOptions.headers['cookie'], 'cookie', isNull);
    await expectLater(source.getImageBytes(const HttpSourceImage(url: '/page.png')), throwsA(error));
    expect(server.cookies.single, 'id=local');
  });

  for (final contentType in ['application/json', 'application/x-www-form-urlencoded']) {
    test('Header replacement retries retain $contentType request bodies', () async {
      final server = await serve(
        body: utf8.encode('{"title":"Chapter"}'),
        contentType: 'application/json',
        firstStatusCode: 401,
        cookies: {'/chapters': 'id=renewed; Path=/'},
      );
      final source = await loadRequestSource(server.baseUrl, '''
    final json = await fetchJson(
      '/chapters',
      method: 'POST',
      headers: {'Content-Type': '$contentType', 'X-Source': 'retry'},
      data: {'manga': '42', 'keyword': '漫画 & +'},
    );
    return HttpSourceMangaDetails(url: manga.url, name: manga.name, cover: manga.cover, chapters: [HttpSourceChapter(url: '/chapter', name: json['title'])]);
''', retry: true);
      await source.cookies!.save(Uri.parse(server.baseUrl), 0, ['id=old; Path=/']);
      expect((await source.getMangaDetails(manga)).chapters.single.name, 'Chapter');
      expect(server.requests, hasLength(2));
      final first = server.requests.first;
      final second = server.requests.last;
      expect(second.method, 'POST');
      expect(second.uri, first.uri);
      expect(second.body, first.body);
      expect(second.body, isNotEmpty);
      expect(second.headers.contentType?.mimeType, contentType);
      expect(second.headers.value('x-source'), 'retry');
      expect(first.headers.value('authorization'), isNull);
      expect(second.headers.value('authorization'), 'Bearer renewed');
      expect(server.cookies, ['id=old', 'id=renewed']);
    });
  }
}

final manga = HttpSourceManga(url: '/manga', name: 'Manga', cover: '');

Future<void> useTemporaryCache() async {
  final directory = await Directory.systemTemp.createTemp('tsukuyomi-cache-');
  final paths = PathProviderPlatform.instance;
  final factory = databaseFactoryOrNull;
  PathProviderPlatform.instance = _CachePaths(directory.path);
  databaseFactoryOrNull = _CacheDatabaseFactory(directory.path);
  addTearDown(() async {
    PathProviderPlatform.instance = paths;
    databaseFactoryOrNull = factory;
    await directory.delete(recursive: true);
  });
}

class _CachePaths extends PathProviderPlatform {
  _CachePaths(this.path);

  final String path;

  @override
  Future<String> getApplicationSupportPath() async => path;

  @override
  Future<String> getTemporaryPath() async => path;
}

class _CacheDatabaseFactory extends Fake implements SqfliteDatabaseFactory {
  _CacheDatabaseFactory(this.path);

  final String path;

  @override
  Future<String> getDatabasesPath() async => path;

  @override
  Future<Database> openDatabase(String path, {OpenDatabaseOptions? options}) async => _CacheDatabase();
}

class _CacheDatabase extends Fake implements Database {
  @override
  Future<void> close() async {}
}

class _Sources extends Fake implements SourceRepository {
  _Sources(this.baseUrl);

  final String baseUrl;

  @override
  Future<DatabaseSource> querySourceOrNull(int sourceId) async {
    final script = requestScript(sourceId == 1 ? baseUrl : 'https://other.test', "    throw 'unused';");
    return DatabaseSource(id: sourceId, name: 'Example', source: base64.encode(utf8.encode(script)));
  }
}

String requestScript(String baseUrl, String request, {bool retry = false, String methods = ''}) {
  final replacement = retry
      ? '''
  Future<Map<String, String>> getReplaceHeaders(dynamic response) async {
    return {'Authorization': 'Bearer renewed'};
  }
'''
      : '';
  return '''
import 'dart:typed_data';
import 'package:tsukuyomi_source/tsukuyomi_source.dart';

class TsukuyomiSource extends HttpSource {
  final String name = 'Example';
  final String baseUrl = '$baseUrl';

  Map<String, String> getRequestHeaders() => {'Referer': baseUrl, 'X-Source': 'default'};

$replacement
$methods

  Future<HttpSourceMangaDetails> getMangaDetails(HttpSourceManga manga) async {
$request
  }

  Future<HttpSourceMangaEntries> getMangaEntries(HttpSourceQuery query) => throw 'unused';
  Future<HttpSourceChapterImages> getChapterImages(HttpSourceChapter chapter) => throw 'unused';
}
''';
}

Future<IsolateDioHttpSource> loadRequestSource(String baseUrl, String request, {bool retry = false, String methods = ''}) async {
  final script = requestScript(baseUrl, request, retry: retry, methods: methods);
  final source = '$script\nmain() => TsukuyomiSource();';
  final resolved = await resolve(source, [...dartLibraries, ...evalLibraries]);
  final errors = resolved.errors.where((error) => error.errorCode.errorSeverity.name == 'ERROR');
  expect(errors.map((error) => error.message), isEmpty);
  final instance = await eval(source, libraries: evalLibraries) as ObjInstance;
  final session = SourceCookieSession();
  addTearDown(session.dispose);
  return IsolateDioHttpSource(delegate: instance, preferences: await SharedPreferences.getInstance(), cookies: session.clientFor(baseUrl));
}

Future<RequestServer> serve({
  required List<int> body,
  required String contentType,
  int? firstStatusCode,
  Map<String, String> headers = const {},
  Map<String, String> cookies = const {},
  Map<String, String> redirects = const {},
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final result = RequestServer(server);
  final subscription = server.listen((request) async {
    final data = await request.fold(<int>[], (data, chunk) => data..addAll(chunk));
    result.requests.add((method: request.method, uri: request.uri, headers: request.headers, body: data));
    if (cookies[request.uri.path] case final cookie?) request.response.headers.add('set-cookie', cookie);
    if (redirects[request.uri.path] case final location?) {
      await request.response.redirect(Uri.parse(location));
      return;
    }
    request.response.statusCode = result.requests.length == 1 ? firstStatusCode ?? 200 : 200;
    headers.forEach(request.response.headers.set);
    request.response.headers.contentType = ContentType.parse(contentType);
    request.response.contentLength = body.length;
    request.response.add(body);
    await request.response.close();
  });
  addTearDown(() async {
    await server.close(force: true);
    await subscription.cancel();
  });
  return result;
}

class RequestServer {
  RequestServer(this.server);

  final HttpServer server;

  final List<({String method, Uri uri, HttpHeaders headers, List<int> body})> requests = [];

  String get baseUrl => 'http://127.0.0.1:${server.port}';

  Iterable<String?> get cookies => requests.map((request) => request.headers.value('cookie'));
}
