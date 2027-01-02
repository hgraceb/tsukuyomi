import 'dart:io';

extension on String {
  bool matchesDomain(String domain) => this == domain || endsWith('.$domain');
}

/// 应用运行期间的图源 Cookie 存储
class SourceCookieStore {
  final _hosts = <String>{};
  final _generations = <String, int>{};
  final _values = <({String domain, String path, String name}), Cookie>{};

  /// 图源主机限定响应可以设置 Cookie 的父域范围
  void addSite(Uri uri) => _hosts.add(uri.host);

  /// 获取请求可用的 Cookie 和当前站点的清除次数
  ({String? header, int generation}) read(Uri uri) {
    return (header: _header(uri), generation: _generations[uri.host] ??= 0);
  }

  /// 保存响应中的 Cookie，忽略清除前发出的请求
  void save(Uri uri, int generation, List<String> headers) {
    if ((_generations[uri.host] ?? 0) != generation) return;
    final site = _site(uri);
    final now = DateTime.now();
    for (final header in headers) {
      final Cookie cookie;
      try {
        cookie = Cookie.fromSetCookieValue(header);
      } on Exception {
        // 单个无效的 Set-Cookie 不影响其他响应头
        continue;
      }

      final domain = cookie.domain?.toLowerCase().replaceFirst(RegExp(r'^\.'), '') ?? uri.host;
      if (!domain.matchesDomain(site) || !uri.host.matchesDomain(domain)) continue;
      if (cookie.secure && uri.scheme != 'https') continue;

      final path = cookie.path?.startsWith('/') == true ? cookie.path! : _defaultPath(uri.path);
      final key = (domain: domain, path: path, name: cookie.name);
      if (cookie.maxAge case final seconds?) {
        cookie.expires = now.add(Duration(seconds: seconds));
      }
      if (cookie.expires?.isAfter(now) == false) {
        _values.remove(key);
      } else {
        _values[key] = cookie;
      }
    }
  }

  /// 清除当前站点及其子域的 Cookie
  void clear(Uri uri) {
    final site = _site(uri);
    _generations.updateAll((host, generation) => host.matchesDomain(site) ? generation + 1 : generation);
    _values.removeWhere((key, _) => key.domain.matchesDomain(site));
  }

  String _site(Uri uri) {
    var site = uri.host;
    for (final host in _hosts) {
      if (site.matchesDomain(host)) site = host;
    }
    return site;
  }

  String? _header(Uri uri) {
    final now = DateTime.now();
    _values.removeWhere((_, cookie) => cookie.expires?.isAfter(now) == false);
    final matches = _values.entries.where((entry) {
      final cookie = entry.value;
      if (cookie.secure && uri.scheme != 'https') return false;
      final domain = entry.key.domain;
      final matchesHost = cookie.domain == null ? uri.host == domain : uri.host.matchesDomain(domain);
      if (!matchesHost) return false;
      final path = entry.key.path;
      return path == '/' || uri.path == path || uri.path.startsWith(path.endsWith('/') ? path : '$path/');
    });
    final sorted = matches.toList()..sort((a, b) => b.key.path.length.compareTo(a.key.path.length));
    if (sorted.isEmpty) return null;
    return sorted.map((entry) => '${entry.value.name}=${entry.value.value}').join('; ');
  }

  String _defaultPath(String path) {
    final index = path.lastIndexOf('/');
    return index <= 0 ? '/' : path.substring(0, index);
  }
}
