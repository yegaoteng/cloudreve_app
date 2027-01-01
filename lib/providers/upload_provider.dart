import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_events.dart';
import '../core/upload/upload_manager.dart';
import '../core/upload/upload_strategy.dart';
import 'api_provider.dart';
import 'auth_provider.dart';
import 'settings_provider.dart';
import 'storage_provider.dart';

/// 上传管理器状态包装：每次任务变化都生成新对象，确保 Riverpod 一定通知 UI。
class UploadManagerState {
  final UploadManager manager;

  const UploadManagerState(this.manager);
}

/// 全局上传管理器（应用生命周期内单例，后台/切页仍持续上传）。
///
/// 后续新增存储策略时，在 [UploadManager] 的 `strategies` 参数中追加
/// 对应的 [UploadStrategy] 实现即可，无需改动调度/持久化逻辑。
final uploadManagerProvider =
    NotifierProvider<UploadManagerNotifier, UploadManagerState>(
        UploadManagerNotifier.new);

class UploadManagerNotifier extends Notifier<UploadManagerState> {
  late UploadManager _manager;

  /// 已经通知过「完成」的任务 id，避免每次进度通知都重复刷新目录。
  final Set<String> _completedNotified = {};

  @override
  UploadManagerState build() {
    final manager = UploadManager(
      storage: ref.watch(storageProvider),
      apiOf: () => ref.read(apiProvider),
      policyIdOf: () {
        final isAdmin = ref.read(authProvider).user?.isAdmin ?? false;
        if (!isAdmin) return null;
        final id = ref.read(settingsProvider).uploadPolicyId;
        // 纯数字是后台主键，不是 hash id，提交会得到 "unknown policy id"。
        if (id.isEmpty || RegExp(r'^\d+$').hasMatch(id)) return null;
        return id;
      },
    );
    _manager = manager;
    manager.init();
    manager.addListener(_onManagerChanged);
    ref.onDispose(() {
      manager.removeListener(_onManagerChanged);
      manager.dispose();
    });
    return UploadManagerState(manager);
  }

  void _onManagerChanged() {
    state = UploadManagerState(_manager);
    final completed = _manager.tasks
        .where((t) => t.status.name == 'completed')
        .map((t) => t.id)
        .toSet();
    final fresh = completed.difference(_completedNotified);
    _completedNotified
      ..retainWhere(completed.contains)
      ..addAll(fresh);
    if (fresh.isNotEmpty) AppEventBus.emit(AppEventBus.filesChanged);
  }
}