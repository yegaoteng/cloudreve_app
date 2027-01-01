import 'package:file_picker/file_picker.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_events.dart';
import '../core/i18n/app_localizations.dart';
import '../core/navigation/app_page_route.dart';
import '../core/network/api_exception.dart';
import '../core/network/cloudreve_api.dart';
import '../core/network/fixed_site.dart';
import '../core/theme/app_colors.dart';
import '../models/file_item.dart';
import '../models/viewer.dart';
import '../models/site.dart';
import '../providers/api_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/directory_provider.dart';
import '../providers/download_provider.dart';
import '../providers/file_browser_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/storage_policy_provider.dart';
import '../providers/upload_provider.dart';
import '../widgets/common/app_bar_icon_button.dart';
import '../widgets/common/error_view.dart';
import '../widgets/common/ios_back_gesture.dart';
import '../widgets/common/name_input_dialog.dart';
import '../widgets/common/selection_actions.dart';
import '../widgets/common/user_avatar.dart';
import '../widgets/file/file_card.dart';
import '../widgets/file/file_icon.dart';
import '../widgets/file_browser/file_browser_view.dart';
import '../widgets/home/delete_confirm_dialog.dart';
import '../widgets/home/home_popups.dart';
import '../widgets/home/home_toolbar.dart';
import '../widgets/popup/add_menu_popup.dart';
import '../widgets/popup/file_operations_popup.dart';
import '../widgets/popup/more_menu_popup.dart';
import '../widgets/popup/sort_popup.dart';
import '../widgets/popup/user_menu_popup.dart';
import 'user_settings_page.dart';
import '../widgets/sheet/share_create_sheet.dart';
import '../widgets/viewer/image_viewer.dart';
import '../widgets/viewer/video_player_viewer.dart';
import '../widgets/viewer/viewer_opener.dart';
import '../widgets/music/music_player_panel.dart';
import '../providers/music_provider.dart';
import '../providers/explorer_config_provider.dart';
import '../widgets/popup/file_context_menu.dart';
import '../widgets/popup/remote_download_dialog.dart';
import 'workflow_tasks_page.dart';
import '../widgets/sheet/file_properties_sheet.dart';
import '../core/theme/circle_reveal.dart';
import 'admin_page.dart';
import 'downloads_page.dart';
import 'my_shares_page.dart';
import 'settings_hub_page.dart';
import 'share_history_page.dart';
import 'share_viewer_page.dart';
import 'trash_page.dart';
import 'upload_queue_page.dart';
import '../widgets/liquid_glass/liquid_glass.dart';

/// 文件浏览主页。
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  @override
  void initState() {
    super.initState();
    AppEventBus.addListener(_onAppEvent);
  }

  @override
  void dispose() {
    AppEventBus.removeListener(_onAppEvent);
    super.dispose();
  }

  /// 上传完成、增删改等文件变更后自动刷新当前目录。
  void _onAppEvent(String event) {
    if (event != AppEventBus.filesChanged || !mounted) return;
    _refresh();
  }

  void _notifyFilesChanged() =>
      AppEventBus.emit(AppEventBus.filesChanged);

  FileCategory? _category;
  String _searchKeyword = '';
  DateTime? _lastBackPress;

  /// 是否处于「与我共享」视图（列出收藏的分享链接）。
  bool _sharedWithMe = false;

  /// 工具栏「排序」按钮，作为排序菜单的锚点。
  final GlobalKey _sortButtonKey = GlobalKey();

  /// 工具栏「视图」按钮，作为视图面板的锚点。
  final GlobalKey _viewButtonKey = GlobalKey();

  /// 以下为各悬浮窗的锚点。
  final GlobalKey _menuButtonKey = GlobalKey();
  final GlobalKey _userMenuKey = GlobalKey();
  final GlobalKey _addMenuKey = GlobalKey();
  final GlobalKey _searchKey = GlobalKey();
  final GlobalKey _breadcrumbKey = GlobalKey();
  final GlobalKey _selectionMoreKey = GlobalKey();
  final GlobalKey _moreMenuKey = GlobalKey();

  bool get _isSearchActive => _searchKeyword.trim().isNotEmpty;

  /// iOS 边缘右滑是否有可返回的层级（选择、搜索、分类、共享视图或子目录）。
  bool get _canIosBack =>
      _browse.selectedPaths.isNotEmpty ||
      _isSearchActive ||
      _sharedWithMe ||
      _category != null ||
      !_browse.isRoot;

  /// 目录切换动画的标识：选择状态、视图模式等变化不触发缩放。
  String get _bodyTransitionKey {
    final mode = _sharedWithMe ? 'shared' : (_category?.name ?? 'files');
    return '$mode|$_path|${_searchKeyword.trim()}|${_browse.policyFilter}';
  }

  /// 浏览状态（路径 / 视图 / 选择），由 [homeFileBrowserProvider] 持有。
  FileBrowserState get _browse => ref.read(homeFileBrowserProvider);

  FileBrowserController get _browseCtrl =>
      ref.read(homeFileBrowserProvider.notifier);

  /// 当前目录路径（`/a/b`，根为 `/`）。
  String get _path => '/${_browse.pathSegments.join('/')}';

  /// 当前排序选项（空 key 时为 null，表示沿用服务端默认）。
  SortOption? _sort() => sortOptionFor(_browse.sortKey);

  /// 当前目录 + 排序 + 分页组成的查询（任一变化都会自动重新拉取）。
  DirectoryQuery get _directoryQuery {
    final sort = _sort();
    return DirectoryQuery(
      _path,
      orderBy: sort?.orderBy,
      orderDirection: sort?.orderDirection,
      pageSize: _browse.pageSize,
    );
  }

  /// 搜索查询：关键字 + 排序 + 分页。
  SearchQuery get _searchQuery {
    final sort = _sort();
    return SearchQuery(
      _searchKeyword.trim(),
      orderBy: sort?.orderBy,
      orderDirection: sort?.orderDirection,
      pageSize: _browse.pageSize,
    );
  }

  /// 分类查询：分类 + 排序 + 分页（仅在分类视图下使用）。
  CategoryQuery get _categoryQuery {
    final sort = _sort();
    return CategoryQuery(
      _category!,
      orderBy: sort?.orderBy,
      orderDirection: sort?.orderDirection,
      pageSize: _browse.pageSize,
    );
  }

  List<String> _segmentsOf(String path) =>
      path.split('/').where((s) => s.isNotEmpty).toList();

  void _enter(FileItem folder) {
    _browseCtrl.setPath(_segmentsOf(folder.relativePath));
    setState(() {
      _category = null;
      _sharedWithMe = false;
      _searchKeyword = '';
    });
  }

  /// 侧边栏目录跳转：收藏的分享链接直接打开分享，其余按路径进入。
  void _openSidebarFolder(FileItem folder) {
    if (folder.isShareShortcut) {
      _openShareShortcut(folder);
      return;
    }
    _navigateTo(folder.relativePath);
  }

  /// 侧边栏/目录跳转：接收完整路径。
  void _navigateTo(String path) {
    _browseCtrl.setPath(_segmentsOf(path));
    setState(() {
      _category = null;
      _sharedWithMe = false;
      _searchKeyword = '';
    });
  }

  /// 面包屑跳转：0 = 根，i = 保留前 i 段。
  void _navigateToDepth(int depth) {
    _browseCtrl.setPath(_browse.pathSegments.take(depth).toList());
    setState(() {
      _category = null;
      _sharedWithMe = false;
      _searchKeyword = '';
    });
  }

  /// 打开侧边栏分类（图片 / 视频 / 音乐 / 文档）。
  void _openCategory(FileCategory category) {
    _browseCtrl.setPath(const []);
    setState(() {
      _category = category;
      _sharedWithMe = false;
      _searchKeyword = '';
    });
  }

  /// 打开「与我共享」视图：和图片 / 视频等分类一样，直接在主界面展示。
  void _openSharedWithMe() {
    _browseCtrl.setPath(const []);
    setState(() {
      _category = null;
      _sharedWithMe = true;
      _searchKeyword = '';
    });
  }

  /// 系统返回键：多选时先取消选择；否则分类/非根目录返回上一级，根目录两次返回退出。
  void _handleBackPress() {
    if (_browse.selectedPaths.isNotEmpty) {
      _clearSelection();
      return;
    }
    if (_isSearchActive) {
      setState(() => _searchKeyword = '');
      return;
    }
    if (_sharedWithMe) {
      setState(() => _sharedWithMe = false);
      return;
    }
    if (_category != null) {
      setState(() => _category = null);
      return;
    }
    if (!_browse.isRoot) {
      _goUp();
      return;
    }
    final now = DateTime.now();
    if (_lastBackPress == null ||
        now.difference(_lastBackPress!) > const Duration(seconds: 2)) {
      _lastBackPress = now;
      _toast(AppLocalizations.of(context).t('再按一次返回键退出软件'));
    } else {
      SystemNavigator.pop();
    }
  }

  void _refresh() {
    // 上传 / 删除 / 重命名后容量与共享快捷方式也可能变化，一并刷新。
    ref.invalidate(capacityProvider);
    ref.invalidate(sharedWithMeProvider);
    if (_browse.policyFilter.isNotEmpty) {
      ref.invalidate(policyFilesProvider(_browse.policyFilter));
      return;
    }
    if (_sharedWithMe) {
      ref.invalidate(sharedWithMeProvider);
      return;
    }
    final category = _category;
    if (_isSearchActive) {
      if (category != null) {
        ref.invalidate(categoryFilesProvider(_categoryQuery));
      } else {
        ref.invalidate(searchFilesProvider(_searchQuery));
      }
      return;
    }
    if (category != null) {
      ref.invalidate(categoryFilesProvider(_categoryQuery));
    } else {
      ref.invalidate(directoryProvider(_directoryQuery));
    }
  }

  /// 当前页面展示的文件列表（与我共享 / 搜索 / 分类 / 普通目录）。
  List<FileItem> _currentFiles() {
    final policyFilter = _browse.policyFilter;
    if (policyFilter.isNotEmpty) {
      return ref.read(policyFilesProvider(policyFilter)).valueOrNull ??
          const <FileItem>[];
    }
    if (_sharedWithMe) {
      return _shapeSharedFiles(
        ref.read(sharedWithMeProvider).valueOrNull ?? const [],
      );
    }
    final keyword = _searchKeyword.trim();
    final category = _category;
    if (_isSearchActive) {
      if (category != null) {
        final files =
            ref.read(categoryFilesProvider(_categoryQuery)).valueOrNull ??
                const [];
        return _filterByQuery(files, keyword);
      }
      return ref.read(searchFilesProvider(_searchQuery)).valueOrNull ??
          const [];
    }
    if (category != null) {
      return ref.read(categoryFilesProvider(_categoryQuery)).valueOrNull ??
          const [];
    }
    final listing = ref.read(directoryProvider(_directoryQuery)).valueOrNull;
    return listing?.files ?? const <FileItem>[];
  }

  /// 分类结果内的关键词过滤（原版 Cloudreve 分类视图不支持搜索，这里做本地过滤）。
  List<FileItem> _filterByQuery(List<FileItem> files, String keyword) {
    final q = keyword.toLowerCase();
    return files.where((f) => f.name.toLowerCase().contains(q)).toList();
  }

  /// 「与我共享」列表：关键字本地过滤 + 按当前排序规则排序。
  List<FileItem> _shapeSharedFiles(List<FileItem> files) {
    final keyword = _searchKeyword.trim();
    final list = keyword.isEmpty ? files : _filterByQuery(files, keyword);
    final sort = _sort();
    if (sort == null) return list;
    final sorted = [...list];
    sorted.sort(
        (a, b) => compareFileItems(a, b, sort.orderBy, sort.orderDirection));
    return sorted;
  }

  void _toggleSelect(FileItem file) => _browseCtrl.toggleSelect(file.path);

  void _clearSelection() => _browseCtrl.clearSelection();

  void _open(FileItem file, {Rect? cardRect}) {
    // cardRect 来自网格卡片的双击；第一次点击产生的选中态在这里清掉。
    if (cardRect != null) _clearSelection();
    if (file.isShareShortcut) {
      _openShareShortcut(file);
      return;
    }
    if (file.isFolder) {
      _enter(file);
    } else if (isImage(file)) {
      _openImageViewer(file, cardRect: cardRect);
    } else if (isVideo(file)) {
      _openVideoPlayer(file, cardRect: cardRect);
    } else {
      // 其余类型按站点配置的文件应用（viewer）打开，覆盖原版能预览的全部格式。
      openWithViewers(context, ref, file, siblings: _currentFiles());
    }
  }

  /// 长按 → 原版右键菜单的选项（不是属性面板）。
  void _openContextMenu(FileItem file) {
    showFileContextMenu(
      context,
      file: file,
      hasSelection: _browse.selectedPaths.isNotEmpty,
      onAction: (action) => _handleContextAction(file, action),
    );
  }

  /// 让某个文件成为唯一选中项，再复用已有的批量动作。
  void _selectOnly(FileItem file) {
    _clearSelection();
    _toggleSelect(file);
  }

  /// 官方 "打开方式"（ignorePreference=true）：总是弹出 viewer 选择。
  Future<void> _openWith(FileItem file) async {
    final config = ref.read(explorerConfigProvider).valueOrNull;
    final options =
        viewersForExtension(config, fileExtension(file.name));
    final viewer = await showModalBottomSheet<SiteViewer>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(tr('打开方式'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600)),
              ),
            ),
            ...options.map((v) => ListTile(
                  leading: const Icon(Icons.open_in_new_outlined),
                  title: Text(v.displayName.isEmpty ? v.id : v.displayName),
                  onTap: () => Navigator.of(sheet).pop(v),
                )),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (viewer == null || !mounted) return;
    if (viewer.id == BuiltInViewers.music) {
      final playlist = _currentFiles()
          .where((f) => viewer.exts.contains(fileExtension(f.name)))
          .toList();
      if (!playlist.any((f) => f.path == file.path)) playlist.add(file);
      final index = playlist.indexWhere((f) => f.path == file.path);
      unawaited(showMusicPlayerPanel(context));
      unawaited(ref
          .read(musicProvider.notifier)
          .play(playlist, index < 0 ? 0 : index));
      return;
    }
    await launchViewer(context, viewer: viewer, file: file);
  }

  /// 「获取源链接」：按官方 DirectLinks 对话框展示永久直链，可复制、可强制下载。
  Future<void> _showSourceLinks(FileItem file) async {
    try {
      final links = await ref
          .read(apiProvider)
          .getPermanentDirectLinks([file.path]);
      if (!mounted) return;
      final urls = links
          .map(CloudreveApi.permanentLink)
          .whereType<String>()
          .where((u) => u.isNotEmpty)
          .toList();
      if (urls.isEmpty) {
        _toast(tr('获取下载链接失败'));
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(tr('获取源链接')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final url in urls)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: SelectableText(url, style: const TextStyle(fontSize: 12)),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(),
              child: Text(tr('关闭')),
            ),
            FilledButton.icon(
              icon: const Icon(Icons.copy_outlined, size: 16),
              label: Text(tr('复制')),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: urls.join('\n')));
                if (dialog.mounted) Navigator.of(dialog).pop();
                _toast(tr('已复制永久直链'));
              },
            ),
          ],
        ),
      );
    } catch (e) {
      _toast(tr('获取源链接失败：{error}', args: {'error': '$e'}));
    }
  }

  /// 复制永久直链：官方 PUT /file/source 返回 `/f/{id}/{name}`，
  /// 而 POST /file/url 给的是带 sign 的临时签名链接。
  Future<void> _copySourceLink(FileItem file) async {
    try {
      final links = await ref
          .read(apiProvider)
          .getPermanentDirectLinks([file.path]);
      final url = links.isEmpty
          ? null
          : CloudreveApi.permanentLink(links.first);
      if (url == null || url.isEmpty) {
        _toast(tr('获取下载链接失败'));
        return;
      }
      await Clipboard.setData(ClipboardData(text: url));
      _toast(tr('已复制永久直链'));
    } catch (e) {
      _toast(tr('获取源链接失败：{error}', args: {'error': '$e'}));
    }
  }

  void _handleContextAction(FileItem file, FileContextAction action) {
    switch (action) {
      case FileContextAction.open:
        _clearSelection();
        _open(file);
        break;
      case FileContextAction.openWith:
        _openWith(file);
        break;
      case FileContextAction.enter:
        if (file.isFolder) _enter(file);
        break;
      case FileContextAction.download:
        _selectOnly(file);
        _enqueueDownloads();
        break;
      case FileContextAction.share:
        _showCreateShare(file);
        break;
      case FileContextAction.rename:
        _selectOnly(file);
        _renameSelected();
        break;
      case FileContextAction.delete:
        _selectOnly(file);
        _deleteSelected();
        break;
      case FileContextAction.viewDetails:
        showFileProperties(context, file: file,
            onSelect: () => _toggleSelect(file));
        break;
      case FileContextAction.getSourceLink:
        _showSourceLinks(file);
        break;
      case FileContextAction.copyDirectLink:
        _copySourceLink(file);
        break;
      case FileContextAction.refresh:
        _refresh();
        break;
      case FileContextAction.newFolder:
        _createFolder();
        break;
      case FileContextAction.uploadFiles:
        _pickAndUpload();
        break;
      case FileContextAction.openParentFolder:
        _goUp();
        break;
      case FileContextAction.goToSharedLink:
        _open(file);
        break;
      default:
        _toast(tr('功能暂未实现：{action}',
            args: {'action': fileContextActionLabel(action)}));
        break;
    }
  }

  /// 打开「收藏的分享链接」：真实地址在 metadata 里，打开的是分享页，
  /// 而不是本地那个空的快捷方式目录。
  void _openShareShortcut(FileItem file) {
    final site = ref.read(currentSiteProvider);
    final redirect = file.sharedRedirect;
    if (site == null || redirect == null) {
      _toast(tr('无法打开该分享'));
      return;
    }
    final parsed = parseShareLinkFromText(redirect, site.baseUrl);
    if (parsed == null) {
      _toast(tr('分享链接格式无法识别'));
      return;
    }
    _openParsedShare(site, parsed);
  }

  void _openVideoPlayer(FileItem file, {Rect? cardRect}) {
    final builder = (_) => VideoPlayerViewer(file: file);
    Navigator.of(context).push(
      cardRect == null
          ? appZoomPageRoute(builder: builder)
          : appVideoPreviewRoute(
              tag: fileHeroTag(file, scope: _bodyTransitionKey),
              thumbnailRect: cardRect,
              builder: builder,
            ),
    );
  }

  void _openImageViewer(FileItem file, {Rect? cardRect}) {
    final found = _currentFiles().where(isImage).toList();
    final images = found.isEmpty ? [file] : found;
    final index = images.indexWhere((f) => f.path == file.path);
    final builder = (_) => ImageViewer(
          images: images,
          initialIndex: index < 0 ? 0 : index,
          stageThumbnailStrip: cardRect != null,
        );
    Navigator.of(context).push(
      cardRect == null
          ? appZoomPageRoute(builder: builder)
          : appImagePreviewRoute(
              tag: fileHeroTag(file, scope: _bodyTransitionKey),
              thumbnailRect: cardRect,
              builder: builder,
            ),
    );
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _cycleTheme(Offset origin) async {
    final current = ref.read(settingsProvider).themeMode;
    final next = current == 'system'
        ? 'light'
        : current == 'light'
            ? 'dark'
            : 'system';
    // 先收起侧边栏，再按圆形扩散换肤（不支特殊效果时自动退化为直接切换）。
    if (Navigator.of(context).canPop()) Navigator.of(context).pop();
    await setThemeModeWithCircleReveal(
      context: context,
      ref: ref,
      mode: next,
      origin: origin,
    );
  }

  void _openSidebar() {
    showHomeSidebar(
      context,
      anchorKey: _menuButtonKey,
      onNavigate: _openSidebarFolder,
      onPlaceholder: () => _toast(AppLocalizations.of(context).t('功能暂未实现')),
      onCycleTheme: (origin) => _cycleTheme(origin),
      onCategory: _openCategory,
      onDownloads: _openDownloads,
      onTrash: _openTrash,
      onMyShares: _openMyShares,
      sharedWithMeActive: _sharedWithMe,
      onSharedWithMe: _openSharedWithMe,
      onSettings: _openSettings,
    );
  }

  void _openSettings() {
    Navigator.of(context).push(
      appPageRoute(builder: (_) => const SettingsHubPage()),
    );
  }

  void _openDownloads() {
    Navigator.of(context).push(
      appPageRoute(builder: (_) => const DownloadsPage()),
    );
  }

  void _openTrash() {
    Navigator.of(context).push(
      appPageRoute(builder: (_) => const TrashPage()),
    );
  }

  void _openMyShares() {
    Navigator.of(context).push(
      appPageRoute(builder: (_) => const MySharesPage()),
    );
  }

  void _openUploadQueue() {
    Navigator.of(context).push(
      appPageRoute(
        builder: (_) => UploadQueuePage(targetDirUri: pathToUri(_path)),
      ),
    );
  }

  Future<void> _pickAndUpload() async {
    final result = await FilePicker.platform
        .pickFiles(allowMultiple: true, withData: false);
    if (result == null || !mounted) return;
    final paths = result.files.map((f) => f.path).whereType<String>().toList();
    if (paths.isEmpty) return;
    final site = ref.read(currentSiteProvider);
    if (site == null) return;
    final count = await ref.read(uploadManagerProvider).manager.enqueueFiles(
        paths: paths, siteId: site.id, targetDirUri: pathToUri(_path));
    if (!mounted) return;
    if (count > 0) {
      _openUploadQueue();
    } else {
      _toast(tr('未选择可上传的文件'));
    }
  }

  void _openUserMenu() {
    showHomeUserMenu(
      context,
      anchorKey: _userMenuKey,
      user: ref.read(authProvider).user,
      onAction: _handleUserMenuAction,
    );
  }

  void _handleUserMenuAction(UserMenuAction action) {
    switch (action) {
      case UserMenuAction.logout:
        final site = ref.read(currentSiteProvider);
        if (site != null) {
          ref.read(authProvider.notifier).signOut(site);
        }
        break;
      case UserMenuAction.managePanel:
        Navigator.of(context).push(
          appPageRoute(builder: (_) => const AdminPage()),
        );
        break;
      case UserMenuAction.settings:
      case UserMenuAction.profile:
        Navigator.of(context).push(
          appPageRoute(builder: (_) => const UserSettingsPage()),
        );
        break;
    }
  }

  void _openAddMenu() {
    showHomeAddMenu(
      context,
      anchorKey: _addMenuKey,
      onAction: (action) {
        if (action == AddMenuAction.uploadFile) {
          _pickAndUpload();
        } else if (action == AddMenuAction.createFolder) {
          _createFolder();
        } else if (action == AddMenuAction.offlineDownload) {
          _createRemoteDownload();
        } else if (action == AddMenuAction.workflowTasks) {
          Navigator.of(context).push(
            appPageRoute(builder: (_) => const WorkflowTasksPage()),
          );
        } else {
          _toast(tr('功能暂未实现'));
        }
      },
    );
  }

  /// 在当前普通目录中新建文件夹。
  Future<void> _createFolder() async {
    if (_category != null || _isSearchActive || _sharedWithMe) {
      _toast(tr('请在普通文件夹中新建'));
      return;
    }
    final name = await showNameInputDialog(
      context,
      title: tr('创建文件夹'),
      label: tr('文件夹名称 *'),
      initialValue: tr('新建文件夹'),
    );
    if (name == null || !mounted) return;

    try {
      await ref.read(apiProvider).createFolder(
            parentPath: _path,
            name: name,
          );
      if (!mounted) return;
      if (_path == '/') {
        ref.invalidate(directoryProvider(const DirectoryQuery('/')));
      }
      _notifyFilesChanged();
      _toast(tr('已创建文件夹'));
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == ApiException.objectExists || e.code == 409) {
        _toast(tr('同名文件夹已存在'));
      } else {
        _toast(tr('创建文件夹失败：{error}', args: {'error': e.message}));
      }
    } catch (e) {
      print('[HomePage] 创建文件夹失败: $e');
      if (mounted) {
        _toast(tr('创建文件夹失败：{error}', args: {'error': '$e'}));
      }
    }
  }

  /// 在「+」菜单里新建服务端离线下载任务。
  Future<void> _createRemoteDownload() async {
    if (_category != null || _isSearchActive || _sharedWithMe) {
      _toast(tr('请在普通文件夹中创建'));
      return;
    }
    final urls = await showRemoteDownloadDialog(context);
    if (urls == null || urls.isEmpty || !mounted) return;
    try {
      await ref.read(apiProvider).createRemoteDownload(
            src: urls,
            dst: pathToUri(_path),
          );
      if (!mounted) return;
      _toast(tr('离线下载任务已创建'));
      _notifyFilesChanged();
      if (mounted) {
        Navigator.of(context).push(
          appPageRoute(builder: (_) => const WorkflowTasksPage()),
        );
      }
    } catch (e) {
      if (mounted) {
        _toast(tr('创建离线下载失败：{error}', args: {'error': '$e'}));
      }
    }
  }

  /// 视图设置改了之后同步回服务端（官方 PATCH /file/view）。
  void _syncViewToServer() {
    if (_category != null || _isSearchActive || _sharedWithMe) return;
    final browse = _browse;
    final sort = _sort();
    final view = <String, dynamic>{
      'view': browse.viewMode,
      'thumbnail': browse.thumbnails,
      'page_size': browse.pageSize,
      if (sort != null) 'order': sort.orderBy,
      if (sort != null) 'order_direction': sort.orderDirection,
    };
    // 同步失败不影响本地展示。
    ref.read(apiProvider).patchViewSync(
      uri: pathToUri(_path),
      view: view,
    ).catchError((_) {});
  }

  void _openSearch() {
    showHomeSearch(
      context,
      anchorKey: _searchKey,
      onSubmitted: _submitSearch,
      onShareHistory: _openShareHistory,
    );
  }

  void _openShareHistory() {
    Navigator.of(context).push(
      appPageRoute(builder: (_) => const ShareHistoryPage()),
    );
  }

  /// 搜索提交：优先识别分享地址，识别到就直接打开分享页。
  void _submitSearch(String query) {
    final text = query.trim();
    if (text.isEmpty) return;

    final site = ref.read(currentSiteProvider) ?? fixedSite;
    final parsed = parseShareLinkFromText(text, site.baseUrl);
    if (parsed != null) {
      _openParsedShare(site, parsed);
      return;
    }

    _browseCtrl.clearSelection();
    setState(() => _searchKeyword = text);
  }

  void _openParsedShare(Site site, ParsedShareLink parsed) {
    Navigator.of(context).push(
      appPageRoute(
        builder: (_) => ShareViewerPage(
          site: site,
          shareId: parsed.shareId,
          password: parsed.password,
        ),
      ),
    );
  }

  void _openViewPanel() {
    final browse = _browse;
    final ctrl = _browseCtrl;
    showHomeViewPanel(
      context,
      anchorKey: _viewButtonKey,
      viewMode: browse.viewMode,
      thumbnails: browse.thumbnails,
      pageSize: browse.pageSize,
      onViewModeChanged: (mode) {
        ctrl.setViewMode(mode);
        _syncViewToServer();
      },
      onThumbnailsChanged: (value) {
        ctrl.setThumbnails(value);
        _syncViewToServer();
      },
      onPageSizeChanged: (value) {
        ctrl.setPageSize(value);
        _syncViewToServer();
      },
    );
  }

  Future<void> _openSortMenu() async {
    final isAdmin = ref.read(authProvider).user?.isAdmin ?? false;
    var policies = const <AdminPolicy>[];
    if (isAdmin) {
      try {
        policies = await ref.read(adminPoliciesProvider.future);
      } catch (_) {
        policies = const <AdminPolicy>[];
      }
    }
    if (!mounted) return;
    await showSortMenu(
      context,
      anchorKey: _sortButtonKey,
      selected: _browse.sortKey,
      policies: policies,
      policyFilter: _browse.policyFilter,
      onPolicySelected: (id) {
        _browseCtrl.setPolicyFilter(id);
        if (id.isNotEmpty) ref.invalidate(policyFilesProvider(id));
      },
      onSelected: (key) {
        _browseCtrl.setSortKey(key);
        _syncViewToServer();
      },
    );
  }

  void _openBreadcrumbPopup() {
    showFileOperations(
      context,
      anchorKey: _breadcrumbKey,
      operations: fileOperationsFor(FileOperationKind.folder),
      onAction: _handleFileOperation,
    );
  }

  void _openSelectionMenu() {
    final items = _selectedItems();
    final FileOperationKind kind;
    if (items.length > 1) {
      kind = FileOperationKind.multiple;
    } else if (items.length == 1 && items.first.isFolder) {
      kind = FileOperationKind.folder;
    } else {
      kind = FileOperationKind.file;
    }
    final operations = [...fileOperationsFor(kind)];
    if (items.isNotEmpty && kind != FileOperationKind.multiple) {
      operations.insert(
        kind == FileOperationKind.file ? 1 : 0,
        FileOperation.rename,
      );
    }
    showFileOperations(
      context,
      anchorKey: _selectionMoreKey,
      operations: operations,
      onAction: _handleFileOperation,
    );
  }

  List<FileItem> _selectedItems() {
    final selected = _browse.selectedPaths;
    return _currentFiles().where((f) => selected.contains(f.path)).toList();
  }

  /// 返回上一级目录。
  void _goUp() {
    final segments = _browse.pathSegments;
    if (segments.isEmpty) return;
    _browseCtrl.setPath(segments.sublist(0, segments.length - 1));
  }

  void _handleFileOperation(FileOperation op) {
    if (op == FileOperation.download) {
      _enqueueDownloads();
      return;
    }
    if (op == FileOperation.delete) {
      _deleteSelected();
      return;
    }
    if (op == FileOperation.share) {
      _shareSingleItem();
      return;
    }
    if (op == FileOperation.rename) {
      _renameSelected();
      return;
    }
    if (op == FileOperation.selectAll) {
      _browseCtrl.selectAll(_currentFiles());
      return;
    }
    if (op == FileOperation.invert) {
      _browseCtrl.invertSelection(_currentFiles());
      return;
    }
    final labels = {
      FileOperation.open: tr('打开'),
      FileOperation.copy: tr('复制'),
      FileOperation.directLink: tr('获取直链'),
      FileOperation.tag: tr('标签'),
      FileOperation.organize: tr('整理'),
      FileOperation.more: tr('更多操作'),
      FileOperation.details: tr('详细信息'),
    };
    _toast(tr('功能暂未实现：{action}', args: {'action': labels[op] ?? ''}));
  }

  /// 重命名单个选中的文件或文件夹。
  Future<void> _renameSelected() async {
    final selected = _selectedItems();
    if (selected.length != 1) {
      _toast(tr('请选择一个文件或文件夹'));
      return;
    }
    final target = selected.first;
    final name = await showNameInputDialog(
      context,
      title: tr('重命名'),
      label: tr('名称 *'),
      initialValue: target.name,
    );
    if (name == null || !mounted) return;
    if (name == target.name) return;

    try {
      await ref.read(apiProvider).renameFile(
            uri: target.path,
            newName: name,
          );
      if (!mounted) return;
      final relative = target.relativePath;
      final isRootLevel =
          relative.startsWith('/') && !relative.substring(1).contains('/');
      if (isRootLevel) {
        ref.invalidate(directoryProvider(const DirectoryQuery('/')));
      }
      _clearSelection();
      _notifyFilesChanged();
      _toast(tr('已重命名'));
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == ApiException.objectExists || e.code == 409) {
        _toast(tr('同名文件或文件夹已存在'));
      } else {
        _toast(tr('重命名失败：{error}', args: {'error': e.message}));
      }
    } catch (e) {
      print('[HomePage] 重命名失败: $e');
      if (mounted) {
        _toast(tr('重命名失败：{error}', args: {'error': '$e'}));
      }
    }
  }

  /// 对当前选中的单个文件/文件夹（或无选中时的当前文件夹）发起分享。
  void _shareSingleItem() {
    final selected = _selectedItems();
    if (selected.length > 1) {
      _toast(tr('一次只能分享一个文件或文件夹'));
      return;
    }
    FileItem target;
    if (selected.length == 1) {
      target = selected.first;
    } else if (_path != '/' && _category == null && !_isSearchActive) {
      final name = _path.split('/').where((s) => s.isNotEmpty).last;
      target = FileItem(
        type: 1,
        id: '',
        name: name,
        path: pathToUri(_path),
      );
    } else {
      _toast(tr('请先选择要分享的文件或文件夹'));
      return;
    }
    _showCreateShare(target);
  }

  /// 弹出创建分享面板：创建结果与复制操作在面板内完成。
  Future<void> _showCreateShare(FileItem target) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ShareCreateSheet(file: target),
    );
  }

  /// 删除选中文件/文件夹，支持“移入回收站 / 彻底删除 / 保留物理文件”。
  Future<void> _deleteSelected() async {
    var selected = _selectedItems();
    var deletingCurrentFolder = false;
    if (selected.isEmpty) {
      // 面包屑里的“删除”针对当前目录本身；根目录不处理。
      if (_path == '/' || _category != null || _isSearchActive) {
        _toast(tr('没有可删除的选中文件'));
        return;
      }
      deletingCurrentFolder = true;
      final name = _path.split('/').where((s) => s.isNotEmpty).last;
      selected = [
        FileItem(
          type: 1,
          id: '',
          name: name,
          path: pathToUri(_path),
        ),
      ];
    }

    final options = await showDeleteConfirmDialog(
      context,
      count: selected.length,
    );
    if (options == null || !mounted) return;

    try {
      await ref.read(apiProvider).deleteFiles(
            uris: selected.map((f) => f.path).toList(),
            unlink: options.unlink,
            skipSoftDelete: options.skipSoftDelete,
          );
      if (!mounted) return;
      if (deletingCurrentFolder) {
        _goUp();
        _notifyFilesChanged();
      } else {
        _clearSelection();
        _notifyFilesChanged();
      }
      _toast(options.skipSoftDelete ? tr('已彻底删除') : tr('已移入回收站'));
    } catch (e) {
      print('[HomePage] 删除文件失败: $e');
      if (mounted) _toast(tr('删除失败，请重试'));
    }
  }

  /// 把当前选中的文件加入下载队列（内部批量获取直链）。
  Future<void> _enqueueDownloads() async {
    final selected = _selectedItems();
    final files = selected.where((f) => !f.isFolder).toList();
    if (files.isEmpty) {
      _toast(tr('文件夹打包下载暂不支持'));
      return;
    }
    if (files.length != selected.length) {
      _toast(tr('文件夹打包下载暂不支持，将只下载选中的文件'));
    }
    try {
      final count = await ref
          .read(downloadManagerProvider)
          .manager
          .enqueueCloudreveFiles(ref.read(apiProvider), files);
      if (count > 0) {
        _clearSelection(); // 加入队列成功后自动退出多选。
      }
      _toast(count > 0
          ? tr('已加入下载队列：{count} 个任务', args: {'count': count})
          : tr('获取下载链接失败'));
    } catch (e) {
      print('[HomePage] 加入下载队列失败: $e');
      _toast(tr('加入下载队列失败'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final user = ref.watch(authProvider).user;
    final browse = ref.watch(homeFileBrowserProvider);
    final liquid = ref.watch(uiStyleLiquidProvider);
    // 只读不订阅：角标区域用 ListenableBuilder 单独订阅，避免主页每秒整体重建。
    final downloadManager = ref.read(downloadManagerProvider).manager;
    final uploadManager = ref.read(uploadManagerProvider).manager;

    return IosBackGesture(
      enabled: _canIosBack,
      onBack: _handleBackPress,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          _handleBackPress();
        },
        child: Scaffold(
          backgroundColor: context.appColors.contentBg,
          appBar: AppBar(
            backgroundColor: context.appColors.headerBg,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              key: _menuButtonKey,
              tooltip: l10n.t('菜单'),
              icon: Icon(Icons.menu, color: context.appColors.textPrimary),
              onPressed: _openSidebar,
            ),
            actions: [
              _MorphActions(
                selecting: browse.selectedPaths.isNotEmpty,
                normal: [
            ListenableBuilder(
                      listenable: uploadManager,
                      builder: (context, _) => AppBarIconButton(
                        icon: Icons.upload_outlined,
                        tooltip: l10n.t('上传'),
                        badgeCount: uploadManager.activeCount,
                        onPressed: _openUploadQueue,
                      ),
                    ),
                    ListenableBuilder(
                      listenable: downloadManager,
                      builder: (context, _) => AppBarIconButton(
                        icon: Icons.download_outlined,
                        tooltip: l10n.t('下载'),
                        badgeCount: downloadManager.activeCount,
                        onPressed: _openDownloads,
                      ),
                    ),
                    // 仅在存在播放会话时显示（播放中、暂停中都保留）。
                    if (ref.watch(musicProvider).hasSession)
                      AppBarIconButton(
                        icon: ref.watch(musicProvider).playing
                            ? Icons.music_note
                            : Icons.music_note_outlined,
                        tooltip: l10n.t('音乐播放器'),
                        onPressed: () => showMusicPlayerPanel(context),
                      ),
                    AppBarIconButton(
                      key: _searchKey,
                      icon: Icons.search,
                      tooltip: l10n.t('搜索'),
                      onPressed: _openSearch,
                    ),
                    AppBarIconButton(
                      key: _addMenuKey,
                      icon: Icons.add,
                      tooltip: l10n.t('添加'),
                      onPressed: _openAddMenu,
                    ),
                    SizedBox(
                      key: _userMenuKey,
                      width: 44,
                      height: 44,
                      child: Center(
                          child: UserAvatar(user: user, onTap: _openUserMenu)),
                    ),
                    const SizedBox(width: 8),
                ],
                selection: [
                  SelectionActions(
                    count: browse.selectedPaths.length,
                    onClear: _clearSelection,
                    onMore: _openSelectionMenu,
                    moreButtonKey: _selectionMoreKey,
                  ),
                ],
              ),
            ],
            bottom: HomeToolbar(
              segments: _sharedWithMe ? const [] : browse.pathSegments,
              category: _sharedWithMe ? null : _category,
              rootLabel: _sharedWithMe ? l10n.t('与我共享') : l10n.t('我的文件'),
              rootIcon:
                  _sharedWithMe ? Icons.people_outline : Icons.home_outlined,
              viewButtonKey: _viewButtonKey,
              sortButtonKey: _sortButtonKey,
              breadcrumbKey: _breadcrumbKey,
              moreButtonKey: _moreMenuKey,
              onNavigate: _navigateToDepth,
              onToggleView: _openViewPanel,
              onSort: () {
                _openSortMenu();
              },
              onMore: _openMoreMenu,
              onOpenBreadcrumb: _openBreadcrumbPopup,
            ),
          ),
          body: Stack(
            children: [
              // 液态玻璃下的通透渐变底：磨砂卡片 / 布局可以透出柔和色彩。
              if (liquid)
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Theme.of(context).colorScheme.primary.withAlpha(28),
                          Theme.of(context)
                              .colorScheme
                              .primaryContainer
                              .withAlpha(46),
                          Theme.of(context).colorScheme.surface,
                        ],
                      ),
                    ),
                  ),
                ),
              AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            reverseDuration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            layoutBuilder: (currentChild, previousChildren) => Stack(
              fit: StackFit.expand,
              children: [
                ...previousChildren,
                if (currentChild != null) currentChild,
              ],
            ),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
                child: child,
              ),
            ),
            child: KeyedSubtree(
              key: ValueKey(_bodyTransitionKey),
              child: _buildBody(),
            ),
          ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    final keyword = _searchKeyword.trim();
    final category = _category;

    // 按存储策略筛选：官方后台 conditions.file_policy 的扁平文件列表。
    final policyFilter = _browse.policyFilter;
    if (policyFilter.isNotEmpty) {
      final filesAsync = ref.watch(policyFilesProvider(policyFilter));
      return filesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(message: e.toString(), onRetry: _refresh),
        data: (files) => RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: _buildListing(DirectoryListing(files: files)),
        ),
      );
    }

    if (_sharedWithMe) {
      final filesAsync = ref.watch(sharedWithMeProvider);
      return filesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(message: e.toString(), onRetry: _refresh),
        data: (files) => RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: _buildListing(
            DirectoryListing(files: _shapeSharedFiles(files)),
          ),
        ),
      );
    }

    if (_isSearchActive) {
      if (category != null) {
        final filesAsync = ref.watch(categoryFilesProvider(_categoryQuery));
        return filesAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorView(
            message: e.toString(),
            onRetry: _refresh,
          ),
          data: (files) => _buildSearchResults(
            _filterByQuery(files, keyword),
            keyword: keyword,
          ),
        );
      }
      final filesAsync = ref.watch(searchFilesProvider(_searchQuery));
      return filesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(
          message: e.toString(),
          onRetry: _refresh,
        ),
        data: (files) => _buildSearchResults(files, keyword: keyword),
      );
    }

    if (category != null) {
      final filesAsync = ref.watch(categoryFilesProvider(_categoryQuery));
      return filesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(
          message: e.toString(),
          onRetry: _refresh,
        ),
        data: (files) => RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: _buildListing(DirectoryListing(files: files)),
        ),
      );
    }
    final listingAsync = ref.watch(directoryProvider(_directoryQuery));
    return listingAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorView(
        message: e.toString(),
        onRetry: _refresh,
      ),
      data: (listing) => RefreshIndicator(
        onRefresh: () async => _refresh(),
        child: _buildListing(listing),
      ),
    );
  }

  Widget _buildSearchResults(List<FileItem> files, {required String keyword}) {
    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: files.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 80),
                Center(
                    child: Text(tr('未找到与“{keyword}”相关的文件',
                        args: {'keyword': keyword}))),
              ],
            )
          : _buildListing(DirectoryListing(files: files)),
    );
  }

  void _openMoreMenu() {
    showHomeMoreMenu(
      context,
      anchorKey: _moreMenuKey,
      onAction: _handleMoreAction,
    );
  }

  void _handleMoreAction(MoreMenuAction action) {
    final ctrl = _browseCtrl;
    switch (action) {
      case MoreMenuAction.refresh:
        _refresh();
        break;
      case MoreMenuAction.pin:
        _toast(tr('固定到侧边栏功能暂未实现'));
        break;
      case MoreMenuAction.selectAll:
        ctrl.selectAll(_currentFiles());
        break;
      case MoreMenuAction.deselect:
        ctrl.clearSelection();
        break;
      case MoreMenuAction.invert:
        ctrl.invertSelection(_currentFiles());
        break;
    }
  }

  /// 已应用过服务端视图设置的目录，避免每次刷新覆盖用户本地切换。
  final Set<String> _serverViewAppliedFor = {};

  Widget _buildListing(DirectoryListing listing) {
    final browse = _browse;
    // 「我的文件」布局读取服务端保存的用户视图数据（ExplorerView）。
    final view = listing.view;
    if (view != null &&
        _category == null &&
        !_isSearchActive &&
        !_sharedWithMe &&
        !_serverViewAppliedFor.contains(_path)) {
      _serverViewAppliedFor.add(_path);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        var changed = false;
        final v = view['view'];
        if (v is String && (v == 'grid' || v == 'list') && v != _browse.viewMode) {
          _browseCtrl.setViewMode(v);
          changed = true;
        }
        final thumb = view['thumbnail'];
        if (thumb is bool && thumb != _browse.thumbnails) {
          _browseCtrl.setThumbnails(thumb);
          changed = true;
        }
        final pageSize = view['page_size'];
        if (pageSize is num && pageSize > 0 && pageSize.toInt() != _browse.pageSize) {
          _browseCtrl.setPageSize(pageSize.toInt());
          changed = true;
        }
        if (changed) setState(() {});
      });
    }
    return FileBrowserView(
      files: listing.files,
      viewMode: browse.viewMode,
      showThumbnails: browse.thumbnails,
      selectedPaths: browse.selectedPaths,
      onOpen: _open,
      onLongPress: _openContextMenu,
      onOpenWithRect: (file, rect) => _open(file, cardRect: rect),
      heroScope: _bodyTransitionKey,
      onSelect: _toggleSelect,
    );
  }
}


/// 顶部菜单栏的「自然交融形变 / 合成」过渡。
///
/// 普通工具组与多选操作组在切换时：旧组缩放淡出、新组缩放淡入，
/// 共享的胶囊底板用 AnimatedContainer 平滑改变圆角、颜色与高度，
/// 两层在 Stack 中重叠交融，形成菜单整体形变合成的效果。
class _MorphActions extends StatelessWidget {
  final bool selecting;
  final List<Widget> normal;
  final List<Widget> selection;

  const _MorphActions({
    required this.selecting,
    required this.normal,
    required this.selection,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: selecting
            ? scheme.primaryContainer.withAlpha(110)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(selecting ? 26 : 12),
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 420),
        reverseDuration: const Duration(milliseconds: 320),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (currentChild, previousChildren) => Stack(
          alignment: Alignment.centerRight,
          children: [
            ...previousChildren,
            if (currentChild != null) currentChild,
          ],
        ),
        transitionBuilder: (child, animation) {
          final curved = CurvedAnimation(
              parent: animation, curve: Curves.easeOutCubic);
          return AnimatedBuilder(
            animation: curved,
            builder: (context, _) {
              final t = curved.value;
              // 形变：圆角从胶囊收敛到工具条，缩放与轻微位移同步融合。
              final radius = 26.0 - 14.0 * t;
              return ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: FadeTransition(
                  opacity: curved,
                  child: Transform(
                    transform: Matrix4.identity()
                      ..scale(0.86 + 0.14 * t, 0.86 + 0.14 * t)
                      ..translate((1 - t) * 18.0, 0.0),
                    alignment: Alignment.centerRight,
                    child: child,
                  ),
                ),
              );
            },
          );
        },
        child: KeyedSubtree(
          key: ValueKey('actions-$selecting'),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: selecting ? selection : normal,
          ),
        ),
      ),
    );
  }
}
