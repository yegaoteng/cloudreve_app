import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// 图片 / 缩略图 / 歌曲共用的磁盘缓存工具。
///
/// 缓存键统一用 FNV-1a 64 位哈希做文件名，避免 URI 里的斜杠/中文；
/// 清理按修改时间淘汰最久未用，总量封顶 [maxBytes]。
class MediaCache {
  MediaCache._();

  static const int maxBytes = 512 * 1024 * 1024;

  static Future<Directory> _dir(String folder) async {
    final base = await getTemporaryDirectory();
    final dir = Directory('${base.path}/cloudreve_$folder');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static String fileName(String key) {
    var hash = 0xcbf29ce484222325;
    for (final code in key.codeUnits) {
      hash ^= code;
      hash = (hash * 0x100000001b3) & 0x7fffffffffffffff;
    }
    return hash.toRadixString(16).padLeft(14, '0');
  }

  static Future<File> file(String folder, String key) async =>
      File('${(await _dir(folder)).path}/${fileName(key)}');

  /// 读取缓存字节；不存在或读取失败返回 null。
  static Future<Uint8List?> read(String folder, String key) async {
    try {
      final f = await file(folder, key);
      if (!await f.exists()) return null;
      // 更新访问时间，让 LRU 清理保留最近使用的条目。
      final bytes = await f.readAsBytes();
      await f.setLastModified(DateTime.now());
      return bytes;
    } catch (_) {
      return null;
    }
  }

  /// 写入缓存（异步，不阻塞调用方）。
  static Future<void> write(
      String folder, String key, List<int> bytes) async {
    try {
      if (bytes.isEmpty) return;
      final f = await file(folder, key);
      await f.writeAsBytes(bytes, flush: false);
      await _trim(folder);
    } catch (_) {}
  }

  /// 超过上限时按修改时间淘汰。
  static Future<void> _trim(String folder) async {
    final dir = await _dir(folder);
    final entities = await dir.list().toList();
    final files = entities.whereType<File>().toList();
    int total = 0;
    for (final f in files) {
      total += (await f.length()).toInt();
    }
    if (total <= maxBytes) return;
    files.sort((a, b) => a
        .lastModifiedSync()
        .compareTo(b.lastModifiedSync()));
    for (final f in files) {
      if (total <= maxBytes * 0.8) break;
      final int size = (await f.length()).toInt();
      await f.delete();
      total -= size;
    }
  }

  static Future<void> clear(String folder) async {
    try {
      final dir = await _dir(folder);
      await dir.delete(recursive: true);
    } catch (_) {}
  }
}

/// 缓存目录名。
const String imageCacheFolder = 'images';
const String musicCacheFolder = 'music';
