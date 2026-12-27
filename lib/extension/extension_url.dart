extension UrlExtension on String {
  /// HTTP 或 HTTPS 网址
  Uri? get httpUri {
    final uri = Uri.tryParse(this);
    if (uri == null || uri.host.isEmpty) return null;
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    return uri;
  }

  /// HTTP 或 HTTPS 网址的源地址
  String? get httpOrigin => httpUri?.origin;
}
