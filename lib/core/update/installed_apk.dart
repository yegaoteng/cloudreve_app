import 'dart:io';

import 'package:flutter/services.dart';

/// 读取已安装 APK 的路径，供省流更新合成差分包时作为「旧包」。
///
/// Android 的 `ApplicationInfo.sourceDir` 指向当前安装的 base.apk，
/// 应用自身可读；取不到时（iOS / 权限变化）由调用方回退其它来源。
class InstalledApk {
  const InstalledApk._();

  static const MethodChannel _channel = MethodChannel('cloudreve/app_info');

  static Future<String?> path() async {
    if (!Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('getInstalledApkPath');
    } catch (_) {
      return null;
    }
  }
}
