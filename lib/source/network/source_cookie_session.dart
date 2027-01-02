import 'dart:isolate';

import 'package:cookie_jar/cookie_jar.dart';

extension on String {
  bool matchesDomain(String domain) => this == domain || endsWith('.$domain');
}

/// 在宿主 isolate 中管理图源共享的 Cookie
class SourceCookieSession {
  SourceCookieSession() {
    _port.listen(_handle);
  }

  final _port = ReceivePort();
  final _jar = CookieJar();
  final _generations = <String, int>{};

  /// 图源调用时只传递通信端口
  late final client = SourceCookieClient._(_port.sendPort);

  Future<String?> _header(Uri uri) async {
    final cookies = await _jar.loadForRequest(uri);
    // CookieJar 匹配路径时忽略大小写
    final matches = cookies.where((cookie) => cookie.path == '/' || uri.path.startsWith(cookie.path!));
    if (matches.isEmpty) return null;
    return matches.map((cookie) => '${cookie.name}=${cookie.value}').join('; ');
  }

  Future<void> _handle(dynamic message) async {
    final (SendPort reply, Uri uri, int? generation, List<Cookie> cookies) = message;
    try {
      final current = _generations[uri.host] ??= 0;
      if (generation == null) {
        reply.send((header: await _header(uri), generation: current));
      } else {
        if (generation == current) await _jar.saveFromResponse(uri, cookies);
        reply.send(null);
      }
    } catch (_) {
      // 让请求方收到失败通知，避免异常携带原始 Cookie
      reply.send(StateError('Failed to access source cookies'));
    }
  }

  /// 清除指定站点及其子域的 Cookie，忽略清除前发出的请求
  Future<void> clear(Uri site) async {
    final hosts = _generations.keys.where((host) => host.matchesDomain(site.host));
    await Future.wait(
      hosts.map((host) {
        _generations[host] = _generations[host]! + 1;
        return _jar.delete(site.replace(host: host), true);
      }),
    );
  }

  void dispose() => _port.close();
}

/// 从图源 isolate 读写宿主的 Cookie
class SourceCookieClient {
  const SourceCookieClient._(this._port);

  final SendPort _port;

  Future<T> _send<T>(Uri uri, int? generation, List<Cookie> cookies) async {
    final reply = ReceivePort();
    try {
      final target = uri.replace(userInfo: '', query: '', fragment: '');
      _port.send((reply.sendPort, target, generation, cookies));
      final result = await reply.first.timeout(const Duration(seconds: 15));
      if (result is StateError) throw result;
      return result as T;
    } finally {
      reply.close();
    }
  }

  Future<({String? header, int generation})> read(Uri uri) => _send(uri, null, const []);

  Future<void> save(Uri uri, int generation, List<String> headers, {String? baseHost}) async {
    final cookies = <Cookie>[];
    for (final header in headers) {
      final Cookie cookie;
      try {
        cookie = Cookie.fromSetCookieValue(header);
      } on Exception {
        continue;
      }
      // 仅允许向图源基址范围内的父域写入 Cookie
      final domain = cookie.domain?.toLowerCase().replaceFirst(RegExp(r'^\.'), '') ?? uri.host;
      if (domain != uri.host && !domain.matchesDomain(baseHost ?? uri.host)) continue;
      // 带 Domain 的 Cookie 也沿用请求目录，__Host- 必须由站点显式声明根路径
      if (cookie.path?.startsWith('/') != true && !cookie.name.toLowerCase().startsWith('__host-')) {
        final slash = uri.path.lastIndexOf('/');
        cookie.path = slash <= 0 ? '/' : uri.path.substring(0, slash);
      }
      if (cookie.maxAge != null) cookie.expires = null;
      cookies.add(cookie);
    }
    if (cookies.isNotEmpty) await _send<void>(uri, generation, cookies);
  }
}
