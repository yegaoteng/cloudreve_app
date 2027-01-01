import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/app_localizations.dart';
import '../../core/theme/app_colors.dart';
import '../../providers/background_provider.dart';
import '../common/settings_card.dart';
import '../liquid_glass/liquid_glass.dart';

/// 「设置 → 个性化 → 背景图片」：本地背景图 + 暗化 / 模糊程度。
class BackgroundSettingCard extends ConsumerWidget {
  const BackgroundSettingCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final cfg = ref.watch(backgroundProvider);
    final notifier = ref.read(backgroundProvider.notifier);
    final colors = context.appColors;

    void toast(String message) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }

    Future<void> pick() async {
      try {
        final path = await notifier.pickLocalImage();
        if (path == null) return;
        if (!context.mounted) return;
        toast(l10n.t('背景图已更新'));
      } catch (e) {
        if (context.mounted) toast(l10n.t('导出失败：{error}', args: {'error': '$e'}));
      }
    }

    return SettingsCard(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.t('背景图片'),
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text(
                cfg.hasImage
                    ? l10n.t('使用本地图片作为全应用背景，可调整暗化与模糊')
                    : l10n.t('选择一张本地图片作为背景'),
                style: TextStyle(fontSize: 12, color: colors.textMuted),
              ),
              const SizedBox(height: 10),
              LiquidSwitchTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.t('启用背景图'),
                    style: const TextStyle(fontSize: 14)),
                subtitle: Text(l10n.t('开关只控制显示，图片保留在本地'),
                    style: const TextStyle(fontSize: 11)),
                value: cfg.enabled,
                onChanged: (v) async {
                  if (v && cfg.path.isEmpty) {
                    await pick();
                  } else {
                    await notifier.setEnabled(v);
                  }
                },
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: pick,
                      icon: const Icon(Icons.image_outlined, size: 16),
                      label: Text(cfg.path.isEmpty
                          ? l10n.t('选择本地图片')
                          : l10n.t('更换图片')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: cfg.path.isEmpty
                          ? null
                          : () async {
                              await notifier.clear();
                              if (context.mounted) toast(l10n.t('背景图已清除'));
                            },
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: Text(l10n.t('清除')),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _SliderRow(
                label: l10n.t('暗化程度'),
                value: cfg.dim,
                max: 0.8,
                display: '${(cfg.dim * 100).round()}%',
                onChanged: (v) => notifier.setDim(v),
              ),
              _SliderRow(
                label: l10n.t('模糊程度'),
                value: cfg.blur,
                max: 20,
                display: cfg.blur.toStringAsFixed(1),
                onChanged: (v) => notifier.setBlur(v),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SliderRow extends StatelessWidget {
  final String label;
  final double value;
  final double max;
  final String display;
  final ValueChanged<double> onChanged;

  const _SliderRow({
    required this.label,
    required this.value,
    required this.max,
    required this.display,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(label, style: const TextStyle(fontSize: 13)),
              const Spacer(),
              Text(display,
                  style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.primary)),
            ],
          ),
          Slider(
            value: value.clamp(0, max).toDouble(),
            min: 0,
            max: max,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
