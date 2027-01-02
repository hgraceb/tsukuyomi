import 'dart:io';

import 'package:dio/dio.dart';
import 'package:tsukuyomi/source/network/source_cookie_session.dart';

/// 读取和保存图源请求的 Cookie
class SourceCookieInterceptor extends Interceptor {
  SourceCookieInterceptor(this._cookies);

  final SourceCookieClient _cookies;

  /// 请求发出时的清除次数及 Cookie 是否由宿主添加
  final _requests = Expando<({int generation, bool added})>();

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    final snapshot = await _cookies.read(options.uri);
    final added = snapshot.header != null && !options.headers.containsKey(HttpHeaders.cookieHeader);
    if (added) options.headers[HttpHeaders.cookieHeader] = snapshot.header;
    _requests[options] = (generation: snapshot.generation, added: added);
    handler.next(options);
  }

  @override
  Future<void> onResponse(Response response, ResponseInterceptorHandler handler) async {
    await _save(response.requestOptions, response);
    handler.next(response);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    await _save(err.requestOptions, err.response);
    handler.next(err);
  }

  Future<void> _save(RequestOptions options, Response? response) async {
    final request = _requests[options];
    // 重试时重新读取会话，保留脚本指定的 Cookie
    if (request?.added == true) options.headers.remove(HttpHeaders.cookieHeader);
    if (response == null) return;
    final headers = response.headers.map.remove(HttpHeaders.setCookieHeader);
    if (headers == null || request == null) return;

    final uri = response.redirects.fold(options.uri, (uri, redirect) => uri.resolveUri(redirect.location));
    if (uri.host != options.uri.host) return;
    await _cookies.save(uri, request.generation, headers, baseHost: Uri.parse(options.baseUrl).host);
  }
}
