import 'admin_zh.dart';

/// 官方仪表盘 zh-CN/dashboard.json 里的字段文案与表单分区顺序。
///
/// App 管理面板的编辑页、列表表头、操作按钮统一从这里取显示文字，
/// 避免同一字段在网页端和 App 端叫法不同（例如 `max_storage` 在网页
/// 端叫「初始容量」、`nick` 叫「昵称」）。

/// 编辑页字段标签：先按「实体.字段」查，再按字段查，最后回退通用映射。
String adminFormLabel(String wrapKey, String field) {
  final short = field.split('.').last;
  return _scoped['$wrapKey.$field'] ??
      _scoped['$wrapKey.$short'] ??
      _labels[field] ??
      _labels[short] ??
      adminKeyLabel(short);
}

const Map<String, String> _labels = {
  // 用户组（GroupEnt / GroupSetting）
  'name': '名称',
  'nameOfGroup': '用户组名',
  'max_storage': '初始容量',
  'speed_limit': '下载限速',
  'permissions': '权限集',
  'total_users': '下属用户数',
  'compress_size': '待压缩文件最大大小',
  'decompress_size': '待解压文件最大大小',
  'remote_download_options': '下载器任务参数',
  'source_batch': '批量生成外直链量限制',
  'aria2_batch': '批量离线下载最大数量',
  'max_walked_files': '最大遍历文件数',
  'trash_retention': '回收站保留时间 (秒)',
  'redirected_source': '使用重定向的直链',
  // 用户（UserEnt / UserForm）
  'email': 'Email',
  'nick': '昵称',
  'status': '用户状态',
  'password': '密码',
  'storage': '已用空间',
  'used_storage': '已用空间',
  'credit': '积分',
  'group_users': '用户组',
  'two_fa_enabled': '二步验证',
  'created_at': '创建日期',
  'group_expired': '用户组过期日期',
  'origin_group': '原始用户组',
  'hash_id': 'ID',
  // 节点（Node / NodeSetting）
  'server': '节点地址',
  'slave_key': '从机密钥',
  'capabilities': '能力集',
  'weight': '权重',
  'provider': '下载器',
  'interval': '轮询间隔',
  'wait_for_seeding': '等待做种',
  // 存储策略（StoragePolicy / PolicySetting）
  'type': '类型',
  'bucket_name': 'Bucket 名称',
  'is_private': '私有空间',
  'access_key': 'Access Key',
  'secret_key': 'Secret Key',
  'max_size': '单文件最大大小',
  'auto_rename': '自动重命名',
  'dir_name_rule': '目录命名规则',
  'file_name_rule': '文件命名规则',
  'node_id': '存储节点',
  'token': '访问令牌',
  'file_type': '允许的文件类型',
  'od_redirect': 'OAuth 回调地址',
  'proxy_server': '代理服务器',
  'chunk_size': '分片大小',
  'tps_limit': 'TPS 限制',
  'region': '区域',
  'server_side_endpoint': '服务端点',
  'thumb_exts': '缩略图扩展名',
  'thumb_max_size': '缩略图最大大小',
  'media_meta_exts': '媒体信息扩展名',
  // OAuth 应用
  'guid': 'Client ID',
  'secret': 'Client Secret',
  'homepage_url': '主页地址',
  'redirect_uris': '重定向 URI',
  'scopes': '权限范围',
  'is_enabled': '已启用',
  'refresh_token_ttl': 'Refresh Token 有效期',
  'icon': '图标',
  // 通用
  'id': 'ID',
  'size': '大小',
  'createdAt': '创建于',
  'updated_at': '更新于',
  'entity_type': '实体类型',
  'reference_count': '引用次数',
  'source': '源',
};

const Map<String, String> _scoped = {
  'user.group_users': '用户组',
  'user.status': '用户状态',
  'user.storage': '已用空间',
  'node.type': '节点类型',
  'node.status': '节点状态',
  'node.server': '节点地址',
  'policy.type': '类型',
  'policy.max_size': '单文件最大大小',
  'client.name': '名称',
  'file.name': '文件名',
};

/// 官方编辑页的分区标题与字段顺序（对应 GroupForm / UserForm /
/// EditStoragePolicy 的 FormSections / EditNode / EditOAuthClient）。
class AdminFormSection {
  final String title;
  final List<String> keys;

  const AdminFormSection(this.title, this.keys);
}

const Map<String, List<AdminFormSection>> adminFormSections = {
  'group': [
    AdminFormSection('基本信息', [
      'name', 'max_storage', 'speed_limit', 'permissions',
      'edges.storage_policies'
    ]),
    AdminFormSection('分享', ['settings.source_batch', 'settings.redirected_source']),
    AdminFormSection('文件管理', [
      'settings.compress_size', 'settings.decompress_size',
      'settings.max_walked_files', 'settings.trash_retention',
      'settings.remote_download_options'
    ]),
    AdminFormSection('上传和下载', [
      'settings.aria2_batch', 'settings.aria2_batch_size',
      'settings.redirected_source', 'settings.trash_retention'
    ]),
  ],
  'user': [
    AdminFormSection('基本信息', [
      'email', 'nick', 'status', 'group_users', 'password',
      'two_fa_enabled', 'hash_id'
    ]),
    AdminFormSection('存储空间', ['storage', 'used_storage', 'credit']),
    AdminFormSection('用户组与日期', [
      'origin_group', 'group_expired', 'created_at'
    ]),
  ],
  'node': [
    AdminFormSection('基本信息', [
      'name', 'status', 'type', 'server', 'slave_key',
      'capabilities', 'weight'
    ]),
    AdminFormSection('下载器设置', [
      'settings.provider', 'settings.interval',
      'settings.wait_for_seeding', 'settings.qbittorrent',
      'settings.aria2'
    ]),
  ],
  'policy': [
    AdminFormSection('基本信息', [
      'name', 'type', 'server', 'bucket_name', 'is_private',
      'access_key', 'secret_key', 'max_size', 'auto_rename',
      'dir_name_rule', 'file_name_rule', 'node_id'
    ]),
    AdminFormSection('存储与上传', [
      'settings.token', 'settings.file_type',
      'settings.is_file_type_deny_list', 'settings.chunk_size',
      'settings.tps_limit', 'settings.s3_path_style',
      'settings.region', 'settings.server_side_endpoint'
    ]),
    AdminFormSection('下载', [
      'settings.custom_proxy', 'settings.proxy_server',
      'settings.internal_proxy', 'settings.use_cname',
      'settings.source_auth', 'settings.relay'
    ]),
    AdminFormSection('缩略图与媒体信息', [
      'settings.thumb_exts', 'settings.thumb_max_size',
      'settings.thumb_support_all_exts', 'settings.media_meta_exts',
      'settings.native_media_processing'
    ]),
    AdminFormSection('加密', ['settings.encryption']),
  ],
  'client': [
    AdminFormSection('OAuth 应用', [
      'name', 'guid', 'secret', 'homepage_url', 'redirect_uris',
      'scopes', 'is_enabled', 'props.icon', 'props.refresh_token_ttl'
    ]),
  ],
  'file': [
    AdminFormSection('文件', ['name', 'type', 'size']),
  ],
};

/// 官方列表表头（UserSetting / GroupSetting / NodeSetting / TaskList 等）。
const Map<String, List<String>> adminColumnLabels = {
  '用户': ['#', '昵称', 'Email', '用户组', '已用空间'],
  '用户组': ['#', '名称', '存储策略', '下属用户数', '最大容量'],
  '存储策略': ['名称', '类型', '文件实体', '占用空间'],
  '文件': ['#', '文件名', '大小', '占用空间', '所有者', '创建于'],
  '文件 Blob': ['#', '类型', '源', '大小', '存储策略', '引用次数', '创建于', '创建者'],
  '分享': ['#', '源文件', '浏览', '下载', '积分', '自动过期', '分享者', '分享于'],
  '后台任务': ['#', '类型', '状态', '用户', '节点', '创建于'],
  '节点': ['名称', '状态', '类型', '节点地址'],
  'OAuth 应用': ['名称', 'Client ID', '状态'],
};

/// 官方分区「新建」按钮文案。
String adminCreateLabel(String label) {
  switch (label) {
    case '用户组':
    case '用户':
      return '新建';
    case '节点':
      return '新建节点';
    case '存储策略':
      return '添加存储策略';
    case 'OAuth 应用':
      return '新建 OAuth 应用';
    case '文件':
      return '导入';
    default:
      return '新建';
  }
}
