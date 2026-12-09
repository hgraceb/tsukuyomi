extension UrlExtension on String {
  /// 解析 HTTP 或 HTTPS 网址
  Uri? get _httpUri {
    final uri = Uri.tryParse(this);
    if (uri == null || uri.host.isEmpty) return null;
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    return uri;
  }

  /// 请求目标网址时可发送的来源地址
  String? refererFor(String targetUrl) {
    final source = _httpUri, target = targetUrl._httpUri;
    if (source == null || target == null) return null;
    if (source.scheme == 'https' && target.scheme == 'http') return null;
    return source.origin;
  }
}
