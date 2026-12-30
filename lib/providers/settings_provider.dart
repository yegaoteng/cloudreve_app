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

  const AppSettings({
    this.themeMode = 'system',
    this.language = AppLanguage.system,
    this.multiThreadDownload = false,
    this.downloadThreadCount = 4,
    this.updateCheckInterval = UpdateCheckInterval.launch,
  });

  AppSettings copyWith({
    String? themeMode,
    AppLanguage? language,
    bool? multiThreadDownload,
    int? downloadThreadCount,
    UpdateCheckInterval? updateCheckInterval,
  }) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode,
        language: language ?? this.language,
        multiThreadDownload: multiThreadDownload ?? this.multiThreadDownload,
        downloadThreadCount: downloadThreadCount ?? this.downloadThreadCount,
        updateCheckInterval: updateCheckInterval ?? this.updateCheckInterval,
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

  Future<void> setUpdateCheckInterval(UpdateCheckInterval interval) async {
    state = state.copyWith(updateCheckInterval: interval);
    await ref.read(storageProvider).setUpdateCheckInterval(interval.value);
  }
}

/// 当前站点：固定为唯一站点，不做切换。
final currentSiteProvider = Provider<Site?>((ref) => fixedSite);
