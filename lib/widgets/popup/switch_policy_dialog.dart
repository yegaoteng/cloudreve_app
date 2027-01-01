import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/app_storage.dart';
import '../../core/theme/app_colors.dart';
import '../../providers/api_provider.dart';
import '../liquid_glass/liquid_glass.dart';
import '../../providers/storage_provider.dart';

/// 「切换存储策略」：列出服务端存储策略，选择后新建上传会话会带上
/// 官方 `UploadSessionRequest.policy_id`，从而把文件传到指定策略。
Future<void> showSwitchPolicyDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _SwitchPolicyDialog(),
  );
}

class _SwitchPolicyDialog extends ConsumerStatefulWidget {
  const _SwitchPolicyDialog();

  @override
  ConsumerState<_SwitchPolicyDialog> createState() =>
      _SwitchPolicyDialogState();
}

class _SwitchPolicyDialogState extends ConsumerState<_SwitchPolicyDialog> {
  List<Map<String, dynamic>> _policies = [];
  String _selected = '';
  String _manual = '';
  bool _loading = true;
  String? _error;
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
    await ref.read(storageProvider).setSelectedPolicy(id, name);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FrostedSurface(
      borderRadius: BorderRadius.circular(16),
      alpha: 210,
      child: AlertDialog(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        title: Row(
          children: [
            Icon(Icons.storage_outlined, size: 20, color: scheme.primary),
            const SizedBox(width: 8),
            const Text('切换存储策略', style: TextStyle(fontSize: 16)),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '选择后，新建上传会话会带上所选策略 ID；留空则跟随当前目录的默认策略。',
                  style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else ...[
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.layers_clear_outlined,
                        size: 20, color: scheme.onSurfaceVariant),
                    title: const Text('跟随目录默认',
                        style: TextStyle(fontSize: 13)),
                    trailing: _selected.isEmpty
                        ? Icon(Icons.check, size: 18, color: scheme.primary)
                        : null,
                    onTap: () => _apply('', ''),
                  ),
                  const Divider(height: 1),
                  for (final p in _policies)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.storage_outlined,
                          size: 20, color: scheme.onSurfaceVariant),
                      title: Text('${p['name'] ?? p['id'] ?? ''}',
                          style: const TextStyle(fontSize: 13)),
                      subtitle: Text(
                        '${p['type'] ?? ''} · ${p['id'] ?? ''}',
                        style: const TextStyle(fontSize: 10),
                      ),
                      trailing: _selected == '${p['id'] ?? ''}'
                          ? Icon(Icons.check, size: 18, color: scheme.primary)
                          : null,
                      onTap: () =>
                          _apply('${p['id'] ?? ''}', '${p['name'] ?? ''}'),
                    ),
                  if (_policies.isEmpty) ...[
                    const SizedBox(height: 8),
                    Text(_error ?? '未能获取策略列表，可手动填写策略 ID',
                        style: TextStyle(
                            fontSize: 11, color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _manualController,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: '策略 ID',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (v) => _manual = v.trim(),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () =>
                          _manual.isEmpty ? null : _apply(_manual, _manual),
                      child: const Text('使用此 ID'),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }
}
