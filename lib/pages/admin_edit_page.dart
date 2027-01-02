import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n/app_localizations.dart';
import '../core/network/api_exception.dart';
import '../core/theme/app_colors.dart';
import '../providers/api_provider.dart';
import '../widgets/common/user_avatar.dart';
import '../widgets/liquid_glass/liquid_glass.dart';

/// 官方后台编辑页的控件类型（对齐 MUI 的 Switch / DenseSelect /
/// DenseFilledTextField / SizeInput / MonacoEditor）。
enum OfficialFormKind { toggle, select, number, size, text, longtext, readonly }

/// 官方表单里的一个 SettingForm 条目。
class OfficialFormField {
  /// 提交路径：`name` / `settings.compress_size` / `perm:0` / `pro:xxx`。
  final String key;
  final String label;
  final String helper;
  final OfficialFormKind kind;
  final List<String> options;

  /// 官方 Collapse 的 in 条件：依赖字段为真时才显示。
  final String? depends;

  /// ProChip：网页端也是锁定态，App 里禁用并标 Pro。
  final bool pro;

  const OfficialFormField(
    this.key,
    this.label, {
    this.helper = '',
    this.kind = OfficialFormKind.text,
    this.options = const [],
    this.depends,
    this.pro = false,
  });

  bool get isPermission => key.startsWith('perm:');
  int get bit => isPermission ? int.tryParse(key.substring(5)) ?? -1 : -1;
  bool get isPro => pro || key.startsWith('pro:');
}

class OfficialFormSection {
  final String title;
  final List<OfficialFormField> fields;
  const OfficialFormSection(this.title, this.fields);
}

/// 官方 `GroupForm.tsx`：BasicInfoSection → ShareSection →
/// DefaultPinnedSection → FileManagementSection → UploadDownloadSection。
/// 开关全部落在 `permissions` 这个 base64 boolset 的对应权限位上，
/// 与官方 `GroupPermission` / Boolset 完全一致。
const List<OfficialFormSection> officialGroupForm = [
  OfficialFormSection('基本信息', [
    OfficialFormField('name', '用户组名', helper: '用户组的名称，用于向用户展示。'),
    OfficialFormField('edges.storage_policies', '可用存储策略',
        kind: OfficialFormKind.select,
        helper: '指定用户组可用的存储策略，修改此设置不会影响用户已上传的文件。可多选，用户可在选定范围内自由切换存储策略。（Pro）'),
    OfficialFormField('max_storage', '初始容量',
        kind: OfficialFormKind.size, helper: '用户组下的用户初始可用最大容量。'),
    OfficialFormField('perm:0', '管理员用户组',
        kind: OfficialFormKind.toggle,
        helper: '开启后，用户组下的用户将拥有管理员权限。'),
  ]),
  OfficialFormSection('分享', [
    OfficialFormField('perm:2', '创建分享链接',
        kind: OfficialFormKind.toggle, helper: '关闭后，用户无法创建分享链接。'),
    OfficialFormField('pro:shareFree', '无需购买分享链接',
        kind: OfficialFormKind.toggle,
        pro: true,
        helper: '开启后，用户无需购买即可访问所有付费分享链接。'),
    OfficialFormField('perm:7', '访问分享链接',
        kind: OfficialFormKind.toggle,
        helper: '关闭后，用户无法查看别人的分享链接。此项设置优先级高于分享链接的权限设置。'),
    OfficialFormField('pro:esclateAnonymity', '提升匿名用户权限',
        kind: OfficialFormKind.toggle,
        pro: true,
        helper: '开启后，用户可以为匿名用户设置更高权限 (修改/创建/删除)；关闭后，用户最高只能赋予匿名用户只读权限。更改此设置不会影响已设置的分享链接或文件。'),
  ]),
  OfficialFormSection('默认固定分享', [
    OfficialFormField('pro:defaultPinned', '默认固定分享',
        kind: OfficialFormKind.readonly,
        pro: true,
        helper: '此用户组的用户登录后，侧边栏会始终在最顶部展示这些分享快捷方式，用户无法取消固定。请通过数字 ID 搜索分享链接，你可在分享列表最左侧看到数字 ID。'),
  ]),
  OfficialFormSection('文件管理', [
    OfficialFormField('perm:3', 'WebDAV',
        kind: OfficialFormKind.toggle,
        helper: '关闭后，用户无法通过 WebDAV 协议连接至网盘。'),
    OfficialFormField('perm:6', 'WebDAV 代理',
        kind: OfficialFormKind.toggle,
        depends: 'perm:3',
        helper: '启用后，用户可以配置 WebDAV 下载经由 Cloudreve 中转。'),
    OfficialFormField('pro:migratePolicy', '存储策略转移',
        kind: OfficialFormKind.toggle,
        pro: true,
        helper: '是否用户创建存储策略转移任务。'),
    OfficialFormField('perm:5', '压缩/解压缩任务',
        kind: OfficialFormKind.toggle,
        helper: '开启后，用户可以在线压缩/解压缩文件。'),
    OfficialFormField('settings.compress_size', '待压缩文件最大大小',
        kind: OfficialFormKind.size,
        depends: 'perm:5',
        helper: '用户可创建的压缩任务的文件最大总大小，填写为 0 表示不限制。这一限制在创建压缩任务时不会检查，当执行时已处理原始文件总大小超过此限制时，任务会失败。'),
    OfficialFormField('settings.decompress_size', '待解压文件最大大小',
        kind: OfficialFormKind.size,
        depends: 'perm:5',
        helper: '用户可创建的解压缩任务的文件最大总大小，填写为 0 表示不限制。'),
    OfficialFormField('perm:9', '离线下载',
        kind: OfficialFormKind.toggle,
        helper: '是否允许用户创建离线下载任务。如需使用离线下载，还需要在节点列表中有开启离线下载功能的节点。'),
    OfficialFormField('settings.remote_download_options', '下载器任务参数',
        kind: OfficialFormKind.longtext,
        depends: 'perm:9',
        helper: 'qBittorrent 或 Aria2 下载器的任务额外配置参数，以 JSON 键值对格式书写，可用参数请查阅官方文档。'),
    OfficialFormField('settings.aria2_batch', '批量离线下载最大数量',
        kind: OfficialFormKind.number,
        depends: 'perm:9',
        helper: '批量创建离线下载时的最大数量，填写为 0 表示不限制。'),
    OfficialFormField('perm:12', '高级文件删除选项',
        kind: OfficialFormKind.toggle,
        helper: '开启后，用户在前台删除文件时可以选择是否保留物理文件，请只开放给可信用户组。'),
    OfficialFormField('pro:allowedNodes', '可用节点',
        kind: OfficialFormKind.readonly,
        pro: true,
        helper: '指定用户组可用的任务处理节点，留空表示全部节点都可用。用户只能在此列表内选择或被负载均衡分配节点。目前覆盖的任务范围是：离线下载、文件压缩或解压缩。'),
    OfficialFormField('pro:allowSelectNode', '允许选择节点',
        kind: OfficialFormKind.toggle,
        pro: true,
        helper: '开启后，用户可以在创建任务前选择处理节点；关闭后，系统会在用户组允许的节点下自动分配节点。'),
    OfficialFormField('settings.max_walked_files', '最大遍历文件数',
        kind: OfficialFormKind.number,
        helper: '在某些需要深层遍历文件的操作中，最大允许遍历的文件数。'),
    OfficialFormField('settings.trash_retention', '回收站保留时间 (秒)',
        kind: OfficialFormKind.number,
        helper: '回收站中文件的保留时长，超期后文件将被彻底删除。更改此设置不会影响已经在回收站中的文件。'),
  ]),
  OfficialFormSection('上传和下载', [
    OfficialFormField('perm:4', '服务端打包下载',
        kind: OfficialFormKind.toggle,
        helper: '是否允许用户多选文件使用服务端中转打包下载，关闭后，用户仍然可以使用纯 Web 端打包下载功能。'),
    OfficialFormField('source_batch.enabled', '获取直链',
        kind: OfficialFormKind.toggle,
        helper: '是否允许用户获取文件的直链。'),
    OfficialFormField('settings.source_batch', '批量生成外直链量限制',
        kind: OfficialFormKind.number,
        depends: 'source_batch.enabled',
        helper: '允许用户单次批量获取直链的最大文件数量，填写为 0 表示不允许获取直链。'),
    OfficialFormField('settings.redirected_source', '使用重定向的直链',
        kind: OfficialFormKind.toggle,
        depends: 'source_batch.enabled',
        helper: '推荐开启。开启后，用户获取的文件直链将由 Cloudreve 中转，链接较短。关闭后，用户获取的文件直链会变成文件的原始链接，且与文件版本绑定。部分存储策略在某些设置下获取的非中转直链无法保持永久有效，请参阅 Cloudreve 文档。'),
    OfficialFormField('perm:17', '重用已有直链',
        kind: OfficialFormKind.toggle,
        depends: 'settings.redirected_source',
        helper: '开启后，多次请求同一个文件的直链时，会重用已创建的中转直链。'),
    OfficialFormField('pro:folderDirectLink', '允许目录直链',
        kind: OfficialFormKind.toggle,
        pro: true,
        depends: 'settings.redirected_source',
        helper: '开启后，用户可针对目录生成直链，通过此直链可以直接访问到目录下的所有内容，且忽略文件权限设置。'),
    OfficialFormField('speed_limit', '下载限速',
        kind: OfficialFormKind.size,
        helper: '填写为 0 表示不限制。开启限制后，用户下载所有支持限速的存储策略下的文件时，每个线程的下载最大速度会被限制。'),
  ]),
];

/// 其它实体的官方表单：按 `UserForm` / `EditStoragePolicy` / `EditNode` /
/// `EditOAuthClient` 的字段顺序与可编辑项。
const Map<String, List<OfficialFormSection>> officialEntityForms = {
  'user': [
    OfficialFormSection('基本信息', [
      OfficialFormField('email', 'Email'),
      OfficialFormField('nick', '昵称'),
      OfficialFormField('status', '用户状态',
          kind: OfficialFormKind.select,
          options: ['active', 'inactive', 'manual_banned', 'sys_banned', 'suspended']),
      OfficialFormField('group_users', '用户组', kind: OfficialFormKind.number),
      OfficialFormField('password', '密码', helper: '留空表示不修改'),
    ]),
    OfficialFormSection('账户信息', [
      OfficialFormField('id', 'ID', kind: OfficialFormKind.readonly),
      OfficialFormField('hash_id', 'Hash ID', kind: OfficialFormKind.readonly),
      OfficialFormField('capacity', '容量', kind: OfficialFormKind.readonly),
      OfficialFormField('credit', '积分', kind: OfficialFormKind.readonly),
      OfficialFormField('created_at', '创建日期', kind: OfficialFormKind.readonly),
      OfficialFormField('two_fa_enabled', '二步验证', kind: OfficialFormKind.readonly),
    ]),
  ],
  'policy': [
    OfficialFormSection('基本信息', [
      OfficialFormField('name', '名称'),
      OfficialFormField('type', '类型', kind: OfficialFormKind.select,
          options: ['local', 'remote', 'oss', 'qiniu', 'onedrive', 'cos', 'upyun', 's3', 'ks3', 'obs']),
      OfficialFormField('server', 'EndPoint'),
      OfficialFormField('bucket_name', 'Bucket 名称'),
      OfficialFormField('is_private', '私有空间', kind: OfficialFormKind.toggle),
      OfficialFormField('access_key', 'Access Key'),
      OfficialFormField('secret_key', 'Secret Key'),
      OfficialFormField('max_size', '文件大小限制', kind: OfficialFormKind.size),
      OfficialFormField('auto_rename', '自动重命名', kind: OfficialFormKind.toggle),
      OfficialFormField('dir_name_rule', 'Blob 名称'),
      OfficialFormField('file_name_rule', '文件名正则规则'),
      OfficialFormField('node_id', '存储节点', kind: OfficialFormKind.number),
    ]),
    OfficialFormSection('存储与上传', [
      OfficialFormField('settings.token', 'Token 防盗链密钥'),
      OfficialFormField('settings.file_type', '允许的文件类型'),
      OfficialFormField('settings.chunk_size', '上传分片大小', kind: OfficialFormKind.size),
      OfficialFormField('settings.tps_limit', 'TPS 限制', kind: OfficialFormKind.number),
      OfficialFormField('settings.s3_path_style', '强制路径格式 Endpoint', kind: OfficialFormKind.toggle),
      OfficialFormField('settings.region', '地区代码'),
      OfficialFormField('settings.server_side_endpoint', '内网 EndPoint'),
    ]),
    OfficialFormSection('下载', [
      OfficialFormField('settings.custom_proxy', '自定义代理', kind: OfficialFormKind.toggle),
      OfficialFormField('settings.proxy_server', '反代服务器地址'),
      OfficialFormField('settings.internal_proxy', '内网代理', kind: OfficialFormKind.toggle),
      OfficialFormField('settings.use_cname', 'CDN 加速域名'),
      OfficialFormField('settings.source_auth', '源站鉴权', kind: OfficialFormKind.toggle),
      OfficialFormField('settings.relay', '下载中转', kind: OfficialFormKind.toggle),
    ]),
    OfficialFormSection('缩略图与媒体信息', [
      OfficialFormField('settings.thumb_max_size', '使用原生缩略图的最大文件大小', kind: OfficialFormKind.size),
      OfficialFormField('settings.thumb_support_all_exts', '对所有文件扩展名使用', kind: OfficialFormKind.toggle),
      OfficialFormField('settings.native_media_processing', '代理生成缩略图', kind: OfficialFormKind.toggle),
    ]),
    OfficialFormSection('文件加密', [
      OfficialFormField('settings.encryption', '启用文件加密', kind: OfficialFormKind.toggle),
    ]),
  ],
  'node': [
    OfficialFormSection('基本信息', [
      OfficialFormField('name', '名称'),
      OfficialFormField('status', '节点状态', kind: OfficialFormKind.select,
          options: ['active', 'inactive', 'suspended']),
      OfficialFormField('type', '节点类型', kind: OfficialFormKind.select,
          options: ['master', 'slave']),
      OfficialFormField('server', '节点地址'),
      OfficialFormField('slave_key', '从机密钥'),
      OfficialFormField('capabilities', '能力集'),
      OfficialFormField('weight', '权重', kind: OfficialFormKind.number),
    ]),
    OfficialFormSection('下载器设置', [
      OfficialFormField('settings.provider', '下载器',
          kind: OfficialFormKind.select, options: ['aria2', 'qbittorrent']),
      OfficialFormField('settings.interval', '轮询间隔', kind: OfficialFormKind.number),
      OfficialFormField('settings.wait_for_seeding', '等待做种', kind: OfficialFormKind.toggle),
    ]),
  ],
  'client': [
    OfficialFormSection('OAuth 应用', [
      OfficialFormField('name', '名称'),
      OfficialFormField('guid', 'Client ID', kind: OfficialFormKind.readonly),
      OfficialFormField('secret', 'Client Secret', kind: OfficialFormKind.readonly),
      OfficialFormField('homepage_url', '主页地址'),
      OfficialFormField('is_enabled', '已启用', kind: OfficialFormKind.toggle),
      OfficialFormField('props.icon', '图标'),
      OfficialFormField('props.refresh_token_ttl', 'Refresh Token 有效期', kind: OfficialFormKind.number),
    ]),
  ],
  'file': [
    OfficialFormSection('文件', [
      OfficialFormField('name', '文件名', kind: OfficialFormKind.readonly),
      OfficialFormField('size', '大小', kind: OfficialFormKind.readonly),
      OfficialFormField('created_at', '创建于', kind: OfficialFormKind.readonly),
    ]),
  ],
};

const Map<String, String> officialOptionLabels2 = {
  'active': '正常', 'inactive': '未激活', 'manual_banned': '手动封禁',
  'sys_banned': '系统封禁', 'suspended': '已暂停',
  'master': '主机', 'slave': '从机',
  'aria2': 'Aria2', 'qbittorrent': 'qBittorrent',
  'local': '本机存储', 'remote': '从机存储', 'oss': '阿里云 OSS',
  'qiniu': '七牛云', 'onedrive': 'OneDrive', 'cos': '腾讯云 COS',
  'upyun': '又拍云', 's3': 'Amazon S3', 'ks3': '金山 KS3', 'obs': '华为 OBS',
};

const Map<String, int> _sizeFactors = {
  'MB': 1048576,
  'GB': 1073741824,
  'TB': 1099511627776,
};

/// 官方 Boolset：base64 编码的位数组，第 i 位在 bytes[i>>3] 的 (i&7) 位。
Set<int> decodeBoolset(String value) {
  if (value.isEmpty) return <int>{};
  try {
    final bytes = base64Decode(value);
    final bits = <int>{};
    for (var i = 0; i < bytes.length * 8; i++) {
      if (((bytes[i >> 3] >> (i & 7)) & 1) == 1) bits.add(i);
    }
    return bits;
  } catch (_) {
    return <int>{};
  }
}

String encodeBoolset(Set<int> bits) {
  if (bits.isEmpty) return '';
  var max = 0;
  for (final b in bits) {
    if (b > max) max = b;
  }
  final bytes = Uint8List((max >> 3) + 1);
  for (final b in bits) {
    bytes[b >> 3] |= 1 << (b & 7);
  }
  return base64Encode(bytes);
}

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
  Map<String, dynamic> _raw = {};
  Map<String, dynamic> _flat = {};
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, bool> _toggles = {};
  final Map<String, String> _selects = {};
  final Map<String, String> _sizeUnits = {};
  List<String> _policyOptions = const [];
  bool _saving = false;
  bool _loading = false;
  String? _error;
  String? _id;

  List<OfficialFormSection> get _sections => widget.wrapKey == 'group'
      ? officialGroupForm
      : (officialEntityForms[widget.wrapKey] ?? const []);

  @override
  void initState() {
    super.initState();
    _raw = _normalizePolicy(_deepCopy(widget.initial ?? {}));
    _flat = _flatten(_raw);
    _id = widget.initial?['id']?.toString();
    _sync();
    if (widget.initial != null && _id != null && _id != '0') _loadDetail();
    if (widget.wrapKey == 'group') _loadPolicies();
  }

  Map<String, dynamic> _deepCopy(Map<String, dynamic> src) =>
      jsonDecode(jsonEncode(src)) as Map<String, dynamic>;

  /// 官方 `StoragePolicy.settings` 是 `PolicySetting` 对象，但后台详情接口
  /// （`GetStoragePolicyResponse` / ent）有时把 settings 以 JSON 字符串返回。
  /// 若原样回传给 `PUT /admin/policy/{id}`，Go 端反序列化
  /// `UpsertStoragePolicyService` 会报 "JSON marshall error"。
  /// 这里统一把 settings 还原成 Map，并剔除服务端回传的只读元数据。
  Map<String, dynamic> _normalizePolicy(Map<String, dynamic> src) {
    if (widget.wrapKey != 'policy') return src;
    final out = Map<String, dynamic>.from(src);
    final settings = out['settings'];
    if (settings is String) {
      try {
        final decoded = jsonDecode(settings);
        out['settings'] =
            decoded is Map ? Map<String, dynamic>.from(decoded) : <String, dynamic>{};
      } catch (_) {
        out['settings'] = <String, dynamic>{};
      }
    } else if (settings is Map) {
      out['settings'] = Map<String, dynamic>.from(settings);
    } else if (settings != null) {
      out['settings'] = <String, dynamic>{};
    }
    return out;
  }

  /// 提交存储策略时只保留官方 `StoragePolicy` 的可写字段。
  Map<String, dynamic> _sanitizePolicy(Map<String, dynamic> entity) {
    const allowed = {
      'id', 'name', 'type', 'server', 'bucket_name', 'is_private',
      'access_key', 'secret_key', 'max_size', 'auto_rename',
      'dir_name_rule', 'file_name_rule', 'node_id', 'settings',
    };
    final out = <String, dynamic>{};
    entity.forEach((key, value) {
      if (!allowed.contains(key)) return;
      if (value is num && value == value.roundToDouble()) {
        out[key] = value.toInt();
      } else {
        out[key] = value;
      }
    });
    final settings = out['settings'];
    out['settings'] = settings is Map
        ? Map<String, dynamic>.from(settings)
        : <String, dynamic>{};
    return out;
  }

  Map<String, dynamic> _flatten(Map<String, dynamic> src) {
    final out = <String, dynamic>{};
    src.forEach((key, value) {
      if (value is Map &&
          const ['settings', 'edges', 'props', 'capacity'].contains(key)) {
        value.forEach((k, v) => out['$key.$k'] = v);
      }
      out[key] = value;
    });
    return out;
  }

  Object? _flatValue(String key) {
    if (_flat.containsKey(key)) return _flat[key];
    final short = key.split('.').last;
    if (_flat.containsKey(short)) return _flat[short];
    if (_flat.containsKey('settings.$short')) return _flat['settings.$short'];
    // 驼峰回退
    final parts = short.split('_');
    if (parts.length > 1) {
      final camel = parts.first +
          parts.skip(1)
              .map((p) => p.isEmpty ? '' : '${p[0].toUpperCase()}${p.substring(1)}')
              .join();
      if (_flat.containsKey(camel)) return _flat[camel];
    }
    return null;
  }

  String _text(Object? value) {
    if (value == null) return '';
    if (value is String) return value;
    if (value is num) {
      return value == value.roundToDouble() ? '${value.toInt()}' : '$value';
    }
    if (value is bool) return value ? '已启用' : '未启用';
    if (value is Map && value.containsKey('total')) {
      final total = (value['total'] as num?)?.toInt() ?? 0;
      final used = (value['used'] as num?)?.toInt() ?? 0;
      return '${_sizeText(total)} / ${_sizeText(used)} 已用';
    }
    if (value is Map || value is List) {
      return const JsonEncoder.withIndent('  ').convert(value);
    }
    return '$value';
  }

  String _sizeText(int bytes) {
    if (bytes >= _sizeFactors['TB']!) {
      return '${(bytes / _sizeFactors['TB']!).toStringAsFixed(2)} TB';
    }
    if (bytes >= _sizeFactors['GB']!) {
      return '${(bytes / _sizeFactors['GB']!).toStringAsFixed(2)} GB';
    }
    if (bytes >= _sizeFactors['MB']!) {
      return '${(bytes / _sizeFactors['MB']!).toStringAsFixed(2)} MB';
    }
    return '$bytes B';
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(2);

  void _sync() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _controllers.clear();
    _toggles.clear();
    _selects.clear();
    final bits = decodeBoolset(_text(_flatValue('permissions')));
    final sourceBatch = (_flatValue('settings.source_batch') as num?)?.toInt() ?? 0;
    for (final section in _sections) {
      for (final f in section.fields) {
        if (f.isPro) continue;
        if (f.isPermission) {
          final on = f.bit >= 0 && bits.contains(f.bit);
          // 官方「重用已有直链」开关是 unique_direct_link 位取反。
          _toggles[f.key] = f.key == 'perm:17' ? !on : on;
          continue;
        }
        if (f.key == 'source_batch.enabled') {
          _toggles[f.key] = sourceBatch > 0;
          continue;
        }
        final value = _flatValue(f.key);
        switch (f.kind) {
          case OfficialFormKind.toggle:
            _toggles[f.key] =
                value == true || value == 1 || '$value' == 'true';
            break;
          case OfficialFormKind.select:
            final text = value is String ? value : _text(value);
            _selects[f.key] = f.options.contains(text) ? text : '';
            break;
          case OfficialFormKind.size:
            final bytes = value is num ? value.toInt() : 0;
            final unit = bytes >= _sizeFactors['TB']!
                ? 'TB'
                : (bytes > 0 && bytes < _sizeFactors['GB']! ? 'MB' : 'GB');
            _sizeUnits[f.key] = unit;
            _controllers[f.key] =
                TextEditingController(text: _fmt(bytes / _sizeFactors[unit]!));
            break;
          case OfficialFormKind.number:
          case OfficialFormKind.text:
          case OfficialFormKind.longtext:
            _controllers[f.key] =
                TextEditingController(text: value == null ? '' : _text(value));
            break;
          case OfficialFormKind.readonly:
            break;
        }
      }
    }
    // 存储策略下拉选项
    final current = _flatValue('edges.storage_policies');
    final currentId = current is Map ? '${current['id'] ?? ''}' : '';
    _selects['edges.storage_policies'] = currentId;
  }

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
          _raw = _normalizePolicy(_deepCopy(detail));
          _flat = _flatten(_raw);
          _sync();
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadPolicies() async {
    try {
      final rows = await ref.read(apiProvider).adminList('policy',
          rowsKey: 'policies', page: 1, pageSize: 100);
      if (mounted) {
        setState(() {
          _policyOptions = [
            for (final row in rows.rows) '${row['id'] ?? ''}|${row['name'] ?? ''}'
          ];
        });
      }
    } catch (_) {}
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// 官方 GroupSettingWrapper.submit：提交完整实体（不是 diff），
  /// 权限位重新编码成 base64 boolset，edges 只带 storage_policies.id。
  Map<String, dynamic> _collect() {
    final entity = _normalizePolicy(_deepCopy(_raw));
    final bits = decodeBoolset(_text(_flatValue('permissions')));
    String? permissions;
    for (final section in _sections) {
      for (final f in section.fields) {
        if (f.isPro || f.kind == OfficialFormKind.readonly) continue;
        final key = f.key;
        if (f.isPermission) {
          final on = _toggles[key] ?? false;
          final bit = f.bit;
          if (bit < 0) continue;
          // 官方「重用已有直链」= !enabled(unique_direct_link)
          final effective = key == 'perm:17' ? !on : on;
          if (effective) {
            bits.add(bit);
          } else {
            bits.remove(bit);
          }
          permissions = encodeBoolset(bits);
          continue;
        }
        if (key == 'source_batch.enabled') {
          _write(entity, 'settings.source_batch',
              (_toggles[key] ?? false) ? 1 : 0);
          continue;
        }
        Object? value;
        switch (f.kind) {
          case OfficialFormKind.toggle:
            value = _toggles[key] ?? false;
            break;
          case OfficialFormKind.select:
            value = _selects[key] ?? '';
            break;
          case OfficialFormKind.size:
            final factor = _sizeFactors[_sizeUnits[key] ?? 'GB']!;
            value = ((double.tryParse(_controllers[key]?.text.trim() ?? '') ?? 0) *
                    factor)
                .round();
            break;
          case OfficialFormKind.number:
            value = num.tryParse(_controllers[key]?.text.trim() ?? '') ?? 0;
            // 官方「获取直链」关闭时 source_batch 必须为 0。
            if (key == 'settings.source_batch') {
              final enabled = _toggles['source_batch.enabled'] ?? false;
              if (!enabled) {
                value = 0;
              } else if (value == 0) {
                // 官方打开「获取直链」时默认置 1。
                value = 1;
              }
            }
            break;
          case OfficialFormKind.text:
            final text = _controllers[key]?.text ?? '';
            if (key == 'password' && text.isEmpty) continue;
            value = text;
            break;
          case OfficialFormKind.longtext:
            final text = _controllers[key]?.text.trim() ?? '';
            if (text.isEmpty) {
              value = null;
            } else {
              try {
                value = jsonDecode(text);
              } catch (_) {
                value = text;
              }
            }
            break;
          case OfficialFormKind.readonly:
            continue;
        }
        if (key == 'edges.storage_policies') {
          final id = int.tryParse(value?.toString() ?? '') ?? 0;
          _write(entity, 'edges', <String, dynamic>{
            'storage_policies': <String, dynamic>{'id': id},
          });
        } else {
          _write(entity, key, value);
        }
      }
    }
    if (permissions != null) entity['permissions'] = permissions;
    if (widget.wrapKey == 'policy') return _sanitizePolicy(entity);
    return entity;
  }

  void _write(Map<String, dynamic> entity, String path, Object? value) {
    final i = path.indexOf('.');
    if (i < 0) {
      entity[path] = value;
      return;
    }
    final parent = path.substring(0, i);
    final child = path.substring(i + 1);
    Object? nested = entity[parent];
    if (nested is! Map) {
      nested = <String, dynamic>{};
      entity[parent] = nested;
    }
    (nested as Map)[child] = value;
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
              child: Text(l10n.t('取消'))),
          FilledButton(
              onPressed: () => Navigator.of(dialog).pop(true),
              child: Text(l10n.t('删除'))),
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

  List<Widget> _userActions() {
    if (widget.wrapKey != 'user' || _id == null) return const [];
    return [
      _card('头像', [
        Row(
          children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              child: Icon(Icons.person_outline,
                  size: 30,
                  color: Theme.of(context).colorScheme.onPrimaryContainer),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(_text(_flatValue('avatar')).isEmpty
                  ? '未设置头像'
                  : '当前头像：${_text(_flatValue('avatar'))}'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _action('校准存储空间', Icons.calculate_outlined, () async {
              try {
                await ref.read(apiProvider).adminCalibrateUserStorage(_id!);
                _toast('存储空间校准成功');
                _loadDetail();
              } catch (e) {
                _toast('校准失败：$e');
              }
            }),
            _action('移除头像', Icons.person_remove_outlined, () {
              _raw['avatar'] = '';
              _flat = _flatten(_raw);
              _toast('已标记移除头像，保存后生效');
              setState(() {});
            }),
            _action('关闭二步验证', Icons.lock_reset_outlined, () {
              _raw['two_fa_enabled'] = false;
              _flat = _flatten(_raw);
              _toast('已标记关闭二步验证，保存后生效');
              setState(() {});
            }),
          ],
        ),
      ]),
    ];
  }

  Widget _action(String label, IconData icon, VoidCallback onPressed) =>
      OutlinedButton.icon(
        onPressed: _saving ? null : onPressed,
        icon: Icon(icon, size: 16),
        label: Text(label, style: const TextStyle(fontSize: 12)),
      );

  /// 官方 SettingForm：标题 + 密集控件 + NoMarginHelperText 说明。
  Widget _field(OfficialFormField f) {
    final scheme = Theme.of(context).colorScheme;
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(f.label,
              style: TextStyle(fontSize: 12, color: scheme.primary)),
        ),
        if (f.isPro) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text('Pro',
                style: TextStyle(fontSize: 9, color: scheme.onPrimaryContainer)),
          ),
        ],
      ],
    );
    Widget control;
    switch (f.kind) {
      case OfficialFormKind.readonly:
        control = Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            f.isPro
                ? (f.helper.isNotEmpty ? f.helper : '此功能需要 Pro 版本')
                : (_text(_flatValue(f.key)).isEmpty
                    ? '--'
                    : _text(_flatValue(f.key))),
            style: TextStyle(
                fontSize: 12,
                color: f.isPro ? scheme.onSurfaceVariant : scheme.onSurface),
          ),
        );
        break;
      case OfficialFormKind.toggle:
        control = LiquidSwitchTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(f.label, style: const TextStyle(fontSize: 13)),
          value: f.isPro ? false : (_toggles[f.key] ?? false),
          onChanged: f.isPro
              ? (v) => _toast('此功能需要 Pro 版本')
              : (v) => setState(() => _toggles[f.key] = v),
        );
        break;
      case OfficialFormKind.select:
        final options = f.key == 'edges.storage_policies'
            ? _policyOptions
            : f.options;
        final value = _selects[f.key] ?? '';
        control = Padding(
          padding: const EdgeInsets.only(top: 6),
          child: DropdownButtonFormField<String>(
            value: value.isEmpty ? null : value,
            isDense: true,
            decoration: const InputDecoration(
              isDense: true,
              border: OutlineInputBorder(),
            ),
            items: [
              for (final o in options)
                DropdownMenuItem(
                  value: f.key == 'edges.storage_policies'
                      ? o.split('|').first
                      : o,
                  child: Text(
                    f.key == 'edges.storage_policies'
                        ? (o.contains('|') ? o.split('|').last : o)
                        : (officialOptionLabels2[o] ?? o),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
            onChanged: f.isPro
                ? null
                : (v) => setState(() => _selects[f.key] = v ?? ''),
          ),
        );
        break;
      case OfficialFormKind.size:
        final unit = _sizeUnits[f.key] ?? 'GB';
        control = Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _controllers[f.key],
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  style: const TextStyle(fontSize: 12),
                  enabled: !f.isPro,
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
                    final old = _sizeFactors[unit]!;
                    final amount = double.tryParse(
                            _controllers[f.key]?.text.trim() ?? '') ??
                        0;
                    setState(() {
                      _sizeUnits[f.key] = next;
                      _controllers[f.key]?.text =
                          _fmt(amount * old / _sizeFactors[next]!);
                    });
                  },
                ),
              ),
            ],
          ),
        );
        break;
      case OfficialFormKind.number:
      case OfficialFormKind.text:
      case OfficialFormKind.longtext:
        control = Padding(
          padding: const EdgeInsets.only(top: 6),
          child: TextField(
            controller: _controllers[f.key],
            keyboardType: f.kind == OfficialFormKind.number
                ? TextInputType.number
                : null,
            obscureText: f.key == 'password',
            maxLines: f.kind == OfficialFormKind.longtext ? 5 : 1,
            enabled: !f.isPro,
            decoration: const InputDecoration(
              isDense: true,
              border: OutlineInputBorder(),
            ),
            style: TextStyle(
                fontSize: 12,
                fontFamily:
                    f.kind == OfficialFormKind.longtext ? 'monospace' : null),
          ),
        );
        break;
    }
    final helper = f.helper.isNotEmpty &&
            f.kind != OfficialFormKind.readonly &&
            !(f.kind == OfficialFormKind.toggle && f.isPro)
        ? Padding(
            padding: const EdgeInsets.only(top: 3, bottom: 6),
            child: Text(f.helper,
                style: TextStyle(
                    fontSize: 10, color: scheme.onSurfaceVariant, height: 1.35)),
          )
        : const SizedBox(height: 8);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (f.kind != OfficialFormKind.toggle) label,
        control,
        helper,
      ],
    );
  }

  /// 官方 SettingSection：分区标题 + 一组 SettingForm 卡片。
  Widget _card(String title, List<Widget> children) => Padding(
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
                        fontSize: 15, fontWeight: FontWeight.w500)),
                const SizedBox(height: 10),
                ...children,
              ],
            ),
          ),
        ),
      );

  bool _visible(OfficialFormField f) {
    final dep = f.depends;
    if (dep == null) return true;
    return _toggles[dep] ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final name = _text(_flatValue('name'));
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
                  _card(section.title, [
                    for (final f in section.fields)
                      if (_visible(f)) _field(f),
                  ]),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: Text(l10n.t('保存')),
                ),
                const SizedBox(height: 60),
              ],
            ),
    );
  }
}
