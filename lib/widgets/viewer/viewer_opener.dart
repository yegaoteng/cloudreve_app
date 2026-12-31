import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/app_localizations.dart';
import '../../core/navigation/app_page_route.dart';
import '../../models/file_item.dart';
import '../../models/viewer.dart';
import '../../providers/explorer_config_provider.dart';
import '../../providers/music_provider.dart';
import '../../widgets/music/music_player_panel.dart';
import 'image_viewer.dart';
import 'video_player_viewer.dart';
import 'web_file_viewer.dart';

/// 取小写扩展名（无扩展名时为空串）。
String fileExtension(String name) {
  final dot = name.lastIndexOf('.');
  if (dot < 0 || dot == name.length - 1) return '';
  return name.substring(dot + 1).toLowerCase();
}

/// 后端 `inventory/setting.go` 的默认文件应用清单。
/// 站点 `/site/config/explorer` 不可用时用它兜底，保证各类文件仍有打开方式。
const Map<String, List<String>> _defaultViewerIds = {
  'music': ['mp3', 'ogg', 'wav', 'flac', 'm4a'],
  'epub': ['epub'],
  'pdf': ['pdf'],
  'video': ['mp4', 'mkv', 'webm', 'avi', 'mov', 'm3u8', 'flv'],
  'markdown': ['md'],
  'drawio': ['drawio', 'dwb'],
  'image': ['bmp', 'png', 'gif', 'jpg', 'jpeg', 'svg', 'webp', 'heic', 'heif'],
  'monaco': [
    'md', 'txt', 'json', 'php', 'py', 'bat', 'c', 'h', 'cpp', 'hpp', 'cs',
    'css', 'dockerfile', 'go', 'html', 'htm', 'ini', 'java', 'js', 'jsx',
    'less', 'lua', 'sh', 'sql', 'xml', 'yaml', 'yml', 'log', 'conf', 'toml'
  ],
  'excalidraw': ['excalidraw'],
  'archive': ['zip', '7z', 'rar'],
  'model3d': ['glb', 'gltf', 'fbx', 'obj', 'stl', 'ply'],
  'googledocs': [
    'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'pages', 'ai', 'psd',
    'tiff', 'dxf', 'eps', 'ps', 'ttf', 'xps'
  ],
};

const Map<String, String> _defaultViewerLabels = {
  'music': '音乐播放器',
  'epub': 'EPUB 阅读器',
  'pdf': 'PDF 阅读器',
  'video': 'Artplayer',
  'markdown': 'Markdown 编辑器',
  'drawio': 'draw.io',
  'image': '图片查看器',
  'monaco': 'Monaco 编辑器',
  'photopea': 'Photopea',
  'excalidraw': 'Excalidraw',
  'archive': '压缩包预览',
  'model3d': '3D 模型',
  'googledocs': 'Google 文档预览',
  'm365online': 'Office Online',
};

SiteViewer _fallbackViewer(String id) => SiteViewer(
      id: id,
      type: id == 'googledocs' || id == 'm365online'
          ? ViewerTypes.custom
          : ViewerTypes.builtin,
      displayName: _defaultViewerLabels[id] ?? id,
      url: id == 'googledocs'
          ? 'https://docs.google.com/gview?url={\$src}&embedded=true'
          : (id == 'm365online'
              ? 'https://view.officeapps.live.com/op/view.aspx?src={\$src}'
              : null),
    );

/// 按扩展名列出可用 viewer（站点配置优先，缺省时用后端默认清单）。
List<SiteViewer> viewersForExtension(ExplorerConfig? config, String ext) {
  final fromSite = config?.viewersFor(ext) ?? [];
  if (fromSite.isNotEmpty) return fromSite;
  final result = <SiteViewer>[];
  _defaultViewerIds.forEach((id, exts) {
    if (exts.contains(ext)) {
      final viewer = config?.byId(id) ?? _fallbackViewer(id);
      if (!viewer.disabled) result.add(viewer);
    }
  });
  return result;
}

/// 选择打开方式：与原版 `openViewers` 一致的优先级
/// （唯一候选 → 默认映射 → 弹选择器）。
Future<SiteViewer?> pickViewer(
  BuildContext context,
  WidgetRef ref,
  FileItem file,
  List<SiteViewer> options,
) async {
  if (options.isEmpty) return null;
  final ext = fileExtension(file.name);
  final config = ref.read(explorerConfigProvider).valueOrNull;
  if (options.length == 1) return options.first;
  final defaultId = config?.defaultViewerMapping[ext];
  if (defaultId != null && defaultId.isNotEmpty) {
    final matched = options.where((e) => e.id == defaultId);
    if (matched.isNotEmpty) return matched.first;
  }
  if (!context.mounted) return options.first;
  return showModalBottomSheet<SiteViewer>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                AppLocalizations.of(sheetContext).t('打开方式'),
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          ...options.map(
            (viewer) => ListTile(
              leading: const Icon(Icons.open_in_new_outlined),
              title: Text(
                viewer.displayName.isEmpty
                    ? viewer.id
                    : (viewer.displayName.startsWith('fileManager.')
                        ? _defaultViewerLabels[viewer.id] ?? viewer.id
                        : viewer.displayName),
              ),
              subtitle: Text(viewer.id, style: const TextStyle(fontSize: 11)),
              onTap: () => Navigator.of(sheetContext).pop(viewer),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

/// 打开指定 viewer：图片/视频走 App 原生预览，其余交给官方文件应用页。
Future<void> launchViewer(
  BuildContext context, {
  required SiteViewer viewer,
  required FileItem file,
}) async {
  if (!context.mounted) return;
  if (viewer.id == BuiltInViewers.image) {
    Navigator.of(context).push(
      appZoomPageRoute(
          builder: (_) => ImageViewer(images: [file], initialIndex: 0)),
    );
    return;
  }
  if (viewer.id == BuiltInViewers.video) {
    Navigator.of(context).push(
      appZoomPageRoute(builder: (_) => VideoPlayerViewer(file: file)),
    );
    return;
  }
  Navigator.of(context).push(
    appZoomPageRoute(builder: (_) => WebFileViewer(viewer: viewer, file: file)),
  );
}

/// 打开一个文件（非图片/视频的兜底入口）：解析 viewer → 打开方式 → 预览。
Future<void> openWithViewers(
  BuildContext context,
  WidgetRef ref,
  FileItem file, {
  List<FileItem> siblings = const [],
}) async {
  final l10n = AppLocalizations.of(context);
  final ext = fileExtension(file.name);
  final config = ref.read(explorerConfigProvider).valueOrNull;
  final options = viewersForExtension(config, ext);
  final viewer = await pickViewer(context, ref, file, options);
  if (viewer == null) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.t('没有可用的文件应用'))),
      );
    }
    return;
  }
  if (!context.mounted) return;

  // 官方 music viewer：整个目录里同一扩展名的文件组成播放列表，
  // 由顶部音乐播放器控制台播放，不打开网页。
  if (viewer.id == BuiltInViewers.music) {
    final playlist = siblings
        .where((f) => viewer.exts.contains(fileExtension(f.name)))
        .toList();
    if (!playlist.any((f) => f.path == file.path)) playlist.add(file);
    final index = playlist.indexWhere((f) => f.path == file.path);
    // 先弹出控制台（幂等），按钮显示转圈；加载好之后才开始播放。
    unawaited(showMusicPlayerPanel(context));
    unawaited(ref.read(musicProvider.notifier).play(playlist, index < 0 ? 0 : index));
    return;
  }

  if (viewer.maxSize != null && file.size > viewer.maxSize!) {
    // 官方对超大文件只提示警告，不阻止打开。
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.t('文件超过该应用建议大小'))),
    );
  }
  await launchViewer(context, viewer: viewer, file: file);
}
