import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ChangeNotifierProvider;
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:tsukuyomi/core/core.dart';
import 'package:tsukuyomi/l10n/l10n.dart';
import 'package:tsukuyomi/providers/providers.dart';

part 'theme_data_provider.freezed.dart';

part 'theme_data_provider.g.dart';

/// 保留界面语言对应的系统脚本和地区
final _themeLocaleProvider = ChangeNotifierProvider(
  (ref) => LocalizationsResolver(
    supportedLocales: TsukuyomiLocalizations.supportedLocales,
    localeListResolutionCallback: (locales, supported) {
      final locale = basicLocaleListResolution(locales, supported);
      return locales?.where((value) => value.languageCode == locale.languageCode).firstOrNull ?? locale;
    },
  ),
);

String? _fontFamily(ThemeDataRef ref) {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.windows) return null;
  final locale = ref.watch(_themeLocaleProvider).locale;
  return switch ((locale.languageCode, locale.scriptCode, locale.countryCode)) {
    ('zh', 'Hans', _) || ('zh', null, 'CN' || 'SG' || 'MY') => 'Microsoft YaHei UI',
    _ => null,
  };
}

@Riverpod(keepAlive: true)
ThemeInfo themeData(ThemeDataRef ref) {
  final themePreferences = ref.watch(themePreferenceProvider);
  final themePredefined = ref.watch(themePredefinedProvider);
  final lightThemeConfig = themePredefined[0];
  final darkThemeConfig = themePredefined[0];
  final fontFamily = _fontFamily(ref);

  return ThemeInfo(
    themeMode: themePreferences.themeMode,
    lightTheme: TsukuyomiTheme(lightThemeConfig, fontFamily: fontFamily).themeData,
    darkTheme: TsukuyomiTheme(darkThemeConfig, fontFamily: fontFamily).themeData,
    // TODO 根据主题配置动态计算状态栏和导航栏图标的明暗度
    systemUiOverlayStyle: const SystemUiOverlayStyle(
      // 透明显示系统状态栏
      statusBarColor: Colors.transparent,
      // 透明显示系统导航栏
      systemNavigationBarColor: Colors.transparent,
    ),
  );
}

@freezed
class ThemeInfo with _$ThemeInfo {
  const factory ThemeInfo({
    required ThemeMode themeMode,
    required ThemeData lightTheme,
    required ThemeData darkTheme,
    required SystemUiOverlayStyle systemUiOverlayStyle,
  }) = _ThemeInfo;
}
