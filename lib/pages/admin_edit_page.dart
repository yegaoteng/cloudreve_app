import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n/app_localizations.dart';
import '../core/network/api_exception.dart';
import '../core/theme/app_colors.dart';
import '../providers/api_provider.dart';
import '../widgets/common/user_avatar.dart';
import '../widgets/liquid_glass/liquid_glass.dart';

/// 官方仪表盘编辑页的字段类型。
enum AdminFieldKind { text, number, toggle, select, readonly, capacity }

/// 一个官方表单字段：[key] 为提交给 upsert 接口的字段名，
/// [sources] 为从详情接口读取时的候选键（兼容蛇形 / 驼峰 / 嵌套前缀）。
class AdminFieldSpec {
  final String key;
  final String label;
  final AdminFieldKind kind;
  final List<String> options;
  final List<String> sources;

  const AdminFieldSpec(
    this.key,
    this.label, {
    this.kind = AdminFieldKind.text,
    this.options = const [],
    this.sources = const [],
  });
}

class AdminSectionSpec {
  final String title;
  final List<AdminFieldSpec> fields;

  const AdminSectionSpec(this.title, this.fields);
}

/// 官方 dashboard 表单：只列网页端真正渲染、真正可提交的字段，
/// 不再把详情接口返回的 JSON 全部摊成文本域（对应官方
/// UserForm / GroupForm / EditStoragePolicy / EditNode / EditOAuthClient）。
const Map<String, List<AdminSectionSpec>> officialEditForms = {
  'user': [
    AdminSectionSpec('基本信息', [
      AdminFieldSpec('email', 'Email'),
      AdminFieldSpec('nick', '昵称', sources: ['nick', 'nickname']),
      AdminFieldSpec('status', '用户状态', kind: AdminFieldKind.select,
          options: ['active', 'inactive', 'manual_banned', 'sys_banned', 'suspended']),
      AdminFieldSpec('group_users', '用户组', kind: AdminFieldKind.number,
          sources: ['group_users', 'group_users_id', 'group.id']),
      AdminFieldSpec('password', '密码'),
    ]),
    AdminSectionSpec('账户信息', [
      AdminFieldSpec('id', 'ID', kind: AdminFieldKind.readonly,
          sources: ['id', 'ID']),
      AdminFieldSpec('hash_id', 'Hash ID', kind: AdminFieldKind.readonly,
          sources: ['hash_id', 'hashId']),
      AdminFieldSpec('capacity', '容量', kind: AdminFieldKind.readonly,
          sources: ['capacity', 'storage', 'used_storage']),
      AdminFieldSpec('credit', '积分', kind: AdminFieldKind.readonly),
      AdminFieldSpec('created_at', '创建日期', kind: AdminFieldKind.readonly,
          sources: ['created_at', 'createdAt']),
      AdminFieldSpec('two_fa_enabled', '二步验证', kind: AdminFieldKind.readonly),
    ]),
  ],
  'group': [
    AdminSectionSpec('基本信息', [
      AdminFieldSpec('name', '用户组名'),
      AdminFieldSpec('max_storage', '初始容量', kind: AdminFieldKind.capacity),
      AdminFieldSpec('speed_limit', '下载限速', kind: AdminFieldKind.number),
      AdminFieldSpec('permissions', '权限集'),
      AdminFieldSpec('edges.storage_policies', '存储策略',
          kind: AdminFieldKind.readonly),
    ]),
    AdminSectionSpec('分享', [
      AdminFieldSpec('settings.source_batch', '批量生成外直链量限制',
          kind: AdminFieldKind.number),
      AdminFieldSpec('settings.redirected_source', '使用重定向的直链',
          kind: AdminFieldKind.toggle),
    ]),
    AdminSectionSpec('文件管理', [
      AdminFieldSpec('settings.compress_size', '待压缩文件最大大小',
          kind: AdminFieldKind.capacity),
      AdminFieldSpec('settings.decompress_size', '待解压文件最大大小',
          kind: AdminFieldKind.capacity),
      AdminFieldSpec('settings.max_walked_files', '最大遍历文件数',
          kind: AdminFieldKind.number),
      AdminFieldSpec('settings.trash_retention', '回收站保留时间 (秒)',
          kind: AdminFieldKind.number),
    ]),
    AdminSectionSpec('上传和下载', [
      AdminFieldSpec('settings.aria2_batch', '批量离线下载最大数量',
          kind: AdminFieldKind.number),
      AdminFieldSpec('settings.redirected_source', '使用重定向的直链',
          kind: AdminFieldKind.toggle),
    ]),
  ],
  'policy': [
    AdminSectionSpec('基本信息', [
      AdminFieldSpec('name', '名称'),
      AdminFieldSpec('type', '类型', kind: AdminFieldKind.select,
          options: ['local', 'remote', 'oss', 'qiniu', 'onedrive', 'cos',
            'upyun', 's3', 'ks3', 'obs', 'load_balance']),
      AdminFieldSpec('server', '服务器地址'),
      AdminFieldSpec('bucket_name', 'Bucket 名称'),
      AdminFieldSpec('is_private', '私有空间', kind: AdminFieldKind.toggle),
      AdminFieldSpec('access_key', 'Access Key'),
      AdminFieldSpec('secret_key', 'Secret Key'),
      AdminFieldSpec('max_size', '单文件最大大小', kind: AdminFieldKind.capacity),
      AdminFieldSpec('auto_rename', '自动重命名', kind: AdminFieldKind.toggle),
      AdminFieldSpec('dir_name_rule', '目录命名规则'),
      AdminFieldSpec('file_name_rule', '文件命名规则'),
      AdminFieldSpec('node_id', '存储节点', kind: AdminFieldKind.number),
    ]),
    AdminSectionSpec('存储与上传', [
      AdminFieldSpec('settings.token', '访问令牌'),
      AdminFieldSpec('settings.chunk_size', '分片大小',
          kind: AdminFieldKind.capacity),
      AdminFieldSpec('settings.tps_limit', 'TPS 限制',
          kind: AdminFieldKind.number),
      AdminFieldSpec('settings.s3_path_style', 'S3 Path Style',
          kind: AdminFieldKind.toggle),
      AdminFieldSpec('settings.region', '区域'),
      AdminFieldSpec('settings.server_side_endpoint', '服务端点'),
    ]),
    AdminSectionSpec('下载', [
      AdminFieldSpec('settings.custom_proxy', '自定义代理',
          kind: AdminFieldKind.toggle),
      AdminFieldSpec('settings.proxy_server', '代理服务器'),
      AdminFieldSpec('settings.internal_proxy', '内网代理',
          kind: AdminFieldKind.toggle),
      AdminFieldSpec('settings.use_cname', '使用 CNAME',
          kind: AdminFieldKind.toggle),
      AdminFieldSpec('settings.source_auth', '源站鉴权',
          kind: AdminFieldKind.toggle),
      AdminFieldSpec('settings.relay', '中继上传',
          kind: AdminFieldKind.toggle),
    ]),
    AdminSectionSpec('缩略图与媒体信息', [
      AdminFieldSpec('settings.thumb_max_size', '缩略图最大大小',
          kind: AdminFieldKind.capacity),
      AdminFieldSpec('settings.thumb_support_all_exts', '支持所有扩展名',
          kind: AdminFieldKind.toggle),
      AdminFieldSpec('settings.native_media_processing', '原生媒体处理',
          kind: AdminFieldKind.toggle),
    ]),
    AdminSectionSpec('加密', [
      AdminFieldSpec('settings.encryption', '启用加密',
          kind: AdminFieldKind.toggle),
    ]),
  ],
  'node': [
    AdminSectionSpec('基本信息', [
      AdminFieldSpec('name', '名称'),
      AdminFieldSpec('status', '节点状态', kind: AdminFieldKind.select,
          options: ['active', 'inactive', 'suspended']),
      AdminFieldSpec('type', '节点类型', kind: AdminFieldKind.select,
          options: ['master', 'slave']),
      AdminFieldSpec('server', '节点地址'),
      AdminFieldSpec('slave_key', '从机密钥'),
      AdminFieldSpec('capabilities', '能力集'),
      AdminFieldSpec('weight', '权重', kind: AdminFieldKind.number),
    ]),
    AdminSectionSpec('下载器设置', [
      AdminFieldSpec('settings.provider', '下载器',
          kind: AdminFieldKind.select, options: ['aria2', 'qbittorrent']),
      AdminFieldSpec('settings.interval', '轮询间隔',
          kind: AdminFieldKind.number),
      AdminFieldSpec('settings.wait_for_seeding', '等待做种',
          kind: AdminFieldKind.toggle),
    ]),
  ],
  'client': [
    AdminSectionSpec('OAuth 应用', [
      AdminFieldSpec('name', '名称'),
      AdminFieldSpec('guid', 'Client ID', kind: AdminFieldKind.readonly),
      AdminFieldSpec('secret', 'Client Secret', kind: AdminFieldKind.readonly),
      AdminFieldSpec('homepage_url', '主页地址'),
      AdminFieldSpec('is_enabled', '已启用', kind: AdminFieldKind.toggle),
      AdminFieldSpec('props.icon', '图标'),
      AdminFieldSpec('props.refresh_token_ttl', 'Refresh Token 有效期',
          kind: AdminFieldKind.number),
    ]),
  ],
  'file': [
    AdminSectionSpec('文件', [
      AdminFieldSpec('name', '文件名', kind: AdminFieldKind.readonly),
      AdminFieldSpec('size', '大小', kind: AdminFieldKind.readonly),
      AdminFieldSpec('created_at', '创建于', kind: AdminFieldKind.readonly,
          sources: ['created_at', 'createdAt']),
    ]),
  ],
};

const Map<String, String> _optionLabels = {
  'active': '正常',
  'inactive': '未激活',
  'manual_banned': '手动封禁',
  'sys_banned': '系统封禁',
  'suspended': '已暂停',
  'master': '主机',
  'slave': '从机',
  'aria2': 'Aria2',
  'qbittorrent': 'qBittorrent',
  'local': '本机存储',
  'remote': '远程存储',
  'oss': '阿里云 OSS',
  'qiniu': '七牛云',
  'onedrive': 'OneDrive',
  'cos': '腾讯云 COS',
  'upyun': '又拍云',
  's3': 'S3 兼容',
  'ks3': '金山 KS3',
  'obs': '华为 OBS',
  'load_balance': '负载均衡',
};

const Map<String, int> _capacityFactors = {
  'MB': 1048576,
  'GB': 1073741824,
  'TB': 1099511627776,
};

/// 管理面板条目的原生编辑页：1:1 复刻官方网页端的分区、字段与可修改项。
class AdminEditPage extends ConsumerStatefulWidget {
  final String title;
  final String apiPath;
  final String wrapKey;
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

class _AdminEditPageState extends ConsumerState<AdminEditPage> {
  /// 详情原始数据（扁平化为 settings.xxx / edges.xxx）。
  late Map<String, dynamic> _detail = {};
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, bool> _toggles = {};
  final Map<String, String> _selects = {};
  final Map<String, String> _capacityUnits = {};
  bool _saving = false;
  bool _loading = false;
  String? _error;
  String? _id;

  List<AdminSectionSpec> get _sections =>
      officialEditForms[widget.wrapKey] ?? const [];

  @override
  void initState() {
    super.initState();
    _detail = _flatten(widget.initial ?? {});
    _id = widget.initial?['id']?.toString();
    _sync();
    if (widget.initial != null && _id != null && _id != '0') _loadDetail();
  }

  Map<String, dynamic> _flatten(Map<String, dynamic> src) {
    final out = <String, dynamic>{};
    src.forEach((key, value) {
      if (value is Map &&
          const ['settings', 'edges', 'props', 'capacity'].contains(key)) {
        value.forEach((k, v) => out['$key.$k'] = v);
        out[key] = value;
      } else {
        out[key] = value;
      }
    });
    return out;
  }

  /// 官方字段在详情里可能用蛇形、驼峰或嵌套名，按顺序探测。
  Object? _source(AdminFieldSpec spec) {
    final short = spec.key.split('.').last;
    final camel = _camel(short);
    final candidates = <String>[
      ...spec.sources,
      spec.key,
      short,
      camel,
      'settings.$short',
      'edges.$short',
      'props.$short',
    ];
    for (final key in candidates) {
      if (_detail.containsKey(key) && _detail[key] != null) {
        return _detail[key];
      }
    }
    return null;
  }

  String _camel(String snake) {
    final parts = snake.split('_');
    if (parts.length < 2) return snake;
    return parts.first +
        parts.skip(1)
            .map((p) => p.isEmpty ? '' : '${p[0].toUpperCase()}${p.substring(1)}')
            .join();
  }

  String _textOf(Object? value) {
    if (value == null) return '';
    if (value is String) return value;
    if (value is num) return value == value.roundToDouble()
        ? '${value.toInt()}'
        : '$value';
    if (value is bool) return value ? '已启用' : '未启用';
    if (value is Map && value.containsKey('total')) {
      return '${_capacityText((value['total'] as num?)?.toInt() ?? 0)} / '
          '${_capacityText((value['used'] as num?)?.toInt() ?? 0)} 已用';
    }
    return const JsonEncoder.withIndent('  ').convert(value);
  }

  String _capacityText(int bytes) {
    if (bytes >= _capacityFactors['TB']!) {
      return '${(bytes / _capacityFactors['TB']!).toStringAsFixed(2)} TB';
    }
    if (bytes >= _capacityFactors['GB']!) {
      return '${(bytes / _capacityFactors['GB']!).toStringAsFixed(2)} GB';
    }
    if (bytes >= _capacityFactors['MB']!) {
      return '${(bytes / _capacityFactors['MB']!).toStringAsFixed(2)} MB';
    }
    return '$bytes B';
  }

  void _sync() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _controllers.clear();
    _toggles.clear();
    _selects.clear();
    for (final section in _sections) {
      for (final field in section.fields) {
        final value = _source(field);
        switch (field.kind) {
          case AdminFieldKind.toggle:
            _toggles[field.key] = value == true ||
                value == 1 ||
                '$value' == 'true';
            break;
          case AdminFieldKind.select:
            final text = value is String ? value : _textOf(value);
            _selects[field.key] = field.options.contains(text) ? text : '';
            break;
          case AdminFieldKind.capacity:
            final bytes = value is num ? value.toInt() : 0;
            final unit = bytes >= _capacityFactors['TB']!
                ? 'TB'
                : (bytes > 0 && bytes < _capacityFactors['GB']! ? 'MB' : 'GB');
            _capacityUnits[field.key] = unit;
            _controllers[field.key] = TextEditingController(
              text: _formatNumber(bytes / _capacityFactors[unit]!),
            );
            break;
          case AdminFieldKind.number:
          case AdminFieldKind.text:
            _controllers[field.key] =
                TextEditingController(text: value == null ? '' : _textOf(value));
            break;
          case AdminFieldKind.readonly:
            break;
        }
      }
    }
  }

  String _formatNumber(double value) =>
      value == value.roundToDouble() ? '${value.toInt()}' : value.toStringAsFixed(2);

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail =
          await ref.read(apiProvider).adminGetDetail(widget.apiPath, _id!);
      if (mounted) {
        setState(() {
          _detail = _flatten(detail);
          _sync();
        });
      }
    } catch (e) {
      // 详情接口不可用时保留列表行带来的字段。
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// 只提交官方表单里可编辑的字段，按官方嵌套结构组装。
  Map<String, dynamic> _collect() {
    final flat = <String, dynamic>{};
    for (final section in _sections) {
      for (final field in section.fields) {
        if (field.kind == AdminFieldKind.readonly) continue;
        switch (field.kind) {
          case AdminFieldKind.toggle:
            flat[field.key] = _toggles[field.key] ?? false;
            break;
          case AdminFieldKind.select:
            final v = _selects[field.key] ?? '';
            if (v.isNotEmpty) flat[field.key] = v;
            break;
          case AdminFieldKind.capacity:
            final factor = _capacityFactors[_capacityUnits[field.key] ?? 'GB']!;
            final amount = double.tryParse(
                    _controllers[field.key]?.text.trim() ?? '') ??
                0;
            flat[field.key] = (amount * factor).round();
            break;
          case AdminFieldKind.number:
            final raw = _controllers[field.key]?.text.trim() ?? '';
            final n = num.tryParse(raw);
            if (n != null) flat[field.key] = n;
            break;
          case AdminFieldKind.text:
            final raw = _controllers[field.key]?.text ?? '';
            // 密码为空表示不修改（官方 UserForm 的行为）。
            if (field.key == 'password' && raw.isEmpty) continue;
            flat[field.key] = raw;
            break;
          case AdminFieldKind.readonly:
            break;
        }
      }
    }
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

  /// 官方 UserForm 左列：头像 + 附加操作。
  List<Widget> _userActions() {
    if (widget.wrapKey != 'user' || _id == null) return const [];
    final avatar = _source(const AdminFieldSpec('avatar', '头像'));
    return [
      _sectionCard('头像', [
        Row(
          children: [
            CircleAvatar(
              radius: 30,
              backgroundColor:
                  Theme.of(context).colorScheme.primaryContainer,
              child: Icon(Icons.person_outline,
                  size: 30,
                  color: Theme.of(context).colorScheme.onPrimaryContainer),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                _optionLabel(avatar is String ? avatar : ''),
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _actionButton('校准存储空间', Icons.calculate_outlined, () async {
              try {
                await ref
                    .read(apiProvider)
                    .adminCalibrateUserStorage(_id!);
                _toast('存储空间校准成功');
                _loadDetail();
              } catch (e) {
                _toast('校准失败：$e');
              }
            }),
            _actionButton('移除头像', Icons.person_remove_outlined, () {
              _detail['avatar'] = '';
              _toast('已标记移除头像，保存后生效');
              setState(() {});
            }),
            _actionButton('关闭二步验证', Icons.lock_reset_outlined, () {
              _detail['two_fa_enabled'] = false;
              _toast('已标记关闭二步验证，保存后生效');
              setState(() {});
            }),
          ],
        ),
      ]),
    ];
  }

  String _optionLabel(String v) {
    if (v.isEmpty) return '无头像';
    if (v == 'file') return '本地头像';
    if (v == 'gravatar') return 'Gravatar';
    return v;
  }

  Widget _actionButton(String label, IconData icon, VoidCallback onPressed) =>
      OutlinedButton.icon(
        onPressed: _saving ? null : onPressed,
        icon: Icon(icon, size: 16),
        label: Text(label, style: const TextStyle(fontSize: 12)),
      );

  Widget _field(AdminFieldSpec field) {
    final scheme = Theme.of(context).colorScheme;
    switch (field.kind) {
      case AdminFieldKind.readonly:
        final value = _textOf(_source(field));
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(field.label,
                  style: TextStyle(fontSize: 11, color: scheme.primary)),
              const SizedBox(height: 4),
              Text(value.isEmpty ? '--' : value,
                  style: const TextStyle(fontSize: 13)),
              Divider(height: 12, color: scheme.outlineVariant),
            ],
          ),
        );
      case AdminFieldKind.toggle:
        return LiquidSwitchTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(field.label, style: const TextStyle(fontSize: 13)),
          value: _toggles[field.key] ?? false,
          onChanged: (v) => setState(() => _toggles[field.key] = v),
        );
      case AdminFieldKind.select:
        final current = _selects[field.key] ?? '';
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: DropdownButtonFormField<String>(
            value: current.isEmpty ? null : current,
            isDense: true,
            decoration: InputDecoration(
              labelText: field.label,
              isDense: true,
              border: const OutlineInputBorder(),
            ),
            items: [
              for (final o in field.options)
                DropdownMenuItem(
                  value: o,
                  child: Text(_optionLabels[o] ?? o,
                      style: const TextStyle(fontSize: 12)),
                ),
            ],
            onChanged: (v) => setState(() => _selects[field.key] = v ?? ''),
          ),
        );
      case AdminFieldKind.capacity:
        final unit = _capacityUnits[field.key] ?? 'GB';
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _controllers[field.key],
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: field.label,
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
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                  ),
                  items: const [
                    DropdownMenuItem(
                        value: 'MB',
                        child: Text('MB', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(
                        value: 'GB',
                        child: Text('GB', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(
                        value: 'TB',
                        child: Text('TB', style: TextStyle(fontSize: 12))),
                  ],
                  onChanged: (next) {
                    if (next == null) return;
                    final oldFactor = _capacityFactors[unit]!;
                    final newFactor = _capacityFactors[next]!;
                    final amount = double.tryParse(
                            _controllers[field.key]?.text.trim() ?? '') ??
                        0;
                    setState(() {
                      _capacityUnits[field.key] = next;
                      _controllers[field.key]?.text =
                          _formatNumber(amount * oldFactor / newFactor);
                    });
                  },
                ),
              ),
            ],
          ),
        );
      case AdminFieldKind.number:
      case AdminFieldKind.text:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: TextField(
            controller: _controllers[field.key],
            keyboardType: field.kind == AdminFieldKind.number
                ? TextInputType.number
                : null,
            obscureText: field.key == 'password',
            decoration: InputDecoration(
              labelText: field.label,
              isDense: true,
              border: const OutlineInputBorder(),
              helperText: field.key == 'password' ? '留空表示不修改' : null,
            ),
            style: const TextStyle(fontSize: 12),
          ),
        );
    }
  }

  /// 官方 SettingForm：分区标题 + 一组带标签的密集输入框。
  Widget _sectionCard(String title, List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: FrostedSurface(
          borderRadius: BorderRadius.circular(12),
          alpha: 150,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface.withAlpha(180),
              borderRadius: BorderRadius.circular(12),
              border:
                  Border.all(color: Theme.of(context).colorScheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                ...children,
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final name = _textOf(_source(const AdminFieldSpec('name', '名称')));
    return Scaffold(
      backgroundColor: context.appColors.contentBg,
      appBar: AppBar(
        backgroundColor: context.appColors.headerBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          widget.initial == null
              ? '新建 · ${widget.title}'
              : (name.isNotEmpty ? '编辑 $name' : '编辑 · ${widget.title}'),
          style: TextStyle(fontSize: 16, color: context.appColors.textPrimary),
        ),
        iconTheme: IconThemeData(color: context.appColors.textPrimary),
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
                for (final section in _sections)
                  _sectionCard(section.title, [
                    for (final field in section.fields) _field(field),
                  ]),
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
