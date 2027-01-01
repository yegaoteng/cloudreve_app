import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/app_localizations.dart';
import '../../core/storage/app_storage.dart';
import '../../core/theme/app_colors.dart';
import '../../providers/api_provider.dart';
import '../../providers/storage_provider.dart';
import 'app_popup.dart';
import 'popup_item.dart';

/// 以「右上角 +」同款悬浮窗（[AppPopup] / [PopupItem]）展示存储策略列表。
///
/// 选中后把策略 ID 写入本地，后续新建上传会话会带上官方
/// `UploadSessionRequest.policy_id`；选「跟随目录默认」则清除。
Future<void> showSwitchPolicyPopup({
  required BuildContext context,
  required GlobalKey anchorKey,
}) {
  return showAppPopup<void>(
    context: context,
    anchorKey: anchorKey,
    builder: (dialogContext) => SwitchPolicyPopup(
      onClose: () => Navigator.of(dialogContext).pop(),
    ),
  );
}

class SwitchPolicyPopup extends ConsumerStatefulWidget {
  final VoidCallback onClose;

  const SwitchPolicyPopup({super.key, required this.onClose});

  @override
  ConsumerState<SwitchPolicyPopup> createState() => _SwitchPolicyPopupState();
}

class _SwitchPolicyPopupState extends ConsumerState<SwitchPolicyPopup> {
  List<Map<String, dynamic>> _policies = [];
  String _selected = '';
  bool _loading = true;
  String? _error;
  bool _manual = false;
  final TextEditingController _manualController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selected = ref.read(storageProvider).getSelectedPolicyId();
    _load();
  }

  @override
  void dispose() {
    _manualController.dispose();
    super.dispose();
  }

  AppStorage get _storage => ref.read(storageProvider);

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await ref.read(apiProvider).listStoragePolicies();
      if (mounted) setState(() => _policies = rows);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _apply(String id, String name) async {
    await _storage.setSelectedPolicy(id, name);
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppPopup(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Text(l10n.t('切换存储策略'),
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.primary)),
          ),
          Divider(height: 1, color: context.appColors.border),
          PopupItem(
            icon: Icons.layers_clear_outlined,
            label: l10n.t('跟随目录默认'),
            selected: _selected.isEmpty,
            onTap: () => _apply('', ''),
          ),
          Divider(height: 1, color: context.appColors.border),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(
                  child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))),
            )
          else ...[
            for (final p in _policies)
              PopupItem(
                icon: Icons.storage_outlined,
                label: '${p['name'] ?? p['id'] ?? ''}',
                selected: _selected == '${p['id'] ?? ''}',
                onTap: () =>
                    _apply('${p['id'] ?? ''}', '${p['name'] ?? ''}'),
              ),
            if (_policies.isEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Text(_error ?? l10n.t('暂无数据'),
                    style: TextStyle(
                        fontSize: 11, color: context.appColors.textMuted)),
              ),
              Divider(height: 1, color: context.appColors.border),
              PopupItem(
                icon: Icons.edit_outlined,
                label: _manual ? l10n.t('手动输入') : l10n.t('手动输入策略 ID'),
                onTap: () => setState(() => _manual = !_manual),
              ),
              if (_manual)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _manualController,
                          autofocus: true,
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: l10n.t('策略 ID'),
                            border: const OutlineInputBorder(),
                          ),
                          style: const TextStyle(fontSize: 12),
                          onSubmitted: (v) {
                            final id = v.trim();
                            if (id.isNotEmpty) _apply(id, id);
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: l10n.t('保存'),
                        icon: const Icon(Icons.check, size: 18),
                        onPressed: () {
                          final id = _manualController.text.trim();
                          if (id.isNotEmpty) _apply(id, id);
                        },
                      ),
                    ],
                  ),
                ),
            ] else
              Divider(height: 1, color: context.appColors.border),
          ],
          if (!_loading)
            PopupItem(
              icon: Icons.refresh,
              label: l10n.t('刷新'),
              onTap: _load,
            ),
        ],
      ),
    );
  }
}
