import 'package:flutter/foundation.dart';

/// 是否为 Windows 桌面应用
bool get kIsWindows => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
