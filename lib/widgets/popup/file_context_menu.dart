import 'package:flutter/material.dart';

import '../../core/i18n/app_localizations.dart';
import '../../models/file_item.dart';
import '../liquid_glass/liquid_glass.dart';

/// 官方 ContextMenu.tsx 的全部动作项（5 个分组 + 三个级联子菜单）。
enum FileContextAction {
  // part1 打开/传输
  uploadFiles,
  enter,
  uploadFolder,
  uploadFromClipboard,
  newRemoteDownload,
  open,
  openWith,
  download,
  extractArchive,
  createRemoteDownloadForTorrent,
  // part2 新建/组织
  newFolder,
  newFile,
  share,
  rename,
  copy,
  getSourceLink,
  copyDirectLink,
  // part3 级联菜单
  tags,
  organize,
  moreActions,
  newFileFromTemplate,
  // part4 定位/详情
  goToSharedLink,
  openParentFolder,
  viewDetails,
  // part5 恢复/删除/刷新
  restore,
  delete,
  refresh,
  // 级联子项（Tags / Organize / More）
  tagAdd,
  tagRemove,
  tagManage,
  pin,
  move,
  changeFolderColor,
  changeIcon,
  customProps,
  manageVersions,
  manageShares,
  manageDirectLinks,
  createArchive,
  resetThumbnail,
}

class _Entry {
  final FileContextAction action;
  final String label;
  final IconData icon;

  const _Entry(this.action, this.label, this.icon);
}

/// 按官方 fileManager 语言包给出的菜单项中文名与顺序。
List<List<_Entry>> _groups(FileItem file, bool hasSelection) {
  final isFolder = file.isFolder;
  final ext = file.name.contains('.')
      ? file.name.split('.').last.toLowerCase()
      : '';
  final isArchive = const [
    'zip', 'gz', 'xz', 'tar', 'rar', '7z', 'bz2'
  ].contains(ext);
  return [
    [
      const _Entry(FileContextAction.enter, '进入', Icons.login),
      if (!isFolder)
        const _Entry(FileContextAction.open, '打开', Icons.open_in_new),
      if (!isFolder)
        const _Entry(FileContextAction.openWith, '打开方式', Icons.apps_outlined),
      const _Entry(FileContextAction.download, '下载', Icons.download_outlined),
      if (isArchive)
        const _Entry(
            FileContextAction.extractArchive, '解压缩', Icons.folder_zip_outlined),
      if (ext == 'torrent')
        const _Entry(FileContextAction.createRemoteDownloadForTorrent,
            '为此种子创建离线下载任务', Icons.cloud_download_outlined),
      const _Entry(FileContextAction.uploadFiles, '上传文件', Icons.upload_file),
      const _Entry(FileContextAction.uploadFolder, '上传文件夹', Icons.drive_folder_upload_outlined),
      const _Entry(FileContextAction.uploadFromClipboard, '从剪贴板上传', Icons.content_paste),
      const _Entry(FileContextAction.newRemoteDownload, '新建离线下载', Icons.cloud_download_outlined),
    ],
    [
      const _Entry(FileContextAction.newFolder, '新建文件夹', Icons.create_new_folder_outlined),
      const _Entry(FileContextAction.newFile, '新建文件', Icons.note_add_outlined),
      const _Entry(FileContextAction.newFileFromTemplate, '从模板新建', Icons.description_outlined),
      const _Entry(FileContextAction.share, '创建分享链接', Icons.share_outlined),
      const _Entry(FileContextAction.rename, '重命名', Icons.drive_file_rename_outline),
      const _Entry(FileContextAction.copy, '复制', Icons.copy_all_outlined),
      const _Entry(FileContextAction.getSourceLink, '获取源链接', Icons.link_outlined),
      const _Entry(FileContextAction.copyDirectLink, '复制直链', Icons.content_copy_outlined),
    ],
    [
      const _Entry(FileContextAction.tags, '标签', Icons.label_outline),
      const _Entry(FileContextAction.organize, '整理', Icons.folder_copy_outlined),
      const _Entry(FileContextAction.moreActions, '更多操作', Icons.miscellaneous_services_outlined),
    ],
    [
      if (file.isShareShortcut)
        const _Entry(FileContextAction.goToSharedLink, '打开分享链接', Icons.link),
      const _Entry(FileContextAction.openParentFolder, '打开父目录', Icons.folder_outlined),
      const _Entry(FileContextAction.viewDetails, '查看详情', Icons.info_outline),
    ],
    [
      const _Entry(FileContextAction.refresh, '刷新', Icons.refresh),
      const _Entry(FileContextAction.delete, '删除', Icons.delete_outline),
    ],
  ];
}

const Map<FileContextAction, List<_Entry>> _submenus = {
  FileContextAction.tags: [
    _Entry(FileContextAction.tagAdd, '添加标签', Icons.label_outline),
    _Entry(FileContextAction.tagRemove, '移除标签', Icons.label_off_outlined),
    _Entry(FileContextAction.tagManage, '管理标签', Icons.edit_outlined),
  ],
  FileContextAction.organize: [
    _Entry(FileContextAction.pin, '固定', Icons.push_pin_outlined),
    _Entry(FileContextAction.move, '移动', Icons.drive_file_move_outline),
    _Entry(FileContextAction.changeFolderColor, '更改文件夹颜色', Icons.color_lens_outlined),
    _Entry(FileContextAction.changeIcon, '更改图标', Icons.emoji_symbols_outlined),
    _Entry(FileContextAction.customProps, '自定义属性', Icons.tune_outlined),
  ],
  FileContextAction.moreActions: [
    _Entry(FileContextAction.manageVersions, '管理版本', Icons.history_outlined),
    _Entry(FileContextAction.manageShares, '管理分享', Icons.share_outlined),
    _Entry(FileContextAction.manageDirectLinks, '管理直链', Icons.link_outlined),
    _Entry(FileContextAction.createArchive, '创建压缩文件', Icons.folder_zip_outlined),
    _Entry(FileContextAction.resetThumbnail, '重置缩略图', Icons.image_outlined),
  ],
};

const Map<FileContextAction, String> _actionLabels = {
  FileContextAction.uploadFiles: '上传文件',
  FileContextAction.enter: '进入',
  FileContextAction.uploadFolder: '上传文件夹',
  FileContextAction.uploadFromClipboard: '从剪贴板上传',
  FileContextAction.newRemoteDownload: '新建离线下载',
  FileContextAction.open: '打开',
  FileContextAction.openWith: '打开方式',
  FileContextAction.download: '下载',
  FileContextAction.extractArchive: '解压缩',
  FileContextAction.createRemoteDownloadForTorrent: '为此种子创建离线下载任务',
  FileContextAction.newFolder: '新建文件夹',
  FileContextAction.newFile: '新建文件',
  FileContextAction.share: '创建分享链接',
  FileContextAction.rename: '重命名',
  FileContextAction.copy: '复制',
  FileContextAction.getSourceLink: '获取源链接',
  FileContextAction.copyDirectLink: '复制直链',
  FileContextAction.tags: '标签',
  FileContextAction.organize: '整理',
  FileContextAction.moreActions: '更多操作',
  FileContextAction.newFileFromTemplate: '从模板新建',
  FileContextAction.goToSharedLink: '打开分享链接',
  FileContextAction.openParentFolder: '打开父目录',
  FileContextAction.viewDetails: '查看详情',
  FileContextAction.restore: '恢复',
  FileContextAction.delete: '删除',
  FileContextAction.refresh: '刷新',
  FileContextAction.tagAdd: '添加标签',
  FileContextAction.tagRemove: '移除标签',
  FileContextAction.tagManage: '管理标签',
  FileContextAction.pin: '固定',
  FileContextAction.move: '移动',
  FileContextAction.changeFolderColor: '更改文件夹颜色',
  FileContextAction.changeIcon: '更改图标',
  FileContextAction.customProps: '自定义属性',
  FileContextAction.manageVersions: '管理版本',
  FileContextAction.manageShares: '管理分享',
  FileContextAction.manageDirectLinks: '管理直链',
  FileContextAction.createArchive: '创建压缩文件',
  FileContextAction.resetThumbnail: '重置缩略图',
};

String fileContextActionLabel(FileContextAction action) =>
    _actionLabels[action] ?? '';

/// 已在原生端接通的动作；其余项在菜单里明确标注「未实现」。
const Set<FileContextAction> _implementedActions = {
  FileContextAction.enter,
  FileContextAction.open,
  FileContextAction.openWith,
  FileContextAction.download,
  FileContextAction.uploadFiles,
  FileContextAction.newRemoteDownload,
  FileContextAction.newFolder,
  FileContextAction.share,
  FileContextAction.rename,
  FileContextAction.getSourceLink,
  FileContextAction.copyDirectLink,
  FileContextAction.openParentFolder,
  FileContextAction.goToSharedLink,
  FileContextAction.viewDetails,
  FileContextAction.refresh,
  FileContextAction.delete,
};

bool isContextActionImplemented(FileContextAction action) =>
    _implementedActions.contains(action);

/// 长按文件/文件夹弹出的选项菜单（对齐官方右键菜单）。
Future<void> showFileContextMenu(
  BuildContext context, {
  required FileItem file,
  required bool hasSelection,
  required ValueChanged<FileContextAction> onAction,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _FileContextSheet(
      file: file,
      hasSelection: hasSelection,
      onAction: onAction,
    ),
  );
}

class _FileContextSheet extends StatefulWidget {
  final FileItem file;
  final bool hasSelection;
  final ValueChanged<FileContextAction> onAction;

  const _FileContextSheet({
    required this.file,
    required this.hasSelection,
    required this.onAction,
  });

  @override
  State<_FileContextSheet> createState() => _FileContextSheetState();
}

class _FileContextSheetState extends State<_FileContextSheet> {
  FileContextAction? _submenu;

  void _pick(FileContextAction action) {
    final sub = _submenus[action];
    if (sub != null) {
      setState(() => _submenu = action);
      return;
    }
    Navigator.of(context).pop();
    widget.onAction(action);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final entries = _submenu == null
        ? _groups(widget.file, widget.hasSelection)
            .expand((e) => [e])
            .toList()
        : <List<_Entry>>[_submenus[_submenu]!];
    return FrostedSurface(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      blur: 22,
      alpha: 60,
      child: SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.78,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  if (_submenu != null)
                    IconButton(
                      icon: const Icon(Icons.arrow_back, size: 20),
                      onPressed: () => setState(() => _submenu = null),
                    ),
                  Expanded(
                    child: Text(
                      _submenu == null
                          ? widget.file.name
                          : (_actionLabels[_submenu] ?? ''),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  for (var g = 0; g < entries.length; g++) ...[
                    if (g > 0) const Divider(height: 9),
                    for (final e in entries[g])
                      ListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        leading: Icon(e.icon,
                            size: 20,
                            color: e.action == FileContextAction.delete
                                ? scheme.error
                                : scheme.onSurfaceVariant),
                        title: Text(
                          l10n.t(e.label),
                          style: TextStyle(
                            fontSize: 13,
                            color: e.action == FileContextAction.delete
                                ? scheme.error
                                : null,
                          ),
                        ),
                        trailing: _submenus.containsKey(e.action)
                            ? const Icon(Icons.chevron_right, size: 18)
                            : (isContextActionImplemented(e.action)
                                ? null
                                : _UnimplementedBadge(label: l10n.t('未实现'))),
                        onTap: () => _pick(e.action),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}


/// 官方右键菜单里尚未接通的功能标识。
class _UnimplementedBadge extends StatelessWidget {
  final String label;
  const _UnimplementedBadge({required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.onSurfaceVariant.withAlpha(24),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(label,
          style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant)),
    );
  }
}
