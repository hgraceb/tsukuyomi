extension UrlExtension on String {
  /// 解析有效的 HTTP 或 HTTPS 网址
  Uri? get _httpUri {
    try {
      final uri = Uri.parse(this);
      if (uri.host.isEmpty) return null;
      if (uri.scheme != 'http' && uri.scheme != 'https') return null;
      final port = uri.port;
      if (port < 0 || port > 65535) return null;
      return uri;
    } on FormatException {
      return null;
    }
  }

  /// 请求目标网址时可发送的来源地址
  String? refererFor(String targetUrl) {
    final source = _httpUri, target = targetUrl._httpUri;
    if (source == null || target == null) return null;
    if (source.scheme == 'https' && target.scheme == 'http') return null;
    return source.origin;
  }
}
