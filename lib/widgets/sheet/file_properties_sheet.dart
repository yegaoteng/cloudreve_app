import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/date_time.dart';
import '../../core/i18n/app_localizations.dart';
import '../../core/network/cloudreve_api.dart';
import '../../models/file_item.dart';
import '../../providers/api_provider.dart';
import '../file/file_icon.dart';
import '../file/file_thumbnail.dart';

/// 原版风格「详情 / 属性」面板（对齐官方 Sidebar/Details.tsx 的信息分组）：
/// 缩略图 → 媒体信息 → 自定义属性 → 基本信息 → 标签 → 文件 Blob → 全部属性。
///
/// 数据源是官方同一接口 `GET /file/info?uri=...&extended=true`。
class FilePropertiesSheet extends ConsumerStatefulWidget {
  final FileItem file;
  final CloudreveApi? api;

  /// 面板里的「选择」动作（长按原本用于进入多选，这里保留入口）。
  final VoidCallback? onSelect;

  const FilePropertiesSheet({
    super.key,
    required this.file,
    this.api,
    this.onSelect,
  });

  @override
  ConsumerState<FilePropertiesSheet> createState() =>
      _FilePropertiesSheetState();
}

class _FilePropertiesSheetState extends ConsumerState<FilePropertiesSheet> {
  Map<String, dynamic>? _info;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  CloudreveApi get _api => widget.api ?? ref.read(apiProvider);

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.getFileInfo(widget.file.path);
      if (mounted) setState(() => _info = data);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Map<String, dynamic> get _metadata {
    final raw = _info?['metadata'] ?? widget.file.metadata;
    if (raw is Map) return raw.map((k, v) => MapEntry('$k', v));
    return widget.file.metadata;
  }

  Map<String, dynamic> get _extended {
    final raw = _info?['extended_info'];
    return raw is Map ? raw.cast<String, dynamic>() : {};
  }

  /// metadata 键 → 中文名（官方 MediaInfo.tsx 的分组一致）。
  static const Map<String, String> _metaLabels = {
    'exif:longitude': '经度',
    'exif:latitude': '纬度',
    'exif:altitude': '海拔',
    'exif:artist': '作者',
    'exif:copy_right': '版权',
    'exif:camera_model': '相机型号',
    'exif:camera_make': '相机制造商',
    'exif:camera_owner_name': '相机所有者',
    'exif:body_serial_number': '机身序列号',
    'exif:lens_make': '镜头制造商',
    'exif:lens_model': '镜头型号',
    'exif:software': '软件',
    'exif:exposure_time': '曝光时间',
    'exif:f': '光圈',
    'exif:aperture_value': '光圈值',
    'exif:focal_length': '焦距',
    'exif:iso': 'ISO',
    'exif:x': '宽度',
    'exif:y': '高度',
    'exif:orientation': '方向',
    'exif:taken_at': '拍摄时间',
    'exif:flash': '闪光灯',
    'exif:image_description': '图像描述',
    'exif:projection_type': '投影类型',
    'exif:exposure_bias': '曝光补偿',
    'music:title': '曲目标题',
    'music:artist': '艺术家',
    'music:album': '专辑',
    'stream:title': '标题',
    'stream:duration': '时长',
    'stream:format': '容器格式',
    'stream:formatLong': '格式全称',
    'stream:bitrate': '比特率',
    'stream:description': '描述',
    'geocoding:street': '街道',
    'geocoding:locality': '地区',
    'customize:icon_color': '图标颜色',
    'customize:emoji': 'Emoji 图标',
    'customize:live_photo': 'Live Photo',
    'sys:shared_redirect': '分享跳转',
    'sys:shared_owner': '分享者',
    'sys:restore_uri': '原始位置',
    'sys:expected_collect_time': '回收时间',
    'sys:fulltext_index': '全文索引',
    'thumb:disabled': '禁用缩略图',
  };

  String _metaLabel(String key) {
    final fixed = _metaLabels[key];
    if (fixed != null) return AppLocalizations.of(context).t(fixed);
    if (key.startsWith('tag:')) {
      return AppLocalizations.of(context)
          .t('标签：{name}', args: {'name': key.substring(4)});
    }
    return key;
  }

  List<MapEntry<String, dynamic>> _metaGroup(String prefix) => _metadata
      .entries
      .where((e) => e.key.startsWith(prefix) && e.value != null && '${e.value}'.isNotEmpty)
      .toList();

  String _parentPath(String path) {
    final idx = path.lastIndexOf('/');
    if (idx <= 0) return '/';
    return path.substring(0, idx);
  }

  DateTime? _parseDate(dynamic value) =>
      value == null ? null : DateTime.tryParse('$value');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) => Material(
        color: scheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Row(
                children: [
                  FileThumbnail(file: widget.file, size: 44, api: widget.api),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.file.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600)),
                        Text(
                          widget.file.isFolder
                              ? l10n.t('文件夹')
                              : l10n.t('文件'),
                          style: TextStyle(
                              fontSize: 12, color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.t('刷新'),
                    icon: const Icon(Icons.refresh, size: 20),
                    onPressed: _load,
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  if (_loading && _info == null)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  if (_error != null)
                    _section(l10n.t('提示'), [
                      _row(l10n.t('详情加载失败'), '$_error'),
                    ], scheme),
                  _basicSection(l10n, scheme),
                  _mediaSection(l10n, scheme),
                  _propsSection(l10n, scheme),
                  _tagsSection(l10n, scheme),
                  _dataSection(l10n, scheme),
                  _rawSection(l10n, scheme),
                ],
              ),
            ),
            if (widget.onSelect != null)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onSelect?.call();
                      },
                      icon: const Icon(Icons.check_circle_outline, size: 18),
                      label: Text(l10n.t('选择')),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _section(String title, List<Widget> children, ColorScheme scheme) {
    if (children.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: scheme.primary)),
          const SizedBox(height: 4),
          ...children,
        ],
      ),
    );
  }

  Widget _row(String key, String value) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 104,
            child: Text(key,
                style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
          Expanded(
            child: SelectableText(value, style: const TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Widget _basicSection(AppLocalizations l10n, ColorScheme scheme) {
    final info = _info ?? {};
    final policy = _extended['storage_policy'];
    final entities = _extended['entities'];
    var encrypted = 0;
    var total = 0;
    if (entities is List) {
      total = entities.length;
      for (final e in entities) {
        if (e is Map && e['encrypted_with'] != null) encrypted++;
      }
    }
    final created = _parseDate(info['created_at']) ?? widget.file.createdAt;
    final updated = _parseDate(info['updated_at']) ?? widget.file.updatedAt;
    final size = (info['size'] as num?)?.toInt() ?? widget.file.size;
    return _section(l10n.t('基本信息'), [
      _row(l10n.t('类型'),
          widget.file.isFolder ? l10n.t('文件夹') : l10n.t('文件')),
      _row(l10n.t('父目录'), _parentPath(widget.file.path)),
      _row(l10n.t('创建时间'), formatDateTime(created)),
      _row(l10n.t('修改时间'), formatDateTime(updated)),
      if (!widget.file.isFolder) ...[
        _row(l10n.t('大小'), formatSize(size)),
        _row(l10n.t('字节'), '$size'),
      ],
      _row(l10n.t('路径'), widget.file.path),
      _row(l10n.t('ID'), widget.file.id.isEmpty ? (info['id']?.toString() ?? '') : widget.file.id),
      if (policy is Map)
        _row(l10n.t('存储策略'), '${policy['name'] ?? ''}'),
      if (total > 0)
        _row(l10n.t('加密状态'),
            encrypted == total ? l10n.t('完全加密') : (encrypted > 0 ? l10n.t('部分加密') : l10n.t('未加密'))),
      if (info['type'] != null) _row(l10n.t('类型代码'), '${info['type']}'),
      if (info['primary_entity'] != null)
        _row(l10n.t('主实体'), '${info['primary_entity']}'),
      if (info['owned'] != null) _row(l10n.t('所有者'), '${info['owned']}'),
      if (info['shared'] != null) _row(l10n.t('已分享'), '${info['shared']}'),
      if (widget.file.isShareShortcut)
        _row(l10n.t('符号链接'), l10n.t('是')),
    ], scheme);
  }

  Widget _mediaSection(AppLocalizations l10n, ColorScheme scheme) {
    final groups = [
      ('exif:', l10n.t('EXIF 信息')),
      ('music:', l10n.t('音乐信息')),
      ('stream:', l10n.t('媒体流信息')),
      ('geocoding:', l10n.t('地理编码')),
    ];
    final widgets = <Widget>[];
    for (final group in groups) {
      final entries = _metaGroup(group.$1);
      if (entries.isEmpty) continue;
      widgets.add(Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(group.$2,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ));
      for (final e in entries) {
        widgets.add(_row(_metaLabel(e.key), '${e.value}'));
      }
    }
    return _section(l10n.t('媒体信息'), widgets, scheme);
  }

  Widget _propsSection(AppLocalizations l10n, ColorScheme scheme) {
    final entries = [
      ..._metaGroup('customize:'),
      ..._metaGroup('sys:'),
      ..._metaGroup('thumb:'),
    ];
    return _section(
      l10n.t('自定义属性'),
      [for (final e in entries) _row(_metaLabel(e.key), '${e.value}')],
      scheme,
    );
  }

  Widget _tagsSection(AppLocalizations l10n, ColorScheme scheme) {
    final tags = _metaGroup('tag:');
    return _section(
      l10n.t('标签'),
      tags.isEmpty
          ? []
          : [
              Wrap(
                spacing: 6,
                children: [
                  for (final e in tags)
                    Chip(
                      label: Text('${e.value}',
                          style: const TextStyle(fontSize: 11)),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
      scheme,
    );
  }

  Widget _dataSection(AppLocalizations l10n, ColorScheme scheme) {
    final entities = _extended['entities'];
    if (entities is! List || entities.isEmpty) return const SizedBox.shrink();
    return _section(l10n.t('文件 Blob'), [
      for (var i = 0; i < entities.length; i++)
        _row(
          l10n.t('版本 {n}', args: {'n': '${i + 1}'}),
          entities[i] is Map
              ? '${formatSize((entities[i]['size'] as num?)?.toInt() ?? 0)}  ·  ${entities[i]['source'] ?? ''}'
              : '${entities[i]}',
        ),
    ], scheme);
  }

  Widget _rawSection(AppLocalizations l10n, ColorScheme scheme) {
    final info = _info ?? {};
    if (info.isEmpty) return const SizedBox.shrink();
    return _section(l10n.t('全部属性'), [
      const SizedBox(height: 4),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: SelectableText(
          _prettyJson(info),
          style: const TextStyle(fontSize: 10, fontFamily: 'monospace'),
        ),
      ),
    ], scheme);
  }

  String _prettyJson(Map<String, dynamic> data) {
    const indent = '  ';
    String encode(Object? value, int level) {
      if (value is Map) {
        if (value.isEmpty) return '{}';
        final pad = indent * (level + 1);
        final items = value.entries
            .map((e) => '$pad"${e.key}": ${encode(e.value, level + 1)}')
            .join(',\n');
        return '{\n$items\n${indent * level}}';
      }
      if (value is List) {
        if (value.isEmpty) return '[]';
        final pad = indent * (level + 1);
        return '[\n${value.map((e) => '$pad${encode(e, level + 1)}').join(',\n')}\n${indent * level}]';
      }
      if (value is String) return '"${value.replaceAll('"', '\\"')}"';
      return '$value';
    }
    return encode(data, 0);
  }
}

/// 弹出原版风格属性面板。
Future<void> showFileProperties(
  BuildContext context, {
  required FileItem file,
  CloudreveApi? api,
  VoidCallback? onSelect,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => FilePropertiesSheet(
      file: file,
      api: api,
      onSelect: onSelect,
    ),
  );
}
