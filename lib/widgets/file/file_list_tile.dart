import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/cloudreve_api.dart';
import '../../models/file_item.dart';
import '../common/instant_ink.dart';
import '../file/file_thumbnail.dart';
import '../liquid_glass/liquid_glass.dart';
import 'file_icon.dart';
import 'file_item_icon.dart';
import '../../core/i18n/app_localizations.dart';

/// 文件列表行（列表视图）：左侧缩略图/选择按钮 + 名称 + 大小。
///
/// 与网格卡片一致：点一下选中，点两下打开预览，长按弹出选项菜单。
class FileListTile extends ConsumerWidget {
  final FileItem file;
  final bool isSelected;
  final VoidCallback onSelect;
  final VoidCallback onOpen;
  final VoidCallback? onLongPress;

  /// 是否处于多选状态。
  final bool selectionMode;

  /// 是否显示缩略图（视图设置）。
  final bool showThumb;

  /// 缩略图所需的 api；分享页传入带鉴权的实例。
  final CloudreveApi? api;

  /// 右侧是否显示「进入」箭头（分享页使用）。
  final bool showChevron;

  const FileListTile({
    super.key,
    required this.file,
    required this.isSelected,
    required this.onSelect,
    required this.onOpen,
    this.onLongPress,
    this.selectionMode = false,
    this.showThumb = true,
    this.api,
    this.showChevron = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final liquid = ref.watch(uiStyleLiquidProvider);
    // 紧凑列表行：去掉 IconButton 默认 48px 触控区，缩小字号与上下留白。
    return FrostedSurface(
      borderRadius: BorderRadius.circular(8),
      blur: 14,
      alpha: liquid ? 82 : 0,
      tintOnly: true,
      child: InstantInk(
        onTap: onSelect,
        onDoubleTap: onOpen,
        onLongPress: onLongPress,
        enableSplash: false,
        child: ListTile(
          dense: true,
          visualDensity: VisualDensity.compact,
          minVerticalPadding: 4,
          contentPadding: const EdgeInsets.symmetric(horizontal: 10),
          leading: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onSelect,
            child: SizedBox(
              width: 32,
              height: 32,
              child: Center(
                child: isSelected
                    ? const SelectionCheck(size: 18)
                    : (showThumb
                        ? FileThumbnail(file: file, size: 26, api: api)
                        : FileItemIcon(file: file, size: 26)),
              ),
            ),
          ),
          title: Text(file.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12)),
          subtitle: Text(file.isFolder ? tr('文件夹') : formatSize(file.size),
              style: const TextStyle(fontSize: 10)),
          selected: isSelected,
          selectedTileColor: scheme.primary.withAlpha(liquid ? 24 : 46),
          trailing: showChevron && !selectionMode
              ? Icon(Icons.chevron_right,
                  size: 16, color: Theme.of(context).colorScheme.outline)
              : null,
          // 点击交给外层 InstantInk，避免手势竞争导致双击失效。
          onTap: null,
        ),
      ),
    );
  }
}
