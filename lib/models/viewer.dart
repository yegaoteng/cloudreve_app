/// Cloudreve v4 文件应用（viewer）配置。
///
/// 对应官方前端 `src/api/explorer.ts` 的 Viewer / ViewerGroup，
/// 以及后端 `service/basic/site.go` 的 `/site/config/explorer` 响应。

/// viewer 类型：内置组件 / WOPI 协作 / 自定义 URL。
class ViewerTypes {
  static const String builtin = 'builtin';
  static const String wopi = 'wopi';
  static const String custom = 'custom';
}

/// 官方 `builtInViewers` 清单（src/redux/thunks/viewer.ts）。
class BuiltInViewers {
  static const String image = 'image';
  static const String photopea = 'photopea';
  static const String monaco = 'monaco';
  static const String drawio = 'drawio';
  static const String markdown = 'markdown';
  static const String video = 'video';
  static const String pdf = 'pdf';
  static const String epub = 'epub';
  static const String music = 'music';
  static const String excalidraw = 'excalidraw';
  static const String archive = 'archive';
  static const String model3d = 'model3d';
}

class SiteViewer {
  final String id;
  final String type;
  final String displayName;
  final List<String> exts;
  final String icon;
  final String? url;
  final int? maxSize;
  final bool disabled;
  final Map<String, String> props;

  /// pc | mobile | all（空视为 all）。
  final String platform;

  /// 需要的用户组权限位；App 端一律按"有权限"过滤交给服务端兜底。
  final List<int> requiredGroupPermission;

  const SiteViewer({
    required this.id,
    required this.type,
    required this.displayName,
    this.exts = const [],
    this.icon = '',
    this.url,
    this.maxSize,
    this.disabled = false,
    this.props = const {},
    this.platform = '',
    this.requiredGroupPermission = const [],
  });

  bool get isBuiltin => type == ViewerTypes.builtin;
  bool get isCustom => type == ViewerTypes.custom;
  bool get isWopi => type == ViewerTypes.wopi;

  /// 官方站点里的 viewer 页面地址（配合 `?viewer=&open=&size=` 使用）。
  bool get supportsNativePage => isBuiltin;

  factory SiteViewer.fromJson(Map<String, dynamic> json) => SiteViewer(
        id: json['id'] as String? ?? '',
        type: json['type'] as String? ?? ViewerTypes.builtin,
        displayName: json['display_name'] as String? ?? '',
        exts: json['exts'] is List
            ? (json['exts'] as List).map((e) => '$e').toList()
            : const [],
        icon: json['icon'] as String? ?? '',
        url: json['url'] as String?,
        maxSize: (json['max_size'] as num?)?.toInt(),
        disabled: json['disabled'] as bool? ?? false,
        props: json['props'] is Map
            ? (json['props'] as Map)
                .map((k, v) => MapEntry('$k', v == null ? '' : '$v'))
            : const {},
        platform: json['platform'] as String? ?? '',
        requiredGroupPermission: json['required_group_permission'] is List
            ? (json['required_group_permission'] as List)
                .map((e) => (e as num?)?.toInt() ?? 0)
                .toList()
            : const [],
      );
}

class ViewerGroup {
  final List<SiteViewer> viewers;

  const ViewerGroup({this.viewers = const []});

  factory ViewerGroup.fromJson(Map<String, dynamic> json) => ViewerGroup(
        viewers: json['viewers'] is List
            ? (json['viewers'] as List)
                .whereType<Map>()
                .map((e) => SiteViewer.fromJson(e.cast<String, dynamic>()))
                .toList()
            : const [],
      );
}

/// `/site/config/explorer` 中 App 预览需要的字段。
class ExplorerConfig {
  final List<ViewerGroup> viewerGroups;
  final Map<String, String> defaultViewerMapping;

  /// 是否为移动端过滤 viewer（App 固定按 mobile 处理，与官方一致）。
  static const bool isMobile = true;

  const ExplorerConfig({
    this.viewerGroups = const [],
    this.defaultViewerMapping = const {},
  });

  /// 与官方 siteConfigSlice.ts 一致：按扩展名展开全部可用 viewer。
  List<SiteViewer> viewersFor(String ext) {
    final result = <SiteViewer>[];
    for (final group in viewerGroups) {
      for (final viewer in group.viewers) {
        if (viewer.disabled) continue;
        final platform = viewer.platform.isEmpty ? 'all' : viewer.platform;
        if (platform != 'all' && platform != (isMobile ? 'mobile' : 'pc')) {
          continue;
        }
        if (viewer.exts.any((e) => e.toLowerCase() == ext)) {
          result.add(viewer);
        }
      }
    }
    return result;
  }

  SiteViewer? byId(String id) {
    for (final group in viewerGroups) {
      for (final viewer in group.viewers) {
        if (viewer.id == id) return viewer;
      }
    }
    return null;
  }

  factory ExplorerConfig.fromJson(Map<String, dynamic> json) {
    final groups = json['file_viewers'];
    final mapping = json['default_viewer_mapping'];
    return ExplorerConfig(
      viewerGroups: groups is List
          ? groups
              .whereType<Map>()
              .map((e) => ViewerGroup.fromJson(e.cast<String, dynamic>()))
              .toList()
          : const [],
      defaultViewerMapping: mapping is Map
          ? mapping.map((k, v) => MapEntry('$k', v == null ? '' : '$v'))
          : const {},
    );
  }
}
