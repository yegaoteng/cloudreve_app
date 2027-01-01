import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n/app_language.dart';
import '../core/network/fixed_site.dart';
import '../core/update/update_interval.dart';
import '../models/site.dart';
import 'storage_provider.dart';

/// 应用设置：主题模式 + 界面语言 + 下载设置 + 检查更新频率。
class AppSettings {
  final String themeMode; // system / light / dark

  /// 界面语言（默认跟随系统）。
  final AppLanguage language;

  /// 是否开启多线程下载（默认关闭）。
  final bool multiThreadDownload;

  /// 多线程下载线程数（2-16）。
  final int downloadThreadCount;

  /// 自动检查更新的频率（默认每次启动）。
  final UpdateCheckInterval updateCheckInterval;

  /// 连接源：origin（原版源）/ tencent（腾讯 CDN 源）。
  final String siteSource;

  /// 界面风格：classic（原版）/ liquid（液态玻璃）。
  final String uiStyle;

  /// 用户选中的上传策略数字 ID（空串 = 跟随目录默认，仅管理员可用）。
  final String uploadPolicyId;

  const AppSettings({
    this.themeMode = 'system',
    this.language = AppLanguage.system,
    this.multiThreadDownload = false,
    this.downloadThreadCount = 4,
    this.updateCheckInterval = UpdateCheckInterval.launch,
    this.siteSource = 'origin',
    this.uiStyle = 'classic',
    this.uploadPolicyId = '',
  });

  AppSettings copyWith({
    String? themeMode,
    AppLanguage? language,
    bool? multiThreadDownload,
    int? downloadThreadCount,
    UpdateCheckInterval? updateCheckInterval,
    String? siteSource,
    String? uiStyle,
    String? uploadPolicyId,
  }) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode,
        language: language ?? this.language,
        multiThreadDownload: multiThreadDownload ?? this.multiThreadDownload,
        downloadThreadCount: downloadThreadCount ?? this.downloadThreadCount,
        updateCheckInterval: updateCheckInterval ?? this.updateCheckInterval,
        siteSource: siteSource ?? this.siteSource,
        uiStyle: uiStyle ?? this.uiStyle,
        uploadPolicyId: uploadPolicyId ?? this.uploadPolicyId,
      );
}

final settingsProvider =
    NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    final storage = ref.read(storageProvider);
    return AppSettings(
      themeMode: storage.getThemeMode(),
      language: AppLanguage.fromValue(storage.getLanguage()),
      multiThreadDownload: storage.getMultiThreadDownload(),
      downloadThreadCount: storage.getDownloadThreadCount(),
      updateCheckInterval:
          UpdateCheckInterval.fromValue(storage.getUpdateCheckInterval()),
      siteSource: storage.getSiteSource(),
      uiStyle: storage.getUiStyle(),
      uploadPolicyId: storage.getUploadPolicyId(),
    );
  }

  Future<void> setThemeMode(String mode) async {
    state = state.copyWith(themeMode: mode);
    await ref.read(storageProvider).setThemeMode(mode);
  }

  Future<void> setLanguage(AppLanguage language) async {
    state = state.copyWith(language: language);
    await ref.read(storageProvider).setLanguage(language.value);
  }

  Future<void> setMultiThreadDownload(bool enabled) async {
    state = state.copyWith(multiThreadDownload: enabled);
    await ref.read(storageProvider).setMultiThreadDownload(enabled);
  }

  Future<void> setDownloadThreadCount(int count) async {
    final clamped = count.clamp(2, 16).toInt();
    state = state.copyWith(downloadThreadCount: clamped);
    await ref.read(storageProvider).setDownloadThreadCount(clamped);
  }

  Future<void> setUiStyle(String style) async {
    state = state.copyWith(uiStyle: style);
    await ref.read(storageProvider).setUiStyle(style);
  }

  Future<void> setUploadPolicyId(String id) async {
    state = state.copyWith(uploadPolicyId: id);
    await ref.read(storageProvider).setUploadPolicyId(id);
  }

  Future<void> setSiteSource(String source) async {
    state = state.copyWith(siteSource: source);
    await ref.read(storageProvider).setSiteSource(source);
  }

  Future<void> setUpdateCheckInterval(UpdateCheckInterval interval) async {
    state = state.copyWith(updateCheckInterval: interval);
    await ref.read(storageProvider).setUpdateCheckInterval(interval.value);
  }
}

/// 当前站点：站点固定，但入口地址随「切换源」设置变化。
final currentSiteProvider = Provider<Site?>((ref) {
  final source = ref.watch(settingsProvider).siteSource;
  return siteForSource(source);
});

/// 当前生效的站点地址（供不依赖 Site 对象的组件使用）。
final activeSiteUrlProvider = Provider<String>((ref) =>
    ref.watch(currentSiteProvider)?.baseUrl ?? originalSiteUrl);
