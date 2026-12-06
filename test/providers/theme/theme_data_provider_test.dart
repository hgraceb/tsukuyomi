import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsukuyomi/providers/providers.dart';

void main() {
  testWidgets(
    'Light and dark themes select their font from the preferred locales at startup',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);

      final platformFont = ThemeData().textTheme.bodyMedium!.fontFamily;
      final chineseFont = !kIsWeb && defaultTargetPlatform == TargetPlatform.windows ? 'Microsoft YaHei UI' : platformFont;
      for (final (locales, expected) in [
        ([const Locale('zh', 'CN')], chineseFont),
        ([const Locale('zh', 'TW')], platformFont),
        ([const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans', countryCode: 'TW')], chineseFont),
        ([const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant', countryCode: 'CN')], platformFont),
        ([const Locale('ja'), const Locale('zh', 'SG')], chineseFont),
        ([const Locale('zh', 'MY')], chineseFont),
        ([const Locale('en'), const Locale('zh', 'CN')], platformFont),
        ([const Locale('zh')], platformFont),
      ]) {
        tester.platformDispatcher.localesTestValue = locales;
        final container = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(preferences)]);
        addTearDown(container.dispose);
        final theme = container.read(themeDataProvider);
        expect(theme.lightTheme.textTheme.titleMedium!.fontFamily, expected, reason: locales.toString());
        expect(theme.darkTheme.primaryTextTheme.bodyMedium!.fontFamily, expected, reason: locales.toString());
      }
    },
    variant: TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.android}),
  );
}
