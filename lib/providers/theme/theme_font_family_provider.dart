import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:tsukuyomi/l10n/l10n.dart';

part 'theme_font_family_provider.g.dart';

/// 主题字体
@Riverpod(keepAlive: true)
class ThemeFontFamily extends _$ThemeFontFamily with WidgetsBindingObserver {
  @override
  String? build() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.windows) return null;
    final binding = WidgetsBinding.instance;
    binding.addObserver(this);
    ref.onDispose(() => binding.removeObserver(this));
    return _resolveFontFamily(binding.platformDispatcher.locales);
  }

  @override
  void didChangeLocales(List<Locale>? locales) => state = _resolveFontFamily(locales);

  String? _resolveFontFamily(List<Locale>? locales) {
    final resolved = basicLocaleListResolution(locales, TsukuyomiLocalizations.supportedLocales);
    final locale = locales?.where((locale) => locale.languageCode == resolved.languageCode).firstOrNull ?? resolved;
    return switch ((locale.languageCode, locale.scriptCode, locale.countryCode)) {
      ('zh', 'Hans', _) || ('zh', null, 'CN' || 'SG' || 'MY') => 'Microsoft YaHei UI', // 简体中文
      _ => null,
    };
  }
}
