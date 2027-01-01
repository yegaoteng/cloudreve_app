import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import '../../models/app_release.dart';
import '../../models/update_delta.dart';
import '../log/app_log.dart';
import 'bspatch.dart';
import 'installed_apk.dart';

/// 省流更新：只下载与上一版的差分包，本地合成完整 APK。
///
/// 任何一步（版本不匹配、旧包找不到/哈希不符、差分包下载或校验失败、
/// 合成产物哈希不符）都返回 null，由调用方回退下载完整安装包。
class IncrementalUpdater {
  IncrementalUpdater({required this.dio, required this.installedVersion});

  final Dio dio;
  final String installedVersion;

  /// 成功返回合成 APK 的绝对路径，失败返回 null。
  Future<String?> apply(AppRelease release, UpdateDelta delta,
      {void Function(double progress)? onProgress}) async {
    if (delta.fromVersion != installedVersion) {
      AppLogger.log.w('[Update] 差分包起点 ${delta.fromVersion} 与已安装 '
          '$installedVersion 不一致，使用完整包更新');
      return null;
    }
    final oldFile = await _findOldApk(delta.fromVersion);
    if (oldFile == null) return null;
    final oldHash = await _fileSha256(oldFile);
    if (oldHash != delta.oldSha256) {
      AppLogger.log.w('[Update] 旧安装包哈希不匹配，使用完整包更新');
      return null;
    }

    final patchPath = '${(await _outputDir()).path}/cloudreve-'
        '${release.version.raw}.patch.tmp';
    final patchFile = File(patchPath);
    try {
      // 任一代理不可用 / 下载内容不符就换下一个源，全部失败才回退全量。
      var downloaded = false;
      for (final url in delta.patchUrls.isEmpty
          ? <String>[delta.patchUrl]
          : delta.patchUrls) {
        if (url.isEmpty) continue;
        try {
          if (await patchFile.exists()) await patchFile.delete();
          await dio.download(
            url,
            patchPath,
            onReceiveProgress: (received, total) {
              final fraction = total > 0 ? received / total : 0.0;
              onProgress?.call((fraction * 0.9).clamp(0.0, 0.9).toDouble());
            },
            options: Options(
              receiveTimeout: const Duration(minutes: 10),
              headers: {'User-Agent': 'Cloudreve-App'},
            ),
          );
          if (await _fileSha256(patchFile) == delta.patchSha256) {
            downloaded = true;
            break;
          }
          AppLogger.log.w('[Update] 差分包源校验失败：$url');
        } catch (e) {
          AppLogger.log.w('[Update] 差分包源不可用：$url ($e)');
        }
      }
      if (!downloaded) {
        AppLogger.log.w('[Update] 无可用差分包，使用完整包更新');
        return null;
      }
      onProgress?.call(0.92);
      final oldBytes = await oldFile.readAsBytes();
      final patchBytes = await patchFile.readAsBytes();
      final Uint8List newBytes = BsPatch.apply(oldBytes, patchBytes);
      onProgress?.call(0.98);
      final newHash = sha256.convert(newBytes).toString();
      if (newHash != delta.newSha256) {
        AppLogger.log.w('[Update] 合成结果哈希不匹配，使用完整包更新');
        return null;
      }

      final dir = await _outputDir();
      final out = File('${dir.path}/cloudreve-${release.version.raw}.apk');
      if (await out.exists()) await out.delete();
      await out.writeAsBytes(newBytes, flush: true);
      onProgress?.call(1);
      AppLogger.log.i('[Update] 省流更新完成：${delta.patchSize} 字节差分包 '
          '→ ${delta.apkSize} 字节完整 APK');
      return out.path;
    } catch (e) {
      AppLogger.log.w('[Update] 省流更新失败，回退完整包：$e');
      return null;
    } finally {
      try {
        if (await patchFile.exists()) await patchFile.delete();
      } catch (_) {}
    }
  }

  /// 优先用当前已安装的 APK；没有则从下载目录里找上一版完整包。
  Future<File?> _findOldApk(String fromVersion) async {
    final installed = await InstalledApk.path();
    if (installed != null && await File(installed).exists()) {
      return File(installed);
    }
    final dir = await _outputDir();
    for (final name in [
      'cloudreve-$fromVersion.apk',
      'cloudreve-v$fromVersion.apk',
    ]) {
      final f = File('${dir.path}/$name');
      if (await f.exists()) return f;
    }
    return null;
  }

  Future<Directory> _outputDir() async {
    final candidates = <String>[];
    if (Platform.isAndroid) {
      candidates.add('/storage/emulated/0/Download/cloudreve');
    }
    try {
      final downloads = await getDownloadsDirectory();
      if (downloads != null) candidates.add('${downloads.path}/cloudreve');
    } catch (_) {}
    for (final path in candidates) {
      try {
        final dir = Directory(path);
        await dir.create(recursive: true);
        final probe = File('${dir.path}/.write_test');
        await probe.writeAsString('ok');
        await probe.delete();
        return dir;
      } catch (_) {}
    }
    return getApplicationDocumentsDirectory();
  }

  Future<String> _fileSha256(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }
}
