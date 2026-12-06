import 'package:flutter/material.dart';
import 'package:tsukuyomi/core/core.dart';

/// 主题配置
class TsukuyomiTheme {
  TsukuyomiTheme(TsukuyomiThemeConfig themeConfig, {String? fontFamily}) {
    final colorScheme = themeConfig.colorScheme;
    const buttonStyle = ButtonStyle(
      textStyle: WidgetStatePropertyAll(
        TextStyle(
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
    themeData = ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      fontFamily: fontFamily,
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        shape: CircleBorder(),
      ),
      iconButtonTheme: const IconButtonThemeData(
        style: ButtonStyle(tapTargetSize: MaterialTapTargetSize.padded),
      ),
      cardColor: themeConfig.card,
      cardTheme: CardThemeData(
        elevation: 0,
        color: themeConfig.card,
        clipBehavior: Clip.none,
        margin: const EdgeInsets.all(4.0),
        shape: RoundedRectangleBorder(
          side: BorderSide(color: colorScheme.outlineVariant),
          borderRadius: const BorderRadius.all(Radius.circular(8.0)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        surfaceTintColor: colorScheme.surfaceTint, // [_NavigationBarDefaultsM3.surfaceTintColor]
      ),
      sliderTheme: SliderThemeData(
        inactiveTrackColor: colorScheme.primary.withValues(alpha: 0.24), // [_SliderDefaultsM2.inactiveTrackColor]
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: 16.0), // [_LisTileDefaultsM2.contentPadding]
      ),
      filledButtonTheme: const FilledButtonThemeData(
        style: buttonStyle,
      ),
      elevatedButtonTheme: const ElevatedButtonThemeData(
        style: buttonStyle,
      ),
      outlinedButtonTheme: const OutlinedButtonThemeData(
        style: buttonStyle,
      ),
      segmentedButtonTheme: const SegmentedButtonThemeData(
        style: buttonStyle,
      ),
    );
  }

  /// 主题数据
  late final ThemeData themeData;
}
