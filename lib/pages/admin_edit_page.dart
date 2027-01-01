import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n/app_localizations.dart';
import '../core/i18n/admin_zh.dart';
import '../core/network/api_exception.dart';
import '../core/theme/app_colors.dart';
import '../providers/api_provider.dart';
import '../widgets/liquid_glass/liquid_glass.dart';

/// 管理面板条目的原生编辑页：仿官方 EditGroup / EditStoragePolicy /
/// EditNode / EditOAuthClient 的表单，字段来自条目详情，全部属性都可修改。
class AdminEditPage extends ConsumerStatefulWidget {
  final String title;
  final String apiPath;

  /// 官方 upsert 接口的包装字段名：policy / group / user / node / client / file。
  final String wrapKey;

  /// 已有条目（null 表示新增）。
  final Map<String, dynamic>? initial;

  const AdminEditPage({
    super.key,
    required this.title,
    required this.apiPath,
    required this.wrapKey,
    this.initial,
  });

  @override
  ConsumerState<AdminEditPage> createState() => _AdminEditPageState();
}

/// 官方 dashboard.ts 的 StoragePolicy / GroupEnt / Node 等字段，
/// 新增时给出与原版表单对应的完整属性清单。
Map<String, dynamic> _templateFor(String wrapKey) {
  switch (wrapKey) {
    case 'policy':
      return {
        'name': '',
        'type': 'local',
        'server': '',
        'bucket_name': '',
        'is_private': false,
        'access_key': '',
        'secret_key': '',
        'max_size': 0,
        'auto_rename': false,
        'dir_name_rule': '',
        'file_name_rule': '',
        'node_id': 0,
        'settings': {
          'token': '',
          'file_type': <String>[],
          'is_file_type_deny_list': false,
          'file_regexp': '',
          'is_name_regexp_deny_list': false,
          'od_redirect': '',
          'custom_proxy': false,
          'proxy_server': '',
          'internal_proxy': false,
          'od_driver': 'me/drive',
          'region': '',
          'server_side_endpoint': '',
          'chunk_size': 0,
          'tps_limit': 0,
          'tps_limit_burst': 0,
          's3_path_style': false,
          'thumb_exts': <String>[],
          'thumb_support_all_exts': false,
          'thumb_max_size': 0,
          'relay': false,
          'pre_allocate': false,
          'media_meta_exts': <String>[],
          'media_meta_generator_proxy': false,
          'thumb_generator_proxy': false,
          'native_media_processing': false,
          's3_delete_batch_size': 0,
          'stream_saver': false,
          'use_cname': false,
          'source_auth': false,
          'qiniu_upload_cdn': false,
          'chunk_concurrency': 0,
          'encryption': false,
        },
        'edges': <String, dynamic>{},
      };
    case 'group':
      return {
        'name': '',
        'max_storage': 0,
        'speed_limit': 0,
        'permissions': '',
        'settings': <String, dynamic>{},
        'edges': <String, dynamic>{},
      };
    case 'user':
      return {
        'email': '',
        'nick': '',
        'status': 'active',
        'storage': 0,
        'credit': 0,
        'edges': <String, dynamic>{},
      };
    case 'node':
      return {
        'name': '',
        'status': 'active',
        'type': 'slave',
        'server': '',
        'slave_key': '',
        'capabilities': '',
        'weight': 0,
        'settings': <String, dynamic>{},
      };
    case 'client':
      return {
        'name': '',
        'redirect_uris': <String>[],
        'scopes': <String>[],
        'is_enabled': true,
        'props': <String, dynamic>{},
      };
    case 'file':
      return {'name': '', 'type': 0, 'size': 0};
    default:
      return {};
  }
}

/// 官方 PolicyType 与常用下拉项。
const Map<String, List<String>> _selectOptions = {
  'type': [
    'local', 'remote', 'oss', 'qiniu', 'onedrive', 'cos', 'upyun',
    's3', 'ks3', 'obs', 'load_balance'
  ],
  'status': ['active', 'inactive', 'manual_banned', 'sys_banned', 'suspended'],
  'provider': ['aria2', 'qbittorrent'],
};

/// 容量类字段：官方用字节存储，界面换算成 GB / TB / MB 方便配置。
const Set<String> _capacityKeys = {'max_storage', 'storage', 'max_size'};

const Map<String, int> _capacityFactors = {'MB': 1048576, 'GB': 1073741824, 'TB': 1099511627776};

class _AdminEditPageState extends ConsumerState<AdminEditPage> {
  late Map<String, dynamic> _values;
  final Map<String, TextEditingController> _controllers = {};

  /// 容量字段：数值输入框 + 单位下拉。
  final Map<String, TextEditingController> _capacityControllers = {};
  final Map<String, String> _capacityUnits = {};
  bool _saving = false;
  bool _loading = false;
  String? _error;
  String? _id;

  @override
  void initState() {
    super.initState();
    _values = _deepCopy(widget.initial ?? _templateFor(widget.wrapKey));
    _id = widget.initial?['id']?.toString();
    _syncControllers();
    if (widget.initial != null && _id != null && _id != '0') _loadDetail();
  }

  Map<String, dynamic> _deepCopy(Map<String, dynamic> src) =>
      jsonDecode(jsonEncode(src)) as Map<String, dynamic>;

  void _syncControllers() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    for (final c in _capacityControllers.values) {
      c.dispose();
    }
    _controllers.clear();
    _capacityControllers.clear();
    _values.forEach((key, value) {
      if (_capacityKeys.contains(key) && value is num) {
        final bytes = value.toInt();
        final unit = bytes >= _capacityFactors['TB']!
            ? 'TB'
            : (bytes > 0 && bytes < _capacityFactors['GB']! ? 'MB' : 'GB');
        _capacityUnits[key] = unit;
        final factor = _capacityFactors[unit]!;
        _capacityControllers[key] = TextEditingController(
          text: _formatCapacity(bytes / factor),
        );
        return;
      }
      if (value is! bool && _selectOptions[key] == null) {
        _controllers[key] = TextEditingController(
          text: value is String ? value : jsonEncode(value),
        );
      }
    });
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    for (final c in _capacityControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _formatCapacity(double value) {
    if (value == value.roundToDouble()) return '${value.toInt()}';
    return value.toStringAsFixed(2);
  }

  Future<void> _loadDetail() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await ref
          .read(apiProvider)
          .adminGetDetail(widget.apiPath, _id!);
      if (mounted) {
        setState(() {
          _values = _deepCopy(detail);
          _syncControllers();
        });
      }
    } catch (e) {
      // 详情接口不可用时保留列表行带来的字段。
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// 把控件里的文本解析回原来的类型。
  Object? _parse(String key, String raw) {
    final old = _values[key];
    if (old is num) return num.tryParse(raw) ?? old;
    if (old is List || old is Map || raw.trim().startsWith('{') || raw.trim().startsWith('[')) {
      try {
        return jsonDecode(raw);
      } catch (_) {
        return raw;
      }
    }
    return raw;
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save() async {
    if (_saving) return;
    final l10n = AppLocalizations.of(context);
    final values = <String, dynamic>{};
    _values.forEach((key, value) {
      final capacityCtrl = _capacityControllers[key];
      if (capacityCtrl != null) {
        final factor = _capacityFactors[_capacityUnits[key] ?? 'GB']!;
        final amount = double.tryParse(capacityCtrl.text.trim()) ?? 0;
        values[key] = (amount * factor).round();
      } else if (value is! bool &&
          _selectOptions[key] == null &&
          _controllers[key] != null) {
        values[key] = _parse(key, _controllers[key]!.text);
      } else {
        values[key] = value;
      }
    });
    setState(() => _saving = true);
    try {
      await ref.read(apiProvider).adminUpsert(
            widget.apiPath,
            wrapKey: widget.wrapKey,
            entity: values,
            id: _id,
          );
      _toast(l10n.t('已保存'));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      final msg = e is ApiException && e.message.isNotEmpty ? e.message : '$e';
      _toast(l10n.t('保存失败：{error}', args: {'error': msg}));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final id = _id;
    if (id == null || id.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l10n.t('删除')),
        content: Text(l10n.t('确定删除该条目吗？')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(l10n.t('取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(l10n.t('删除')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(apiProvider).adminDeleteEntry(widget.apiPath, id);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      _toast(l10n.t('保存失败：{error}', args: {'error': '$e'}));
    }
  }

  Widget _field(String key, Object? value) {
    final scheme = Theme.of(context).colorScheme;
    if (_capacityKeys.contains(key) && value is num) {
      return _capacityField(key);
    }
    if (value is bool) {
      return LiquidSwitchTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(adminKeyLabel(key), style: const TextStyle(fontSize: 12)),
        value: value,
        onChanged: (v) => setState(() => _values[key] = v),
      );
    }
    final options = _selectOptions[key];
    if (options != null && value is String) {
      final all = <String>{...options, if (value.isNotEmpty) value}.toList();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: DropdownButtonFormField<String>(
          value: value.isEmpty ? null : value,
          isDense: true,
          decoration: InputDecoration(
            labelText: adminKeyLabel(key),
            isDense: true,
            border: const OutlineInputBorder(),
          ),
          items: [
            for (final o in all)
              DropdownMenuItem(
                value: o,
                child: Text(adminOptionLabel(o), style: const TextStyle(fontSize: 12)),
              ),
          ],
          onChanged: (v) => setState(() => _values[key] = v ?? ''),
        ),
      );
    }
    final complex = value is Map || value is List;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TextField(
        controller: _controllers[key],
        maxLines: complex ? 4 : 1,
        decoration: InputDecoration(
          labelText: adminKeyLabel(key),
          isDense: true,
          border: const OutlineInputBorder(),
          suffixText: complex ? 'JSON' : null,
        ),
        style: TextStyle(
            fontSize: 12,
            fontFamily: complex ? 'monospace' : null),
        onChanged: (v) => _values[key] = _parse(key, v),
      ),
    );
  }

  /// 容量输入：直接填数字，单位可切换，保存时自动换算回字节。
  Widget _capacityField(String key) {
    final unit = _capacityUnits[key] ?? 'GB';
    final controller = _capacityControllers[key]!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: adminKeyLabel(key),
                helperText: AppLocalizations.of(context)
                    .t('以{unit}为单位填写，如 10 表示 10{unit}', args: {'unit': unit}),
                isDense: true,
                border: const OutlineInputBorder(),
              ),
              style: const TextStyle(fontSize: 12),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 76,
            child: DropdownButtonFormField<String>(
              value: unit,
              isDense: true,
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              ),
              items: const [
                DropdownMenuItem(value: 'MB', child: Text('MB', style: TextStyle(fontSize: 12))),
                DropdownMenuItem(value: 'GB', child: Text('GB', style: TextStyle(fontSize: 12))),
                DropdownMenuItem(value: 'TB', child: Text('TB', style: TextStyle(fontSize: 12))),
              ],
              onChanged: (next) {
                if (next == null) return;
                final oldFactor = _capacityFactors[unit]!;
                final newFactor = _capacityFactors[next]!;
                final amount = double.tryParse(controller.text.trim()) ?? 0;
                final bytes = amount * oldFactor;
                setState(() {
                  _capacityUnits[key] = next;
                  controller.text = _formatCapacity(bytes / newFactor);
                });
              },
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: context.appColors.contentBg,
      appBar: AppBar(
        backgroundColor: context.appColors.headerBg,
        surfaceTintColor: Colors.transparent,
        title: Text(
          '${widget.initial == null ? l10n.t('新增') : l10n.t('编辑')} · ${widget.title}',
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          if (widget.initial != null && _id != null)
            IconButton(
              tooltip: l10n.t('删除'),
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
          IconButton(
            tooltip: l10n.t('保存'),
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save_outlined),
            onPressed: _saving ? null : _save,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(l10n.t('详情加载失败'),
                        style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.error)),
                  ),
                // 官方表单按分区组织；这里按字段原名分区展示，保证"全部属性"。
                for (final entry in _values.entries) _field(entry.key, entry.value),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: Text(l10n.t('保存')),
                ),
              ],
            ),
    );
  }
}
