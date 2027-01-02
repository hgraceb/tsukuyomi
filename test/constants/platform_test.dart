import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:tsukuyomi/constants/platform.dart';

void main() {
  testWidgets('Only the current native platform matches outside the web', (tester) async {
    final platforms = [
      if (kIsAndroid) TargetPlatform.android,
      if (kIsFuchsia) TargetPlatform.fuchsia,
      if (kIsIOS) TargetPlatform.iOS,
      if (kIsLinux) TargetPlatform.linux,
      if (kIsMacOS) TargetPlatform.macOS,
      if (kIsWindows) TargetPlatform.windows,
    ];
    expect(platforms, [if (!kIsWeb) defaultTargetPlatform]);
  }, variant: TargetPlatformVariant.all());
}
