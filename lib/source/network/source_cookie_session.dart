import 'dart:isolate';

import 'package:tsukuyomi/source/network/source_cookie_store.dart';

/// 在宿主 isolate 中管理图源共享的 Cookie
class SourceCookieSession {
  SourceCookieSession() {
    _port.listen(_handle);
  }

  final _port = ReceivePort();
  final _store = SourceCookieStore();

  /// 记录站点范围，图源调用时只传递通信端口
  SourceCookieClient clientFor(String baseUrl) {
    _store.addSite(Uri.parse(baseUrl));
    return SourceCookieClient._(_port.sendPort);
  }

  void clear(Uri uri) => _store.clear(uri);

  void dispose() => _port.close();

  void _handle(dynamic message) {
    final (SendPort reply, Uri uri, int? generation, List<String> headers) = message;
    try {
      if (generation == null) return reply.send(_store.read(uri));
      _store.save(uri, generation, headers);
      reply.send(null);
    } catch (_) {
      // 让请求方收到失败通知，避免异常携带原始 Cookie
      reply.send(StateError('Failed to access source cookies'));
    }
  }
}

/// 从图源 isolate 读写宿主的 Cookie
class SourceCookieClient {
  const SourceCookieClient._(this._port);

  final SendPort _port;

  Future<({String? header, int generation})> read(Uri uri) => _send(uri, null, const []);

  Future<void> save(Uri uri, int generation, List<String> headers) => _send(uri, generation, headers);

  Future<T> _send<T>(Uri uri, int? generation, List<String> headers) async {
    final reply = ReceivePort();
    try {
      final target = uri.replace(userInfo: '', query: '', fragment: '');
      _port.send((reply.sendPort, target, generation, headers));
      final result = await reply.first.timeout(const Duration(seconds: 15));
      if (result is StateError) throw result;
      return result as T;
    } finally {
      reply.close();
    }
  }
}
