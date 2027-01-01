import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'storage_provider.dart';

/// 自定义背景图配置。
class BackgroundConfig {
  /// 是否启用背景图。
  final bool enabled;

  /// 已复制到应用私有目录的图片绝对路径（重启后仍有效）。
  final String path;

  /// 暗化程度 0～0.8（叠一层黑色的不透明度）。
  final double dim;

  /// 模糊程度 0～20（高斯模糊 sigma）。
  final double blur;

  const BackgroundConfig({
    this.enabled = false,
    this.path = '',
    this.dim = 0.25,
    this.blur = 0,
  });

  bool get hasImage => enabled && path.isNotEmpty;

  BackgroundConfig copyWith({
    bool? enabled,
    String? path,
    double? dim,
    double? blur,
  }) =>
      BackgroundConfig(
        enabled: enabled ?? this.enabled,
        path: path ?? this.path,
        dim: dim ?? this.dim,
        blur: blur ?? this.blur,
      );
}

final backgroundProvider =
    NotifierProvider<BackgroundNotifier, BackgroundConfig>(
        BackgroundNotifier.new);

class BackgroundNotifier extends Notifier<BackgroundConfig> {
  @override
  BackgroundConfig build() {
    final storage = ref.read(storageProvider);
    return BackgroundConfig(
      enabled: storage.getBackgroundEnabled(),
      path: storage.getBackgroundPath(),
      dim: storage.getBackgroundDim(),
      blur: storage.getBackgroundBlur(),
    );
  }

  /// 从本地相册/文件挑一张图片，复制到应用文档目录持久化。
  Future<String?> pickLocalImage() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: false,
    );
    final src = picked?.files.single.path;
    if (src == null || src.isEmpty) return null;
    final dir = await getApplicationDocumentsDirectory();
    final ext = src.split('.').last.toLowerCase();
    final suffix = (ext == 'png' || ext == 'webp' || ext == 'jpg' || ext == 'jpeg')
        ? ext
        : 'jpg';
    final dest = File('${dir.path}/app_background.$suffix');
    await File(src).copy(dest.path);
    // 清掉其它后缀的旧文件，避免残留占空间。
    for (final other in ['png', 'jpg', 'jpeg', 'webp']) {
      if (other == suffix) continue;
      final f = File('${dir.path}/app_background.$other');
      if (await f.exists()) await f.delete();
    }
    await _write(path: dest.path, enabled: true);
    return dest.path;
  }

  Future<void> _write({
    bool? enabled,
    String? path,
    double? dim,
    double? blur,
  }) async {
    final next = state.copyWith(
        enabled: enabled, path: path, dim: dim, blur: blur);
    state = next;
    final storage = ref.read(storageProvider);
    if (enabled != null) await storage.setBackgroundEnabled(enabled);
    if (path != null) await storage.setBackgroundPath(path);
    if (dim != null) await storage.setBackgroundDim(dim);
    if (blur != null) await storage.setBackgroundBlur(blur);
  }

  Future<void> setEnabled(bool v) => _write(enabled: v);

  Future<void> setDim(double v) =>
      _write(dim: v.clamp(0.0, 0.8).toDouble());

  Future<void> setBlur(double v) =>
      _write(blur: v.clamp(0.0, 20.0).toDouble());

  /// 清除背景图（保留暗化/模糊数值，方便下次启用）。
  Future<void> clear() async {
    final old = state.path;
    await _write(enabled: false, path: '');
    if (old.isNotEmpty) {
      try {
        final f = File(old);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
  }
}
