/// 发布时生成的差分包（省流更新）元信息。
///
/// 由 CI 在发布新版本时对比上一版 APK 生成
/// `cloudreve-<version>.delta.json` 与同名 `.patch` 资产。
class UpdateDelta {
  /// 差分起点版本（必须与本机已安装版本一致）。
  final String fromVersion;

  /// 差分终点版本。
  final String toVersion;

  /// 差分包文件名。
  final String patch;

  /// 差分包字节数。
  final int patchSize;

  /// 差分包 SHA256。
  final String patchSha256;

  /// 起点 APK 的 SHA256（合成前校验旧包）。
  final String oldSha256;

  /// 合成后的新 APK SHA256（合成后校验，保证与完整包完全一致）。
  final String newSha256;

  /// 完整新包大小（用于展示省流比例）。
  final int apkSize;

  /// 差分包候选下载地址（多个代理源，按顺序尝试）。
  final List<String> patchUrls;

  String get patchUrl => patchUrls.isEmpty ? '' : patchUrls.first;

  const UpdateDelta({
    required this.fromVersion,
    required this.toVersion,
    required this.patch,
    required this.patchSize,
    required this.patchSha256,
    required this.oldSha256,
    required this.newSha256,
    required this.apkSize,
    this.patchUrls = const [],
  });

  factory UpdateDelta.fromJson(Map<String, dynamic> json,
      {List<String> patchUrls = const []}) => UpdateDelta(
        fromVersion: '${json['from_version'] ?? ''}',
        toVersion: '${json['to_version'] ?? ''}',
        patch: '${json['patch'] ?? ''}',
        patchSize: (json['patch_size'] as num?)?.toInt() ?? 0,
        patchSha256: '${json['patch_sha256'] ?? ''}',
        oldSha256: '${json['old_sha256'] ?? ''}',
        newSha256: '${json['new_sha256'] ?? ''}',
        apkSize: (json['apk_size'] as num?)?.toInt() ?? 0,
        patchUrls: patchUrls,
      );

  /// 省下的流量比例 0～1。
  double get savingRatio => apkSize <= 0
      ? 0
      : (1 - patchSize / apkSize).clamp(0.0, 1.0).toDouble();
}
