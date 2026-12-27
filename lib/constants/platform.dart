import 'package:flutter/foundation.dart';

export 'package:flutter/foundation.dart' show kIsWeb;

bool _isPlatform(TargetPlatform platform) => !kIsWeb && defaultTargetPlatform == platform;

/// 是否为 Android 应用
bool get kIsAndroid => _isPlatform(TargetPlatform.android);

/// 是否为 Fuchsia 应用
bool get kIsFuchsia => _isPlatform(TargetPlatform.fuchsia);

/// 是否为 iOS 应用
bool get kIsIOS => _isPlatform(TargetPlatform.iOS);

/// 是否为 Linux 桌面应用
bool get kIsLinux => _isPlatform(TargetPlatform.linux);

/// 是否为 macOS 桌面应用
bool get kIsMacOS => _isPlatform(TargetPlatform.macOS);

/// 是否为 Windows 桌面应用
bool get kIsWindows => _isPlatform(TargetPlatform.windows);
