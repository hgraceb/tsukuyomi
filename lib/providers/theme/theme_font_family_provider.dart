import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:tsukuyomi/l10n/l10n.dart';

part 'theme_font_family_provider.g.dart';

/// 启动时的主题字体
@Riverpod(keepAlive: true)
String? themeFontFamily(ThemeFontFamilyRef ref) {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.windows) return null;
  final locales = WidgetsBinding.instance.platformDispatcher.locales;
  final resolved = basicLocaleListResolution(locales, TsukuyomiLocalizations.supportedLocales);
  final locale = locales.where((locale) => locale.languageCode == resolved.languageCode).firstOrNull ?? resolved;
  return switch ((locale.languageCode, locale.scriptCode, locale.countryCode)) {
    ('zh', 'Hans', _) || ('zh', null, 'CN' || 'SG' || 'MY') => 'Microsoft YaHei UI', // 简体中文
    _ => null,
  };
}
