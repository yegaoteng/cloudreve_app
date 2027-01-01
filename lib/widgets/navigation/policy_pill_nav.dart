import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_events.dart';
import '../../core/i18n/app_localizations.dart';
import '../../core/theme/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/storage_policy_provider.dart';

/// 「胶囊切换」（Bottom nav pill）在 Flutter 侧的等效实现。
///
/// 参考原理：等宽网格导航栏底层放一个胶囊滑块，切换选中索引 idx 时
/// 用 translateX(idx * travel) 横向滑移；按钮同时更新选中语义
/// （对应 aria-current）与文字对比度。减少动态时直接落到目标项。
///
/// 参数：460ms、单格滑距 64px、cubic-bezier(0.22, 1, 0.36, 1)、点击触发。
/// 胶囊只是底层装饰，声明式渲染，没有脚本或异步依赖；即使动画失败，
/// 上层按钮与文字也始终可见、可点。
const double _pillTravel = 64;
const Duration _pillDuration = Duration(milliseconds: 460);
const Cubic _pillCurve = Cubic(0.22, 1, 0.36, 1);

class PolicyPillNav extends ConsumerStatefulWidget {
  const PolicyPillNav({super.key});

  @override
  ConsumerState<PolicyPillNav> createState() => _PolicyPillNavState();
}

class _PolicyPillNavState extends ConsumerState<PolicyPillNav> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  Future<void> _select(int idx, List<AdminPolicy> policies) async {
    final l10n = AppLocalizations.of(context);
    final previous = ref.read(settingsProvider).uploadPolicyId;
    // 像官方后台编辑用户组那样，直接改当前管理员用户组的「可用存储策略」；
    // 普通用户组不参与，也不会改动任何用户个人设置。
    final selected = idx == 0 ? '' : policies[idx - 1].id;
    await ref.read(settingsProvider.notifier).setUploadPolicyId(selected);
    if (selected.isNotEmpty) {
      try {
        await applyAdminGroupPolicy(ref, selected);
        // 重新拉取目录，让 GET /file 的 storage_policy.id 变成刚选中的策略。
        AppEventBus.emit(AppEventBus.filesChanged);
        _toast(l10n.t('已切换上传存储策略'));
      } catch (e) {
        // 后台没改成就必须回滚选中态，否则滑块与服务端状态不一致，
        // 上传会带错 policy_id。
        await ref
            .read(settingsProvider.notifier)
            .setUploadPolicyId(previous);
        _toast(l10n.t('切换存储策略失败：{error}', args: {'error': '$e'}));
      }
    } else {
      // 「默认」：不写后台，只清本地选中，上传回退目录默认策略。
      AppEventBus.emit(AppEventBus.filesChanged);
      _toast(l10n.t('已恢复默认存储策略'));
    }
    // 让选中项滚进可视区；滚动失败不影响切换本身。
    if (_scroll.hasClients) {
      final target = (idx * _pillTravel - 64).clamp(
          0.0, _scroll.position.maxScrollExtent.toDouble());
      await _scroll.animateTo(
        target,
        duration: _pillDuration,
        curve: _pillCurve,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = ref.watch(authProvider).user?.isAdmin ?? false;
    final policiesAsync = ref.watch(adminPoliciesProvider);
    final policies = policiesAsync.valueOrNull ?? const <AdminPolicy>[];
    // 普通用户、非管理员或策略加载失败时不显示滑块，原有布局不变。
    if (!isAdmin || policies.isEmpty) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final current = ref.watch(settingsProvider).uploadPolicyId;
    var idx = 0;
    for (var i = 0; i < policies.length; i++) {
      if (policies[i].id == current) idx = i + 1;
    }
    final items = <String>[l10n.t('默认'), ...policies.map((p) => p.name)];
    final count = items.length;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
            child: Text(l10n.t('上传存储策略'),
                style: TextStyle(fontSize: 11, color: colors.textMuted)),
          ),
          SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: count * _pillTravel,
              height: 36,
              child: Stack(
                children: [
                  // 底层胶囊：idx * travel 横向滑移。
                  AnimatedPositioned(
                    left: idx * _pillTravel,
                    top: 0,
                    width: _pillTravel,
                    height: 36,
                    duration: reduceMotion ? Duration.zero : _pillDuration,
                    curve: _pillCurve,
                    child: Container(
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                  ),
                  // 上层等宽按钮网格：文字对比度与选中语义同步。
                  Row(
                    children: [
                      for (var i = 0; i < count; i++)
                        Semantics(
                          selected: i == idx,
                          button: true,
                          label: items[i],
                          child: SizedBox(
                            width: _pillTravel,
                            height: 36,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: () => _select(i, policies),
                              child: Center(
                                child: Text(
                                  items[i],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: i == idx
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                                    color: i == idx
                                        ? scheme.onPrimaryContainer
                                        : colors.textMuted,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

