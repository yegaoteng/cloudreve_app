import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n/admin_form_zh.dart';
import '../core/i18n/app_localizations.dart';
import '../core/network/api_exception.dart';
import '../core/theme/app_colors.dart';
import '../providers/api_provider.dart';
import '../widgets/common/user_avatar.dart';
import '../widgets/liquid_glass/liquid_glass.dart';

/// 管理面板条目的原生编辑页。
///
/// 布局与显示文字对齐官方 `GroupForm` / `UserForm` /
/// `EditStoragePolicy` / `EditNode` / `EditOAuthClient`：按官方分区顺序
/// 拆成卡片，字段名用官方 zh-CN 语言包文案；嵌套的 settings / edges /
/// props 展开成可编辑项，保存时重新组装回官方 upsert 的包装结构。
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

/// 官方 dashboard.ts 的 StoragePolicy / GroupEnt / UserEnt / Node 等字段，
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
        'settings': {
          'compress_size': 0,
          'decompress_size': 0,
          'remote_download_options': <String, dynamic>{},
          'source_batch': 0,
          'aria2_batch': 0,
          'max_walked_files': 0,
          'trash_retention': 0,
          'redirected_source': false,
        },
        'edges': <String, dynamic>{},
      };
    case 'user':
      return {
        'email': '',
        'nick': '',
        'status': 'active',
        'storage': 0,
        'credit': 0,
        'two_fa_enabled': false,
        'group_users': 0,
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
        'settings': {
          'provider': 'aria2',
          'interval': 0,
          'wait_for_seeding': false,
        },
      };
    case 'client':
      return {
        'name': '',
        'redirect_uris': <String>[],
        'scopes': <String>[],
        'is_enabled': true,
        'props': {
          'icon': '',
          'refresh_token_ttl': 0,
        },
      };
    case 'file':
      return {'name': '', 'type': 0, 'size': 0};
    default:
      return {};
  }
}

/// 官方 PolicyType / UserStatus / NodeType 与下载器选项。
const Map<String, List<String>> _selectOptions = {
  'type': [
    'local', 'remote', 'oss', 'qiniu', 'onedrive', 'cos', 'upyun',
    's3', 'ks3', 'obs', 'load_balance', 'master', 'slave'
  ],
  'status': ['active', 'inactive', 'manual_banned', 'sys_banned', 'suspended'],
  'provider': ['aria2', 'qbittorrent'],
  'settings.provider': ['aria2', 'qbittorrent'],
};

/// 容量类字段：官方用字节存储，界面换算成 GB / TB / MB 方便配置。
const Set<String> _capacityKeys = {
  'max_storage', 'storage', 'max_size', 'compress_size', 'decompress_size',
  'chunk_size', 'thumb_max_size', 'used_storage'
};

const Map<String, int> _capacityFactors = {
  'MB': 1048576,
  'GB': 1073741824,
  'TB': 1099511627776
};

class _AdminEditPageState extends ConsumerState<AdminEditPage> {
  late Map<String, dynamic> _values;
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, TextEditingController> _capacityControllers = {};
  final Map<String, String> _capacityUnits = {};
  bool _saving = false;
  bool _loading = false;
  String? _error;
  String? _id;

  @override
  void initState() {
    super.initState();
    _values = _flatten(widget.initial ?? _templateFor(widget.wrapKey));
    _id = widget.initial?['id']?.toString();
    _syncControllers();
    if (widget.initial != null && _id != null && _id != '0') _loadDetail();
  }

  /// 官方表单里的嵌套对象展开成 `settings.xxx` 便于逐项编辑。
  Map<String, dynamic> _flatten(Map<String, dynamic> src) {
    final out = <String, dynamic>{};
    src.forEach((key, value) {
      if (value is Map &&
          const ['settings', 'edges', 'props', 'public_state', 'private_state']
              .contains(key)) {
        value.forEach((k, v) => out['$key.$k'] = v);
      } else {
        out[key] = value;
      }
    });
    return out;
  }

  /// 保存时重新组装成官方 `{group: {...}, settings: {...}}` 结构。
  Map<String, dynamic> _nest(Map<String, dynamic> flat) {
    final out = <String, dynamic>{};
    for (final e in flat.entries) {
      final i = e.key.indexOf('.');
      if (i > 0) {
        final parent = e.key.substring(0, i);
        final child = e.key.substring(i + 1);
        final nested =
            out.putIfAbsent(parent, () => <String, dynamic>{}) as Map;
        nested[child] = e.value;
      } else {
        out[e.key] = e.value;
      }
    }
    return out;
  }

  Map<String, dynamic> _deepCopy(Map<String, dynamic> src) =>
      jsonDecode(jsonEncode(src)) as Map<String, dynamic>;

  bool _isCapacity(String key, Object? value) =>
      value is num && _capacityKeys.contains(key.split('.').last);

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
      if (_isCapacity(key, value)) {
        final bytes = (value as num).toInt();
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
          _values = _flatten(_deepCopy(detail));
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

  Map<String, dynamic> _collect() {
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
    return _nest(values);
  }

  Future<void> _save() async {
    if (_saving) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _saving = true);
    try {
      await ref.read(apiProvider).adminUpsert(
            widget.apiPath,
            wrapKey: widget.wrapKey,
            entity: _collect(),
            id: _id,
          );
      if (widget.wrapKey == 'user') avatarRevision.value++;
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

  /// 官方 UserForm 的附加操作：校准存储空间 / 打开用户文件 / 移除头像 /
  /// 关闭二步验证。
  List<Widget> _userActions() {
    if (widget.wrapKey != 'user' || _id == null) return const [];
    return [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            onPressed: _saving
                ? null
                : () async {
                    try {
                      await ref
                          .read(apiProvider)
                          .adminCalibrateUserStorage(_id!);
                      _toast('存储空间校准成功');
                      _loadDetail();
                    } catch (e) {
                      _toast('校准失败：$e');
                    }
                  },
            icon: const Icon(Icons.calculate_outlined, size: 16),
            label: const Text('校准存储空间', style: TextStyle(fontSize: 12)),
          ),
          OutlinedButton.icon(
            onPressed: () => _toast('打开用户文件（Pro 功能）：请在网页端操作'),
            icon: const Icon(Icons.folder_open_outlined, size: 16),
            label: const Text('打开用户文件', style: TextStyle(fontSize: 12)),
          ),
          OutlinedButton.icon(
            onPressed: () {
              _values['avatar'] = '';
              _toast('已标记移除头像，保存后生效');
              setState(() {});
            },
            icon: const Icon(Icons.person_remove_outlined, size: 16),
            label: const Text('移除头像', style: TextStyle(fontSize: 12)),
          ),
          OutlinedButton.icon(
            onPressed: () {
              _values['two_fa_enabled'] = false;
              _toast('已标记关闭二步验证，保存后生效');
              setState(() {});
            },
            icon: const Icon(Icons.lock_reset_outlined, size: 16),
            label: const Text('关闭二步验证', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
      const SizedBox(height: 12),
    ];
  }

  Widget _field(String key, Object? value) {
    final scheme = Theme.of(context).colorScheme;
    final label = adminFormLabel(widget.wrapKey, key);
    if (_isCapacity(key, value)) return _capacityField(key, label);
    if (value is bool) {
      return LiquidSwitchTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(label, style: const TextStyle(fontSize: 12)),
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
            labelText: label,
            isDense: true,
            border: const OutlineInputBorder(),
          ),
          items: [
            for (final o in all)
              DropdownMenuItem(
                value: o,
                child: Text(adminFormLabel(widget.wrapKey, o),
                    style: const TextStyle(fontSize: 12)),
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
          labelText: label,
          isDense: true,
          border: const OutlineInputBorder(),
          suffixText: complex ? 'JSON' : null,
          helperText: key.contains('.') ? key : null,
          helperStyle: TextStyle(fontSize: 9, color: scheme.onSurfaceVariant),
        ),
        style: TextStyle(
            fontSize: 12, fontFamily: complex ? 'monospace' : null),
        onChanged: (v) => _values[key] = _parse(key, v),
      ),
    );
  }

  Widget _capacityField(String key, String label) {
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
                labelText: label,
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

  /// 官方 SettingSection：每个分区一张卡片，字段按官方顺序排布。
  Widget _sectionCard(String title, List<Widget> fields) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: FrostedSurface(
          borderRadius: BorderRadius.circular(12),
          alpha: 150,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface.withAlpha(180),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                ...fields,
              ],
            ),
          ),
        ),
      );

  List<Widget> _buildSections() {
    final used = <String>{};
    final cards = <Widget>[];
    for (final section in adminFormSections[widget.wrapKey] ?? const []) {
      final fields = <Widget>[];
      for (final key in section.keys) {
        if (!_values.containsKey(key)) continue;
        used.add(key);
        fields.add(_field(key, _values[key]));
      }
      if (fields.isNotEmpty) cards.add(_sectionCard(section.title, fields));
    }
    final rest = _values.entries.where((e) => !used.contains(e.key)).toList();
    if (rest.isNotEmpty) {
      cards.add(_sectionCard('其他属性', [
        for (final e in rest) _field(e.key, e.value),
      ]));
    }
    return cards;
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
          widget.initial == null
              ? '${adminCreateLabel(widget.title)} · ${widget.title}'
              : (widget.wrapKey == 'group'
                  ? '编辑 ${_values['name'] ?? ''}'
                  : '编辑 · ${widget.title}'),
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
                ..._userActions(),
                ..._buildSections(),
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
