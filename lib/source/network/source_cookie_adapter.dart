import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:tsukuyomi/source/network/source_cookie_session.dart';

/// 按每次请求的实际网址读写图源 Cookie
class SourceCookieAdapter implements HttpClientAdapter {
  SourceCookieAdapter(this._adapter, this._cookies);

  final HttpClientAdapter _adapter;
  final SourceCookieClient _cookies;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    // 自动跳转会丢失中间响应的 Set-Cookie，也无法按新路径重新匹配
    var request = options.copyWith(followRedirects: false);
    final redirects = <RedirectRecord>[];
    while (true) {
      final response = await _fetch(request, requestStream, cancelFuture);
      final location = response.headers[HttpHeaders.locationHeader]?.firstOrNull;
      if (!options.followRedirects || !response.isRedirect || location == null) {
        if (redirects.isNotEmpty) response.redirects = redirects;
        return response;
      }

      await response.stream.listen(null).cancel();
      if (redirects.length >= options.maxRedirects) {
        throw RedirectException('Redirect limit exceeded', []);
      }
      final uri = request.uri;
      final target = uri.resolve(location);
      final toGet = request.method == 'POST' && response.statusCode == HttpStatus.seeOther;
      final method = toGet ? 'GET' : request.method;
      redirects.add(RedirectRecord(response.statusCode, method, target));
      request = request.copyWith(method: method, path: target.toString(), queryParameters: {});
      requestStream = null;
      request.headers
        ..remove(HttpHeaders.contentLengthHeader)
        ..remove(HttpHeaders.transferEncodingHeader);
      if (uri.origin != target.origin) {
        request.headers
          ..remove(HttpHeaders.cookieHeader)
          ..remove(HttpHeaders.authorizationHeader)
          ..remove(HttpHeaders.proxyAuthorizationHeader)
          ..remove(HttpHeaders.hostHeader);
      }
    }
  }

  Future<ResponseBody> _fetch(RequestOptions request, Stream<Uint8List>? stream, Future<void>? cancelFuture) async {
    final uri = request.uri;
    final snapshot = await _cookies.read(uri);
    final explicit = request.headers.containsKey(HttpHeaders.cookieHeader);
    if (!explicit && snapshot.header != null) request.headers[HttpHeaders.cookieHeader] = snapshot.header;
    final ResponseBody response;
    try {
      response = await _adapter.fetch(request, stream, cancelFuture);
    } finally {
      // 不把自动添加的 Cookie 留给脚本重试或下一跳
      if (!explicit) request.headers.remove(HttpHeaders.cookieHeader);
    }
    final headers = Headers.fromMap(response.headers);
    final cookies = headers.map.remove(HttpHeaders.setCookieHeader);
    response.headers = headers.map;
    if (cookies != null) {
      try {
        await _cookies.save(uri, snapshot.generation, cookies);
      } catch (_) {
        await response.stream.listen(null).cancel();
        rethrow;
      }
    }
    return response;
  }

  @override
  void close({bool force = false}) => _adapter.close(force: force);
}
