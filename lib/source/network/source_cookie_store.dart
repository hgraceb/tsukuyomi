import 'dart:io';

extension on String {
  bool matchesDomain(String domain) => this == domain || endsWith('.$domain');
}

/// 单个图源在应用运行期间的 Cookie 存储
class SourceCookieStore {
  SourceCookieStore(String baseUrl) : _host = Uri.parse(baseUrl).host;

  final String _host;
  final _sites = <String, _SiteCookies>{};

  /// 获取请求可用的 Cookie 和当前站点的清除次数
  ({String? header, int generation}) read(Uri uri) {
    final cookies = _sites[_site(uri)];
    return (header: cookies?.header(uri), generation: cookies?.generation ?? 0);
  }

  /// 保存响应中的 Cookie，忽略清除前发出的请求
  void save(Uri uri, int generation, List<String> headers) {
    final site = _site(uri);
    final cookies = _sites[site] ??= _SiteCookies();
    if (cookies.generation == generation) cookies.save(site, uri, headers);
  }

  /// 清除当前站点的 Cookie
  void clear(Uri uri) {
    final cookies = _sites[_site(uri)] ??= _SiteCookies();
    cookies.generation++;
    cookies.values.clear();
  }

  /// 图源主机和子域归为同一站点，其他主机独立存储
  String _site(Uri uri) => uri.host.matchesDomain(_host) ? _host : uri.host;
}

class _SiteCookies {
  int generation = 0;
  final values = <({String domain, String path, String name}), Cookie>{};

  void save(String site, Uri uri, List<String> headers) {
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
        values.remove(key);
      } else {
        values[key] = cookie;
      }
    }
  }

  String? header(Uri uri) {
    final now = DateTime.now();
    values.removeWhere((_, cookie) => cookie.expires?.isAfter(now) == false);
    final matches = values.entries.where((entry) {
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
