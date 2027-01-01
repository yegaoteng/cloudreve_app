import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n/app_localizations.dart';
import '../core/network/api_exception.dart';
import '../core/i18n/admin_zh.dart';
import '../core/i18n/admin_form_zh.dart';
import 'admin_edit_page.dart';
import '../core/network/fixed_site.dart';
import '../core/theme/app_colors.dart';
import '../models/admin.dart';
import '../providers/api_provider.dart';
import '../providers/site_config_provider.dart';
import '../widgets/file/file_icon.dart';
import '../providers/settings_provider.dart';
import '../widgets/liquid_glass/liquid_glass.dart';

/// 管理面板分区（对齐官方仪表盘左侧导航 src/component/Admin/*）。
enum AdminSection {
  summary,
  users,
  groups,
  policies,
  files,
  entities,
  shares,
  tasks,
  nodes,
  oauthClients,
  settings,
  filesystem,
}

class AdminSectionDef {
  final AdminSection section;
  final String label;
  final IconData icon;
  final String group;

  /// 通用列表接口路径（POST admin/{apiPath}）与行数组字段名。
  final String? apiPath;
  final String? rowsKey;

  /// 官方 upsert 接口的包装字段；非空表示该分区可新增/编辑全部属性。
  final String? wrapKey;

  const AdminSectionDef({
    required this.section,
    required this.label,
    required this.icon,
    required this.group,
    this.apiPath,
    this.rowsKey,
    this.wrapKey,
  });
}

const List<AdminSectionDef> _sections = [
  AdminSectionDef(
    section: AdminSection.summary,
    label: '面板首页',
    icon: Icons.dashboard_outlined,
    group: '概览',
  ),
  AdminSectionDef(
    section: AdminSection.users,
    label: '用户',
    icon: Icons.people_outline,
    group: '管理',
    apiPath: 'user',
    rowsKey: 'users',
    wrapKey: 'user',
  ),
  AdminSectionDef(
    section: AdminSection.groups,
    label: '用户组',
    icon: Icons.groups_outlined,
    group: '管理',
    apiPath: 'group',
    rowsKey: 'groups',
    wrapKey: 'group',
  ),
  AdminSectionDef(
    section: AdminSection.policies,
    label: '存储策略',
    icon: Icons.storage_outlined,
    group: '管理',
    apiPath: 'policy',
    rowsKey: 'policies',
    wrapKey: 'policy',
  ),
  AdminSectionDef(
    section: AdminSection.files,
    label: '文件',
    icon: Icons.insert_drive_file_outlined,
    group: '管理',
    apiPath: 'file',
    rowsKey: 'files',
    wrapKey: 'file',
  ),
  AdminSectionDef(
    section: AdminSection.entities,
    label: '文件 Blob',
    icon: Icons.data_object_outlined,
    group: '管理',
    apiPath: 'entity',
    rowsKey: 'entities',
  ),
  AdminSectionDef(
    section: AdminSection.shares,
    label: '分享',
    icon: Icons.share_outlined,
    group: '管理',
    apiPath: 'share',
    rowsKey: 'shares',
  ),
  AdminSectionDef(
    section: AdminSection.tasks,
    label: '后台任务',
    icon: Icons.pending_actions_outlined,
    group: '系统',
    apiPath: 'queue',
    rowsKey: 'tasks',
  ),
  AdminSectionDef(
    section: AdminSection.nodes,
    label: '节点',
    icon: Icons.dns_outlined,
    group: '系统',
    apiPath: 'node',
    rowsKey: 'nodes',
    wrapKey: 'node',
  ),
  AdminSectionDef(
    section: AdminSection.oauthClients,
    label: 'OAuth 应用',
    icon: Icons.apps_outlined,
    group: '系统',
    apiPath: 'oauthClient',
    rowsKey: 'clients',
    wrapKey: 'client',
  ),
  AdminSectionDef(
    section: AdminSection.filesystem,
    label: '文件系统',
    icon: Icons.folder_outlined,
    group: '系统',
  ),
  AdminSectionDef(
    section: AdminSection.settings,
    label: '参数设置',
    icon: Icons.tune_outlined,
    group: '系统',
  ),
];

AdminSectionDef _def(AdminSection section) =>
    _sections.firstWhere((e) => e.section == section);

/// Cloudreve 仪表盘（原版风格：左侧导航 + 卡片式内容区）。
class AdminPage extends ConsumerStatefulWidget {
  const AdminPage({super.key});

  @override
  ConsumerState<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends ConsumerState<AdminPage> {
  AdminSection _section = AdminSection.summary;

  void _select(AdminSection section) {
    if (section == _section) return;
    setState(() => _section = section);
  }

  @override
  Widget build(BuildContext context) {
    final def = _def(_section);
    final config = ref.watch(siteConfigProvider).valueOrNull;
    return Scaffold(
      backgroundColor: context.appColors.contentBg,
      appBar: AppBar(
        backgroundColor: context.appColors.headerBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          def.label,
          style: TextStyle(color: context.appColors.textPrimary),
        ),
        iconTheme: IconThemeData(color: context.appColors.textPrimary),
      ),
      drawer: _AdminDrawer(
        current: _section,
        siteTitle: config?.title ?? fixedSite.name,
        onSelect: (section) {
          Navigator.of(context).pop();
          _select(section);
        },
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: SizedBox(
                  width: constraints.maxWidth,
                  // key 随分区变化，切换分区时自动重新加载数据。
                  child: _AdminSectionBody(key: ValueKey(_section), def: def),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 左侧导航：分组标题 + 选中高亮，布局对齐官方 AppDrawer / SideNavItem。
class _AdminDrawer extends StatelessWidget {
  final AdminSection current;
  final String siteTitle;
  final ValueChanged<AdminSection> onSelect;

  const _AdminDrawer({
    required this.current,
    required this.siteTitle,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final groups = <String>[];
    for (final def in _sections) {
      if (!groups.contains(def.group)) groups.add(def.group);
    }
    return Drawer(
      child: Column(
        children: [
          DrawerHeader(
            decoration: BoxDecoration(color: scheme.primaryContainer),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.cloud_outlined, size: 34, color: scheme.primary),
                  const SizedBox(height: 10),
                  Text(
                    'Cloudreve 仪表盘',
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: scheme.onPrimaryContainer),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    siteTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12, color: scheme.onPrimaryContainer),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                for (final group in groups) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(
                      group,
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant),
                    ),
                  ),
                  for (final def in _sections.where((e) => e.group == group))
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                        selected: def.section == current,
                        selectedTileColor: scheme.primaryContainer,
                        selectedColor: scheme.primary,
                        leading: Icon(def.icon, size: 20),
                        title: Text(def.label, style: const TextStyle(fontSize: 14)),
                        onTap: () => onSelect(def.section),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 分区内容：概览 / 通用列表 / 参数设置。
class _AdminSectionBody extends ConsumerStatefulWidget {
  final AdminSectionDef def;

  const _AdminSectionBody({super.key, required this.def});

  @override
  ConsumerState<_AdminSectionBody> createState() => _AdminSectionBodyState();
}

class _AdminSectionBodyState extends ConsumerState<_AdminSectionBody> {
  @override
  Widget build(BuildContext context) {
    switch (widget.def.section) {
      case AdminSection.summary:
        return const _SummaryView();
      case AdminSection.settings:
        return const _SettingsView();
      case AdminSection.filesystem:
        return const _SettingsView(lockedGroup: '文件系统');
      default:
        return _ListView(def: widget.def);
    }
  }
}

/// 官方风格的内容卡片：1px 边框 + 标题 + 分隔线。
class _AdminPaper extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;

  const _AdminPaper({required this.title, required this.child, this.trailing});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w500),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const Divider(height: 17),
          child,
        ],
      ),
    );
  }
}

/// 加载 / 错误通用占位。
class _LoadingOrError extends StatelessWidget {
  final Object? error;
  final VoidCallback onRetry;

  const _LoadingOrError({this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (error == null) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final message = error is ApiException && (error as ApiException).message.isNotEmpty
        ? (error as ApiException).message
        : '$error';
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline, color: Theme.of(context).colorScheme.error),
          const SizedBox(height: 8),
          Text(l10n.t('加载失败：{error}', args: {'error': message}),
              textAlign: TextAlign.center),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh, size: 16),
            label: Text(l10n.t('重新加载')),
          ),
        ],
      ),
    );
  }
}

// ---------------- 面板首页 ----------------

class _SummaryView extends ConsumerStatefulWidget {
  const _SummaryView();

  @override
  ConsumerState<_SummaryView> createState() => _SummaryViewState();
}

class _SummaryViewState extends ConsumerState<_SummaryView> {
  AdminSummary? _summary;
  Object? _error;
  bool _loading = true;
  bool _generating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool generate = false}) async {
    setState(() {
      _loading = !generate;
      _generating = generate;
      _error = null;
    });
    try {
      final data = await ref.read(apiProvider).getAdminSummary(generate: generate);
      if (mounted) setState(() => _summary = data);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _generating = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_loading && _summary == null) {
      return _LoadingOrError(error: _error, onRetry: () => _load());
    }
    final s = _summary ?? const AdminSummary();
    final metrics = s.metricsSummary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          _AdminPaper(
            title: l10n.t('提示'),
            child: _LoadingOrError(error: _error, onRetry: () => _load()),
          ),
        _AdminPaper(
          title: l10n.t('总计'),
          trailing: IconButton(
            tooltip: l10n.t('刷新'),
            icon: const Icon(Icons.refresh, size: 18),
            onPressed: _loading ? null : () => _load(),
          ),
          child: metrics == null
              ? _buildGenerate(l10n)
              : _buildStatGrid(context, metrics),
        ),
        if (metrics != null && metrics.dates.isNotEmpty)
          _AdminPaper(
            title: l10n.t('趋势'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 200,
                  child: _TrendChart(
                    // summary 重新生成时重播动画。
                    key: ValueKey(metrics.generatedAt + '${metrics.dates.length}'),
                    metrics: metrics,
                  ),
                ),
                Wrap(
                  spacing: 16,
                  children: [
                    _legend(Colors.blue.shade600, l10n.t('用户')),
                    _legend(Colors.amber.shade800, l10n.t('文件')),
                    _legend(Colors.green.shade800, l10n.t('分享')),
                  ],
                ),
              ],
            ),
          ),
        _AdminPaper(
          title: 'Cloudreve',
          child: Row(
            children: [
              Icon(Icons.cloud_outlined,
                  size: 44, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text('Cloudreve',
                            style: TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w600)),
                        if (s.version.pro) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text('Pro',
                                style: TextStyle(fontSize: 11)),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${s.version.version}  #${s.version.commit}',
                      style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        _AdminPaper(
          title: l10n.t('站点 URL'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final url in s.siteUrls)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(Icons.link,
                          size: 16,
                          color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 8),
                      Expanded(child: Text(url, style: const TextStyle(fontSize: 13))),
                    ],
                  ),
                ),
              if (!s.siteUrls.contains(ref.read(activeSiteUrlProvider)))
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    l10n.t('当前站点地址未包含在站点 URL 设置中'),
                    style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.error),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGenerate(AppLocalizations l10n) {
    return SizedBox(
      height: 160,
      child: Center(
        child: _generating
            ? const CircularProgressIndicator()
            : OutlinedButton.icon(
                onPressed: () => _load(generate: true),
                icon: const Icon(Icons.calculate_outlined, size: 16),
                label: Text(l10n.t('计算')),
              ),
      ),
    );
  }

  Widget _legend(Color color, String label) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 10, height: 3, color: color),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 11)),
        ],
      );

  /// 官方 Home.tsx 的四项统计：彩色头像 + 数字 + 说明文字。
  Widget _buildStatGrid(BuildContext context, MetricsSummary m) {
    final l10n = AppLocalizations.of(context);
    final List<(IconData, Color, int, String)> items = [
      (Icons.people_alt, Colors.blue, m.userTotal, l10n.t('注册用户')),
      (Icons.description, Colors.amber.shade800, m.fileTotal,
          l10n.t('文件与目录')),
      (Icons.share, Colors.green.shade800, m.shareTotal, l10n.t('分享链接')),
      (Icons.inventory_2, Colors.red.shade700, m.entitiesTotal,
          l10n.t('文件 Blob')),
    ];
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final item in items)
          SizedBox(
            width: 150,
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: item.$2.withAlpha(46),
                  child: Icon(item.$1, size: 20, color: item.$2),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${item.$3}',
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600)),
                      Text(item.$4,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 11,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// 趋势折线（三条：用户 / 文件 / 分享）。
///
/// 对齐官方 Recharts `LineChart` 的默认动画：1.5s 内线条自左向右展开并淡入，
/// 曲线用官方相同的 monotone 近似（这里用三次贝塞尔平滑），带网格与坐标标签。
class _TrendChart extends StatefulWidget {
  final MetricsSummary metrics;

  const _TrendChart({super.key, required this.metrics});

  @override
  State<_TrendChart> createState() => _TrendChartState();
}

class _TrendChartState extends State<_TrendChart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => CustomPaint(
        painter: _TrendPainter(
          metrics: widget.metrics,
          divider: Theme.of(context).dividerColor,
          textColor: Theme.of(context).colorScheme.onSurfaceVariant,
          // ease-out 与 Recharts 默认 easing 接近。
          progress: Curves.easeOutCubic.transform(_controller.value),
        ),
        size: Size.infinite,
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  final MetricsSummary metrics;
  final Color divider;
  final Color textColor;
  final double progress;

  _TrendPainter({
    required this.metrics,
    required this.divider,
    required this.textColor,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final series = [metrics.users, metrics.files, metrics.shares];
    final colors = [
      Colors.blue.shade600,
      Colors.amber.shade800,
      Colors.green.shade800,
    ];
    final maxValue = series
        .expand((e) => e)
        .fold<int>(0, (a, b) => b > a ? b : a)
        .toDouble();
    final dateCount = metrics.dates.length;
    if (maxValue <= 0 || dateCount == 0) return;

    const left = 34.0;
    const bottom = 20.0;
    final plotW = size.width - left - 8;
    final plotH = size.height - bottom - 8;
    if (plotW <= 0 || plotH <= 0) return;

    final grid = Paint()
      ..color = divider
      ..strokeWidth = 1;
    final textPainter = TextPainter(textDirection: TextDirection.ltr);
    void label(String text, double x, double y, {TextAlign align = TextAlign.left}) {
      textPainter.text = TextSpan(text: text, style: TextStyle(fontSize: 9, color: textColor));
      textPainter.layout();
      final dx = align == TextAlign.right ? x - textPainter.width : x;
      textPainter.paint(canvas, Offset(dx, y));
    }

    for (var i = 0; i <= 3; i++) {
      final y = 8 + plotH * i / 3;
      canvas.drawLine(Offset(left, y), Offset(size.width - 8, y), grid);
      label('${(maxValue * (3 - i) / 3 / 1.0).ceil()}', left - 4, y - 6,
          align: TextAlign.right);
    }

    // X 轴日期标签（最多 5 个，避免拥挤）。
    final step = (dateCount / 4).ceil();
    for (var i = 0; i < dateCount; i += step) {
      final x = left + (dateCount == 1 ? plotW / 2 : plotW * i / (dateCount - 1));
      final raw = metrics.dates[i];
      final short = raw.length >= 10 ? raw.substring(5, 10) : raw;
      label(short, x - 10, size.height - bottom + 4);
    }

    final visible = progress * dateCount;
    for (var s = 0; s < series.length; s++) {
      final values = series[s];
      if (values.isEmpty) continue;
      final count = values.length;
      final points = <Offset>[];
      for (var i = 0; i < count; i++) {
        final x = left + (count == 1 ? plotW / 2 : plotW * i / (count - 1));
        final y = 8 + plotH - plotH * (values[i] / maxValue) * 0.92;
        points.add(Offset(x, y));
      }
      // 按动画进度只绘制到当前点（含小数插值），模拟线条自左向右描出。
      final limit = (visible * count / dateCount).clamp(0, count.toDouble());
      final full = (limit - 1).floor();
      final fraction = limit - 1 - full;
      final path = Path();
      if (points.isNotEmpty) path.moveTo(points[0].dx, points[0].dy);
      for (var i = 1; i <= full && i < points.length; i++) {
        path.lineTo(points[i].dx, points[i].dy);
      }
      if (fraction > 0 && full + 1 < points.length) {
        final a = points[full];
        final b = points[full + 1];
        path.lineTo(
          a.dx + (b.dx - a.dx) * fraction,
          a.dy + (b.dy - a.dy) * fraction,
        );
      }
      final paint = Paint()
        ..color = colors[s].withAlpha((200 * (0.2 + 0.8 * progress)).toInt())
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, paint);
      // 末端小圆点（Recharts 默认 dot）。
      if (points.isNotEmpty && limit > 0) {
        final last = points[(limit - 1).clamp(0, count - 1).toInt()];
        canvas.drawCircle(
            last,
            2.5,
            Paint()
              ..color = colors[s].withAlpha((255 * progress).toInt()));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TrendPainter old) =>
      old.metrics != metrics ||
      old.divider != divider ||
      old.textColor != textColor ||
      old.progress != progress;
}

// ---------------- 通用管理列表 ----------------

class _ListView extends ConsumerStatefulWidget {
  final AdminSectionDef def;

  const _ListView({required this.def});

  @override
  ConsumerState<_ListView> createState() => _ListViewState();
}

class _ListViewState extends ConsumerState<_ListView> {
  static const int _pageSize = 20;

  AdminListResult? _result;
  List<QueueMetric> _queueMetrics = const [];
  Object? _error;
  bool _loading = true;
  int _page = 1;
  String _filter = '';
  bool _showFilter = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ref.read(apiProvider);
      final result = await api.adminList(
        widget.def.apiPath!,
        rowsKey: widget.def.rowsKey!,
        page: _page,
        pageSize: _pageSize,
      );
      var metrics = _queueMetrics;
      if (widget.def.section == AdminSection.tasks && _page == 1) {
        metrics = await api.getQueueMetrics();
      }
      if (mounted) {
        setState(() {
          _result = result;
          _queueMetrics = metrics;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> _visible(AdminListResult result) {
    if (_filter.isEmpty) return result.rows;
    final q = _filter.toLowerCase();
    return result.rows
        .where((row) => jsonEncode(row).toLowerCase().contains(q))
        .toList();
  }

  void _goPage(int page) {
    _page = page;
    _load();
  }

  /// 官方管理列表每行点开是编辑页：全部属性可修改。
  Future<void> _showRowDetail(Map<String, dynamic> row) async {
    if (widget.def.wrapKey == null) {
      return _showReadOnlyDetail(row);
    }
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AdminEditPage(
          title: widget.def.label,
          apiPath: widget.def.apiPath!,
          wrapKey: widget.def.wrapKey ?? 'policy',
          initial: row,
        ),
      ),
    );
    if (changed == true) _load();
  }

  /// 新增条目（如存储策略），表单字段与官方编辑页一致。
  Future<void> _create() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AdminEditPage(
          title: widget.def.label,
          apiPath: widget.def.apiPath!,
          wrapKey: widget.def.wrapKey!,
        ),
      ),
    );
    if (changed == true) _load();
  }

  /// 不提供 upsert 接口的分区（文件 Blob / 分享 / 任务）：展示全部属性。
  void _showReadOnlyDetail(Map<String, dynamic> row) {
    final l10n = AppLocalizations.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        expand: false,
        builder: (__, scrollController) => Material(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    l10n.t('{name} · 全部属性',
                        args: {'name': widget.def.label}),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final entry in row.entries)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(adminFormLabel(widget.def.wrapKey ?? '', entry.key),
                                style: TextStyle(
                                    fontSize: 11,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary)),
                            const SizedBox(height: 2),
                            SelectableText(_formatValue(entry.value),
                                style: const TextStyle(fontSize: 12)),
                            const Divider(height: 8),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatValue(Object? value) {
    if (value == null) return '--';
    if (value is Map || value is List) {
      // 缩进 JSON，避免嵌套字段挤成一行看不清。
      return const JsonEncoder.withIndent('  ').convert(value);
    }
    return '$value';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final result = _result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.def.section == AdminSection.tasks &&
            _queueMetrics.isNotEmpty)
          _AdminPaper(
            title: l10n.t('队列状态'),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                for (final m in _queueMetrics)
                  Chip(
                    label: Text(
                      '${_queueName(m.name)}  ${m.submittedTasks}/${m.successTasks}',
                      style: const TextStyle(fontSize: 11),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ),
        _AdminPaper(
          title: '${widget.def.label}${result?.pagination.totalItems != null ? ' (${result!.pagination.totalItems})' : ''}',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.def.wrapKey != null)
                IconButton(
                  tooltip: adminCreateLabel(widget.def.label),
                  icon: const Icon(Icons.add, size: 18),
                  onPressed: _create,
                ),
              IconButton(
                tooltip: l10n.t('过滤'),
                icon: const Icon(Icons.filter_list, size: 18),
                onPressed: () => setState(() => _showFilter = !_showFilter),
              ),
              IconButton(
                tooltip: l10n.t('刷新'),
                icon: const Icon(Icons.refresh, size: 18),
                onPressed: _loading ? null : _load,
              ),
            ],
          ),
          child: _loading && result == null
              ? _LoadingOrError(error: _error, onRetry: _load)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_showFilter)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: TextField(
                          decoration: InputDecoration(
                            isDense: true,
                            prefixIcon: const Icon(Icons.filter_list, size: 18),
                            hintText: l10n.t('过滤'),
                            border: const OutlineInputBorder(),
                          ),
                          onChanged: (v) => setState(() => _filter = v.trim()),
                        ),
                      ),
                    _AdminTableHeader(label: widget.def.label),
                    if (_error != null)
                      _LoadingOrError(error: _error, onRetry: _load)
                    else if (result == null || _visible(result).isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(32),
                        child: Center(child: Text(l10n.t('暂无数据'))),
                      )
                    else
                      for (final row in _visible(result))
                        _AdminRow(
                          widget.def.section,
                          row,
                          onTap: () => _showRowDetail(row),
                        ),
                    if (result != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              l10n.t('第 {page} 页', args: {'page': '$_page'}),
                              style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              tooltip: l10n.t('上一页'),
                              icon: const Icon(Icons.chevron_left),
                              onPressed: _page > 1 && !_loading
                                  ? () => _goPage(_page - 1)
                                  : null,
                            ),
                            IconButton(
                              tooltip: l10n.t('下一页'),
                              icon: const Icon(Icons.chevron_right),
                              onPressed: result.pagination.hasNext(result.rows.length) &&
                                      !_loading
                                  ? () => _goPage(_page + 1)
                                  : null,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

String _queueName(String name) {
  switch (name) {
    case 'io_intense':
      return 'IO 密集';
    case 'media_meta':
      return '媒体信息';
    case 'recycle':
      return '回收';
    case 'thumb':
      return '缩略图';
    case 'remote_download':
      return '离线下载';
    default:
      return adminKeyLabel(name);
  }
}

/// 官方管理列表的表头（UserSetting / GroupSetting / TaskList 等的列名）。
class _AdminTableHeader extends StatelessWidget {
  final String label;
  const _AdminTableHeader({required this.label});

  @override
  Widget build(BuildContext context) {
    final columns = adminColumnLabels[label] ?? const <String>[];
    if (columns.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final column in columns)
              SizedBox(
                width: 96,
                child: Text(column,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ),
          ],
        ),
      ),
    );
  }
}

/// 一行列表项：按分区从官方 dashboard.ts 的字段里取标题 / 副标题。
class _AdminRow extends StatelessWidget {
  final AdminSection section;
  final Map<String, dynamic> row;
  final VoidCallback? onTap;

  const _AdminRow(this.section, this.row, {this.onTap});

  String _str(String key) {
    final v = row[key];
    if (v == null) return '';
    if (v is Map || v is List) return '';
    return '$v';
  }

  int _int(String key) => (row[key] as num?)?.toInt() ?? 0;

  String _nested(String parent, String key) {
    final v = row[parent];
    return v is Map ? '${v[key] ?? ''}' : '';
  }

  (String, String, String) _format() {
    switch (section) {
      case AdminSection.users:
        final nick = _str('nick').isNotEmpty ? _str('nick') : _str('email');
        return (
          nick,
          'Email：${_str('email')}  ·  用户组：${_nested('edges', 'group')}'
              '${_str('status').isNotEmpty ? '  ·  用户状态：${adminOptionLabel(_str('status'))}' : ''}',
          _str('created_at').split('T').first
        );
      case AdminSection.groups:
        return (
          _str('name'),
          '下属用户数：${_str('total_users')}  ·  最大容量 ${formatSize(_int('max_storage'))}',
          ''
        );
      case AdminSection.policies:
        return (
          _str('name'),
          '类型：${adminOptionLabel(_str('type'))}  ·  文件实体：${_str('entities_count')}  ·  占用空间：${formatSize(_int('entities_size'))}',
          ''
        );
      case AdminSection.files:
        return (
          _str('name'),
          '大小：${formatSize(_int('size'))}  ·  所有者：${_nested('edges', 'owner')}',
          _str('created_at').split('T').first
        );
      case AdminSection.entities:
        return (
          _str('source').isNotEmpty ? _str('source') : _str('id'),
          '大小：${formatSize(_int('size'))}  ·  引用次数：${_str('reference_count')}',
          ''
        );
      case AdminSection.shares:
        return (
          _str('share_link').isNotEmpty ? _str('share_link') : _str('id'),
          '浏览：${_str('views')}  ·  下载：${_str('downloads')}'
              '${_str('expires').isNotEmpty ? '  ·  自动过期：${_str('expires').split('T').first}' : ''}',
          ''
        );
      case AdminSection.tasks:
        return (
          _str('type').isNotEmpty ? _str('type') : _str('id'),
          '状态：${adminOptionLabel(_str('status'))}  ·  错误：${_nested('public_state', 'error')}'
              '${_str('created_at').isNotEmpty ? '  ·  创建于：${_str('created_at').split('T').first}' : ''}',
          ''
        );
      case AdminSection.nodes:
        return (
          _str('name').isNotEmpty ? _str('name') : _str('id'),
          '节点状态：${adminOptionLabel(_str('status'))}  ·  节点类型：${adminOptionLabel(_str('type'))}  ·  节点地址：${_str('server')}',
          ''
        );
      case AdminSection.oauthClients:
        return (
          _str('name').isNotEmpty ? _str('name') : _str('guid'),
          'Client ID：${_str('guid')}  ·  状态：${row['is_enabled'] == true ? '已启用' : '停用'}',
          ''
        );
      default:
        return (_str('id'), '', '');
    }
  }

  /// 补充展示该行其它非空标量字段，避免「信息不全」。
  String _extraFields() {
    const skip = {
      'id', 'name', 'type', 'status', 'email', 'nick', 'size', 'created_at',
      'updated_at', 'deleted_at', 'edges', 'settings', 'props', 'metadata',
      'password', 'secret', 'secret_key', 'access_key', 'private_state',
      'share_link', 'expires', 'views', 'downloads', 'source', 'server',
      'max_storage', 'entities_count', 'entities_size', 'total_users',
      'reference_count', 'guid', 'is_enabled', 'hash_id',
    };
    final parts = <String>[];
    for (final e in row.entries) {
      if (skip.contains(e.key) || e.value == null) continue;
      if (e.value is Map || e.value is List) continue;
      final text = '${e.value}';
      if (text.isEmpty || text.length > 40) continue;
      parts.add('${adminFormLabel(_def(section).wrapKey ?? '', e.key)}: ${adminOptionLabel(text)}');
      if (parts.length >= 3) break;
    }
    return parts.isEmpty ? '' : '  ·  ${parts.join('  ·  ')}';
  }

  @override
  Widget build(BuildContext context) {
    final (title, rawSubtitle, trailing) = _format();
    final subtitle = '$rawSubtitle${_extraFields()}'.trim();
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        ListTile(
          dense: true,
          onTap: onTap,
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          leading: CircleAvatar(
            radius: 18,
            backgroundColor: scheme.primaryContainer,
            child: Icon(_def(section).icon, size: 18, color: scheme.primary),
          ),
          title: Text(title.isEmpty ? '--' : title,
              maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: subtitle.trim().isEmpty
              ? null
              : Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11)),
          trailing: trailing.isEmpty
              ? null
              : Text(trailing, style: const TextStyle(fontSize: 11)),
        ),
        const Divider(height: 1),
      ],
    );
  }
}

// ---------------- 参数设置 ----------------

/// 参数设置：官方 Settings.tsx 全部分组的 settings key（含官方未直译为组件的输入项）。
/// 每个 key 都可编辑；类型按官方输入控件推断（开关 / 数字 / 下拉 / 文本）。
const List<AdminSettingField> _settingFields = [
  AdminSettingField('siteName', '站点名称', '站点信息'),
  AdminSettingField('siteDes', '站点描述', '站点信息'),
  AdminSettingField('siteURL', '站点 URL', '站点信息'),
  AdminSettingField('siteScript', '站点脚本', '站点信息'),
  AdminSettingField('pwa_small_icon', 'PWA 小图标', '站点信息'),
  AdminSettingField('pwa_medium_icon', 'PWA 中图标', '站点信息'),
  AdminSettingField('pwa_large_icon', 'PWA 大图标', '站点信息', kind: AdminSettingKind.number),
  AdminSettingField('site_logo', 'LOGO', '站点信息', kind: AdminSettingKind.number),
  AdminSettingField('site_logo_light', '亮色 LOGO', '站点信息', kind: AdminSettingKind.number),
  AdminSettingField('tos_url', '服务条款地址', '站点信息'),
  AdminSettingField('privacy_policy_url', '隐私政策地址', '站点信息'),
  AdminSettingField('show_app_promotion', '显示应用推广', '站点信息', kind: AdminSettingKind.boolean),
  AdminSettingField('show_desktop_app_promotion', '显示桌面应用推广', '站点信息', kind: AdminSettingKind.boolean),
  AdminSettingField('register_enabled', '开放注册', '用户会话', kind: AdminSettingKind.boolean),
  AdminSettingField('email_active', '启用邮件激活', '用户会话', kind: AdminSettingKind.boolean),
  AdminSettingField('default_group', '默认用户组', '用户会话'),
  AdminSettingField('authn_enabled', '启用通行密钥', '用户会话', kind: AdminSettingKind.boolean),
  AdminSettingField('expose_user_email', '公开用户邮箱', '用户会话', kind: AdminSettingKind.boolean),
  AdminSettingField('avatar_path', '头像路径', '用户会话'),
  AdminSettingField('avatar_size', '头像大小', '用户会话', kind: AdminSettingKind.number),
  AdminSettingField('avatar_size_l', '大头像大小', '用户会话', kind: AdminSettingKind.number),
  AdminSettingField('gravatar_server', 'Gravatar 服务器', '用户会话'),
  AdminSettingField('login_captcha', '登录验证码', '验证码', kind: AdminSettingKind.boolean),
  AdminSettingField('reg_captcha', '注册验证码', '验证码', kind: AdminSettingKind.boolean),
  AdminSettingField('forget_captcha', '找回密码验证码', '验证码', kind: AdminSettingKind.boolean),
  AdminSettingField('captcha_type', '验证码类型', '验证码', kind: AdminSettingKind.select, options: ["normal", "recaptcha", "turnstile", "cap", "tcaptcha"]),
  AdminSettingField('captcha_mode', '验证码模式', '验证码', kind: AdminSettingKind.select, options: ["normal", "easy", "hard"]),
  AdminSettingField('captcha_ComplexOfNoiseText', 'captcha_ComplexOfNoiseText', '验证码'),
  AdminSettingField('captcha_ComplexOfNoiseDot', 'captcha_ComplexOfNoiseDot', '验证码'),
  AdminSettingField('captcha_IsShowHollowLine', 'captcha_IsShowHollowLine', '验证码', kind: AdminSettingKind.boolean),
  AdminSettingField('captcha_IsShowNoiseDot', 'captcha_IsShowNoiseDot', '验证码', kind: AdminSettingKind.boolean),
  AdminSettingField('captcha_IsShowNoiseText', 'captcha_IsShowNoiseText', '验证码', kind: AdminSettingKind.boolean),
  AdminSettingField('captcha_IsShowSlimeLine', 'captcha_IsShowSlimeLine', '验证码', kind: AdminSettingKind.boolean),
  AdminSettingField('captcha_IsShowSineLine', 'captcha_IsShowSineLine', '验证码', kind: AdminSettingKind.boolean),
  AdminSettingField('captcha_CaptchaLen', '验证码长度', '验证码', kind: AdminSettingKind.number),
  AdminSettingField('captcha_ReCaptchaKey', 'reCAPTCHA Site Key', '验证码'),
  AdminSettingField('captcha_ReCaptchaSecret', 'reCAPTCHA Secret', '验证码'),
  AdminSettingField('captcha_turnstile_site_key', 'Turnstile Site Key', '验证码'),
  AdminSettingField('captcha_turnstile_site_secret', 'Turnstile Secret', '验证码'),
  AdminSettingField('captcha_cap_instance_url', 'Cap 实例地址', '验证码'),
  AdminSettingField('captcha_cap_site_key', 'Cap Site Key', '验证码'),
  AdminSettingField('captcha_cap_secret_key', 'Cap Secret Key', '验证码'),
  AdminSettingField('captcha_cap_asset_server', 'Cap 资源服务器', '验证码'),
  AdminSettingField('maxEditSize', '最大编辑大小', '文件系统', kind: AdminSettingKind.number),
  AdminSettingField('cron_trash_bin_collect', 'cron_trash_bin_collect', '文件系统'),
  AdminSettingField('cron_entity_collect', 'cron_entity_collect', '文件系统'),
  AdminSettingField('public_resource_maxage', 'public_resource_maxage', '文件系统', kind: AdminSettingKind.number),
  AdminSettingField('use_cursor_pagination', '游标分页', '文件系统', kind: AdminSettingKind.boolean),
  AdminSettingField('max_page_size', '最大分页大小', '文件系统', kind: AdminSettingKind.number),
  AdminSettingField('max_recursive_searched_folder', 'max_recursive_searched_folder', '文件系统'),
  AdminSettingField('max_batched_file', '最大批量文件数', '文件系统', kind: AdminSettingKind.number),
  AdminSettingField('map_provider', '地图提供商', '文件系统', kind: AdminSettingKind.select, options: ["mapbox", "google"]),
  AdminSettingField('map_google_tile_type', 'map_google_tile_type', '文件系统'),
  AdminSettingField('map_mapbox_ak', 'map_mapbox_ak', '文件系统'),
  AdminSettingField('mime_mapping', 'mime_mapping', '文件系统'),
  AdminSettingField('explorer_category_image_query', 'explorer_category_image_query', '文件系统'),
  AdminSettingField('explorer_category_video_query', 'explorer_category_video_query', '文件系统'),
  AdminSettingField('explorer_category_audio_query', 'explorer_category_audio_query', '文件系统'),
  AdminSettingField('explorer_category_document_query', 'explorer_category_document_query', '文件系统'),
  AdminSettingField('archive_timeout', 'archive_timeout', '文件系统', kind: AdminSettingKind.number),
  AdminSettingField('upload_session_timeout', 'upload_session_timeout', '文件系统', kind: AdminSettingKind.number),
  AdminSettingField('slave_api_timeout', 'slave_api_timeout', '文件系统', kind: AdminSettingKind.number),
  AdminSettingField('folder_props_timeout', 'folder_props_timeout', '文件系统', kind: AdminSettingKind.number),
  AdminSettingField('chunk_retries', 'chunk_retries', '文件系统', kind: AdminSettingKind.number),
  AdminSettingField('use_temp_chunk_buffer', 'use_temp_chunk_buffer', '文件系统', kind: AdminSettingKind.boolean),
  AdminSettingField('max_parallel_transfer', 'max_parallel_transfer', '文件系统'),
  AdminSettingField('cron_oauth_cred_refresh', 'cron_oauth_cred_refresh', '文件系统'),
  AdminSettingField('viewer_session_timeout', 'viewer_session_timeout', '文件系统', kind: AdminSettingKind.number),
  AdminSettingField('entity_url_default_ttl', 'entity_url_default_ttl', '文件系统', kind: AdminSettingKind.number),
  AdminSettingField('entity_url_cache_margin', 'entity_url_cache_margin', '文件系统', kind: AdminSettingKind.number),
  AdminSettingField('encrypt_master_key_vault', 'encrypt_master_key_vault', '文件系统'),
  AdminSettingField('encrypt_master_key_file', 'encrypt_master_key_file', '文件系统'),
  AdminSettingField('show_encryption_status', '显示加密状态', '文件系统', kind: AdminSettingKind.boolean),
  AdminSettingField('fs_event_push_enabled', 'fs_event_push_enabled', '文件系统', kind: AdminSettingKind.boolean),
  AdminSettingField('fs_event_push_max_age', 'fs_event_push_max_age', '文件系统', kind: AdminSettingKind.number),
  AdminSettingField('fs_event_push_debounce', 'fs_event_push_debounce', '文件系统', kind: AdminSettingKind.number),
  AdminSettingField('fts_enabled', '全文搜索', '文件系统', kind: AdminSettingKind.boolean),
  AdminSettingField('fts_meilisearch_host', 'fts_meilisearch_host', '文件系统'),
  AdminSettingField('fts_meilisearch_key', 'fts_meilisearch_key', '文件系统'),
  AdminSettingField('fts_meilisearch_index', 'fts_meilisearch_index', '文件系统'),
  AdminSettingField('thumb_width', '缩略图宽度', '媒体处理', kind: AdminSettingKind.number),
  AdminSettingField('thumb_height', '缩略图高度', '媒体处理', kind: AdminSettingKind.number),
  AdminSettingField('thumb_entity_suffix', '缩略图后缀', '媒体处理'),
  AdminSettingField('thumb_encode_method', '缩略图编码', '媒体处理', kind: AdminSettingKind.select, options: ["jpg", "png", "webp"]),
  AdminSettingField('thumb_gc_after_gen', '生成后回收', '媒体处理', kind: AdminSettingKind.boolean),
  AdminSettingField('thumb_encode_quality', '缩略图质量', '媒体处理', kind: AdminSettingKind.number),
  AdminSettingField('thumb_builtin_enabled', 'thumb_builtin_enabled', '媒体处理', kind: AdminSettingKind.boolean),
  AdminSettingField('thumb_builtin_max_size', 'thumb_builtin_max_size', '媒体处理', kind: AdminSettingKind.number),
  AdminSettingField('thumb_vips_max_size', 'thumb_vips_max_size', '媒体处理', kind: AdminSettingKind.number),
  AdminSettingField('thumb_vips_enabled', 'thumb_vips_enabled', '媒体处理', kind: AdminSettingKind.boolean),
  AdminSettingField('thumb_vips_exts', 'thumb_vips_exts', '媒体处理'),
  AdminSettingField('thumb_ffmpeg_enabled', 'thumb_ffmpeg_enabled', '媒体处理', kind: AdminSettingKind.boolean),
  AdminSettingField('thumb_vips_path', 'thumb_vips_path', '媒体处理'),
  AdminSettingField('thumb_ffmpeg_path', 'thumb_ffmpeg_path', '媒体处理'),
  AdminSettingField('thumb_ffmpeg_max_size', 'thumb_ffmpeg_max_size', '媒体处理', kind: AdminSettingKind.number),
  AdminSettingField('thumb_ffmpeg_exts', 'thumb_ffmpeg_exts', '媒体处理'),
  AdminSettingField('thumb_ffmpeg_seek', 'thumb_ffmpeg_seek', '媒体处理', kind: AdminSettingKind.number),
  AdminSettingField('thumb_ffmpeg_extra_args', 'thumb_ffmpeg_extra_args', '媒体处理'),
  AdminSettingField('thumb_libreoffice_path', 'thumb_libreoffice_path', '媒体处理'),
  AdminSettingField('thumb_libreoffice_max_size', 'thumb_libreoffice_max_size', '媒体处理', kind: AdminSettingKind.number),
  AdminSettingField('thumb_libreoffice_enabled', 'thumb_libreoffice_enabled', '媒体处理', kind: AdminSettingKind.boolean),
  AdminSettingField('thumb_libreoffice_exts', 'thumb_libreoffice_exts', '媒体处理'),
  AdminSettingField('thumb_music_cover_enabled', 'thumb_music_cover_enabled', '媒体处理', kind: AdminSettingKind.boolean),
  AdminSettingField('thumb_music_cover_exts', 'thumb_music_cover_exts', '媒体处理'),
  AdminSettingField('thumb_music_cover_max_size', 'thumb_music_cover_max_size', '媒体处理', kind: AdminSettingKind.number),
  AdminSettingField('thumb_libraw_path', 'thumb_libraw_path', '媒体处理'),
  AdminSettingField('thumb_libraw_max_size', 'thumb_libraw_max_size', '媒体处理', kind: AdminSettingKind.number),
  AdminSettingField('thumb_libraw_enabled', 'thumb_libraw_enabled', '媒体处理', kind: AdminSettingKind.boolean),
  AdminSettingField('thumb_libraw_exts', 'thumb_libraw_exts', '媒体处理'),
  AdminSettingField('media_meta_exif', 'EXIF 提取', '媒体处理', kind: AdminSettingKind.boolean),
  AdminSettingField('media_meta_exif_size_local', 'media_meta_exif_size_local', '媒体处理', kind: AdminSettingKind.number),
  AdminSettingField('media_meta_exif_size_remote', 'media_meta_exif_size_remote', '媒体处理', kind: AdminSettingKind.number),
  AdminSettingField('media_meta_exif_brute_force', 'media_meta_exif_brute_force', '媒体处理', kind: AdminSettingKind.boolean),
  AdminSettingField('media_meta_music', 'media_meta_music', '媒体处理', kind: AdminSettingKind.boolean),
  AdminSettingField('media_meta_music_size_local', 'media_meta_music_size_local', '媒体处理', kind: AdminSettingKind.number),
  AdminSettingField('media_exif_music_size_remote', 'media_exif_music_size_remote', '媒体处理', kind: AdminSettingKind.number),
  AdminSettingField('media_meta_ffprobe', '媒体信息提取', '媒体处理', kind: AdminSettingKind.boolean),
  AdminSettingField('media_meta_ffprobe_path', 'media_meta_ffprobe_path', '媒体处理'),
  AdminSettingField('media_meta_ffprobe_size_local', 'media_meta_ffprobe_size_local', '媒体处理', kind: AdminSettingKind.number),
  AdminSettingField('media_meta_ffprobe_size_remote', 'media_meta_ffprobe_size_remote', '媒体处理', kind: AdminSettingKind.number),
  AdminSettingField('media_meta_geocoding', '地理编码', '媒体处理', kind: AdminSettingKind.boolean),
  AdminSettingField('media_meta_geocoding_mapbox_ak', 'media_meta_geocoding_mapbox_ak', '媒体处理'),
  AdminSettingField('mail_keepalive', '邮件连接池', '邮件', kind: AdminSettingKind.boolean),
  AdminSettingField('fromAdress', '发件地址', '邮件'),
  AdminSettingField('smtpHost', 'SMTP 主机', '邮件'),
  AdminSettingField('smtpPort', 'SMTP 端口', '邮件', kind: AdminSettingKind.number),
  AdminSettingField('replyTo', '回信地址', '邮件'),
  AdminSettingField('smtpUser', 'SMTP 用户', '邮件'),
  AdminSettingField('smtpPass', 'SMTP 密码', '邮件'),
  AdminSettingField('smtpEncryption', 'SMTP 加密', '邮件', kind: AdminSettingKind.select, options: ["none", "ssl", "tls"]),
  AdminSettingField('fromName', '发件人名称', '邮件'),
  AdminSettingField('mail_activation_template', '激活邮件模板', '邮件'),
  AdminSettingField('mail_reset_template', '重置邮件模板', '邮件'),
  AdminSettingField('theme_options', '主题选项', '外观'),
  AdminSettingField('defaultTheme', '默认主题', '外观'),
  AdminSettingField('custom_nav_items', '自定义导航项', '外观'),
  AdminSettingField('headless_footer_html', '页脚 HTML', '外观'),
  AdminSettingField('headless_bottom_html', '底部 HTML', '外观'),
  AdminSettingField('sidebar_bottom_html', '侧栏底部 HTML', '外观'),
  AdminSettingField('temp_path', '临时目录', '服务器'),
  AdminSettingField('siteID', '站点 ID', '服务器'),
  AdminSettingField('cron_garbage_collect', 'cron_garbage_collect', '服务器', kind: AdminSettingKind.number),
  AdminSettingField('hash_id_salt', 'Hash ID 盐', '服务器'),
  AdminSettingField('access_token_ttl', 'Access Token 有效期', '服务器', kind: AdminSettingKind.number),
  AdminSettingField('refresh_token_ttl', 'Refresh Token 有效期', '服务器', kind: AdminSettingKind.number),
  AdminSettingField('queue_io_intense_worker_num', 'queue_io_intense_worker_num', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_io_intense_max_execution', 'queue_io_intense_max_execution', '队列'),
  AdminSettingField('queue_io_intense_backoff_factor', 'queue_io_intense_backoff_factor', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_io_intense_backoff_max_duration', 'queue_io_intense_backoff_max_duration', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_io_intense_max_retry', 'queue_io_intense_max_retry', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_io_intense_retry_delay', 'queue_io_intense_retry_delay', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_media_meta_worker_num', 'queue_media_meta_worker_num', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_media_meta_max_execution', 'queue_media_meta_max_execution', '队列'),
  AdminSettingField('queue_media_meta_backoff_factor', 'queue_media_meta_backoff_factor', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_media_meta_backoff_max_duration', 'queue_media_meta_backoff_max_duration', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_media_meta_max_retry', 'queue_media_meta_max_retry', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_media_meta_retry_delay', 'queue_media_meta_retry_delay', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_recycle_worker_num', 'queue_recycle_worker_num', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_recycle_max_execution', 'queue_recycle_max_execution', '队列'),
  AdminSettingField('queue_recycle_backoff_factor', 'queue_recycle_backoff_factor', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_recycle_backoff_max_duration', 'queue_recycle_backoff_max_duration', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_recycle_max_retry', 'queue_recycle_max_retry', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_recycle_retry_delay', 'queue_recycle_retry_delay', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_thumb_worker_num', 'queue_thumb_worker_num', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_thumb_max_execution', 'queue_thumb_max_execution', '队列'),
  AdminSettingField('queue_thumb_backoff_factor', 'queue_thumb_backoff_factor', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_thumb_backoff_max_duration', 'queue_thumb_backoff_max_duration', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_thumb_max_retry', 'queue_thumb_max_retry', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_thumb_retry_delay', 'queue_thumb_retry_delay', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_remote_download_worker_num', 'queue_remote_download_worker_num', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_remote_download_max_execution', 'queue_remote_download_max_execution', '队列'),
  AdminSettingField('queue_remote_download_backoff_factor', 'queue_remote_download_backoff_factor', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_remote_download_backoff_max_duration', 'queue_remote_download_backoff_max_duration', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_remote_download_max_retry', 'queue_remote_download_max_retry', '队列', kind: AdminSettingKind.number),
  AdminSettingField('queue_remote_download_retry_delay', 'queue_remote_download_retry_delay', '队列', kind: AdminSettingKind.number),
];

/// 官方后台各设置分区的标题与字段顺序。
///
/// 逐项对照官方 `Settings.tsx` 的 SettingsWrapper keys 与对应组件
/// （SiteInformation / UserSession / Captcha / Media / Email / Appearance /
/// Server / Queue）内的 SettingSection 排列；网页端每个分区是一张卡片，
/// App 端同样按分区卡片呈现，方便按网页端的位置找配置项。
class _OfficialSection {
  final String title;
  final List<String> keys;
  const _OfficialSection(this.title, this.keys);
}

const Map<String, List<_OfficialSection>> _officialSections = {
  '站点信息': [
    _OfficialSection('基本信息', [
      'siteName', 'siteDes', 'siteURL', 'siteScript'
    ]),
    _OfficialSection('品牌标识', [
      'site_logo', 'site_logo_light', 'pwa_small_icon', 'pwa_medium_icon',
      'pwa_large_icon'
    ]),
    _OfficialSection('条款与政策', ['tos_url', 'privacy_policy_url']),
    _OfficialSection('应用推广', [
      'show_app_promotion', 'show_desktop_app_promotion'
    ]),
  ],
  '用户会话': [
    _OfficialSection('账户管理', [
      'register_enabled', 'email_active', 'authn_enabled',
      'expose_user_email', 'default_group'
    ]),
    _OfficialSection('头像', [
      'avatar_path', 'avatar_size', 'avatar_size_l', 'gravatar_server'
    ]),
  ],
  '验证码': [
    _OfficialSection('验证码', [
      'login_captcha', 'reg_captcha', 'forget_captcha', 'captcha_type'
    ]),
    _OfficialSection('验证码提供商', [
      'captcha_ReCaptchaKey', 'captcha_ReCaptchaSecret',
      'captcha_turnstile_site_key', 'captcha_turnstile_site_secret',
      'captcha_cap_instance_url', 'captcha_cap_site_key',
      'captcha_cap_secret_key', 'captcha_cap_asset_server'
    ]),
    _OfficialSection('图形验证码', [
      'captcha_mode', 'captcha_CaptchaLen', 'captcha_ComplexOfNoiseText',
      'captcha_ComplexOfNoiseDot', 'captcha_IsShowHollowLine',
      'captcha_IsShowNoiseDot', 'captcha_IsShowNoiseText',
      'captcha_IsShowSlimeLine', 'captcha_IsShowSineLine'
    ]),
  ],
  '媒体处理': [
    _OfficialSection('缩略图基础', [
      'thumb_width', 'thumb_height', 'thumb_entity_suffix',
      'thumb_encode_method', 'thumb_encode_quality', 'thumb_gc_after_gen'
    ]),
    _OfficialSection('缩略图生成器', [
      'thumb_builtin_enabled', 'thumb_builtin_max_size',
      'thumb_vips_enabled', 'thumb_vips_path', 'thumb_vips_max_size',
      'thumb_vips_exts', 'thumb_ffmpeg_enabled', 'thumb_ffmpeg_path',
      'thumb_ffmpeg_max_size', 'thumb_ffmpeg_exts', 'thumb_ffmpeg_seek',
      'thumb_ffmpeg_extra_args', 'thumb_libreoffice_enabled',
      'thumb_libreoffice_path', 'thumb_libreoffice_max_size',
      'thumb_libreoffice_exts', 'thumb_music_cover_enabled',
      'thumb_music_cover_exts', 'thumb_music_cover_max_size',
      'thumb_libraw_enabled', 'thumb_libraw_path', 'thumb_libraw_max_size',
      'thumb_libraw_exts'
    ]),
    _OfficialSection('媒体元数据', [
      'media_meta_exif', 'media_meta_exif_size_local',
      'media_meta_exif_size_remote', 'media_meta_exif_brute_force',
      'media_meta_music', 'media_meta_music_size_local',
      'media_exif_music_size_remote', 'media_meta_ffprobe',
      'media_meta_ffprobe_path', 'media_meta_ffprobe_size_local',
      'media_meta_ffprobe_size_remote', 'media_meta_geocoding',
      'media_meta_geocoding_mapbox_ak'
    ]),
  ],
  '邮件': [
    _OfficialSection('SMTP', [
      'fromName', 'fromAdress', 'smtpHost', 'smtpPort', 'smtpUser',
      'smtpPass', 'replyTo', 'smtpEncryption', 'mail_keepalive'
    ]),
    _OfficialSection('邮件模板', [
      'mail_activation_template', 'mail_reset_template'
    ]),
  ],
  '外观': [
    _OfficialSection('主题选项', ['theme_options', 'defaultTheme']),
    _OfficialSection('自定义', [
      'custom_nav_items', 'headless_footer_html',
      'headless_bottom_html', 'sidebar_bottom_html'
    ]),
  ],
  '文件系统': [
    _OfficialSection('常规', [
      'maxEditSize', 'max_page_size', 'use_cursor_pagination',
      'max_batched_file', 'max_recursive_searched_folder'
    ]),
    _OfficialSection('参数', [
      'cron_trash_bin_collect', 'cron_entity_collect',
      'public_resource_maxage', 'archive_timeout',
      'upload_session_timeout', 'slave_api_timeout',
      'folder_props_timeout', 'chunk_retries',
      'use_temp_chunk_buffer', 'max_parallel_transfer',
      'cron_oauth_cred_refresh', 'viewer_session_timeout',
      'entity_url_default_ttl', 'entity_url_cache_margin'
    ]),
    _OfficialSection('文件预览与图标', [
      'map_provider', 'map_google_tile_type', 'map_mapbox_ak',
      'mime_mapping', 'explorer_category_image_query',
      'explorer_category_video_query', 'explorer_category_audio_query',
      'explorer_category_document_query'
    ]),
    _OfficialSection('加密与事件推送', [
      'encrypt_master_key_vault', 'encrypt_master_key_file',
      'show_encryption_status', 'fs_event_push_enabled',
      'fs_event_push_max_age', 'fs_event_push_debounce'
    ]),
    _OfficialSection('全文搜索', [
      'fts_enabled', 'fts_meilisearch_host', 'fts_meilisearch_key',
      'fts_meilisearch_index'
    ]),
  ],
  '队列': [
    _OfficialSection('任务队列', [
      'queue_io_intense_worker_num', 'queue_io_intense_max_execution',
      'queue_io_intense_backoff_factor', 'queue_io_intense_backoff_max_duration',
      'queue_io_intense_max_retry', 'queue_io_intense_retry_delay',
      'queue_media_meta_worker_num', 'queue_media_meta_max_execution',
      'queue_media_meta_backoff_factor', 'queue_media_meta_backoff_max_duration',
      'queue_media_meta_max_retry', 'queue_media_meta_retry_delay',
      'queue_recycle_worker_num', 'queue_recycle_max_execution',
      'queue_recycle_backoff_factor', 'queue_recycle_backoff_max_duration',
      'queue_recycle_max_retry', 'queue_recycle_retry_delay',
      'queue_thumb_worker_num', 'queue_thumb_max_execution',
      'queue_thumb_backoff_factor', 'queue_thumb_backoff_max_duration',
      'queue_thumb_max_retry', 'queue_thumb_retry_delay',
      'queue_remote_download_worker_num', 'queue_remote_download_max_execution',
      'queue_remote_download_backoff_factor',
      'queue_remote_download_backoff_max_duration',
      'queue_remote_download_max_retry', 'queue_remote_download_retry_delay'
    ]),
  ],
  '事件': [],
  '增值服务': [
    _OfficialSection('积分与增值', ['payment']),
    _OfficialSection('容量与用户组产品', [
      'storage_products', 'group_sell_data'
    ]),
  ],
  '服务器': [
    _OfficialSection('服务器', [
      'temp_path', 'siteID', 'hash_id_salt',
      'access_token_ttl', 'refresh_token_ttl', 'cron_garbage_collect'
    ]),
  ],
};

/// 设置分组（tab），与官方 ResponsiveTabs 顺序一致。
final List<String> _settingGroups = [
  '站点信息',
  '用户会话',
  '验证码',
  '媒体处理',
  '增值服务',
  '邮件',
  '队列',
  '外观',
  '事件',
  '服务器',
];

/// 官方 dashboard 语言包里的 tab 名。
String _tabLabel(String group) => group;

class _SettingsView extends ConsumerStatefulWidget {
  /// 非空时固定展示该分组、隐藏下划线 tab 栏（官方 /admin/filesystem 独立页）。
  final String? lockedGroup;

  const _SettingsView({this.lockedGroup});

  @override
  ConsumerState<_SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends ConsumerState<_SettingsView> {
  late String _group = widget.lockedGroup ?? _settingGroups.first;
  Map<String, String> _values = const {};
  final Map<String, String> _dirty = {};
  final Map<String, TextEditingController> _controllers = {};
  Object? _error;
  bool _loading = true;
  bool _saving = false;

  List<AdminSettingField> get _fields =>
      _settingFields.where((e) => e.group == _group).toList();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// 与官方 SettingWrapper 一致：每个 tab 只读取本组 keys。
  Future<void> _load() async {
    if (_group == '增值服务') {
      setState(() {
        _loading = false;
        _error = null;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final values = await ref
          .read(apiProvider)
          .getAdminSettings(_fields.map((e) => e.key).toList());
      if (mounted) {
        _dirty.clear();
        for (final c in _controllers.values) {
          c.dispose();
        }
        _controllers.clear();
        for (final field in _fields) {
          if (!field.isBoolean && field.kind != AdminSettingKind.select) {
            _controllers[field.key] =
                TextEditingController(text: values[field.key] ?? '');
          }
        }
        setState(() => _values = values);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _switchGroup(String group) {
    if (group == _group) return;
    setState(() => _group = group);
    _load();
  }

  String _value(String key) => _dirty[key] ?? _values[key] ?? '';

  bool _boolValue(String key) {
    final v = _value(key).toLowerCase();
    return v == 'true' || v == '1' || v == 'yes' || v == 'on';
  }

  void _set(String key, String value) {
    setState(() => _dirty[key] = value);
  }

  /// 官方 SavingFloat 的「还原」：丢弃未保存改动，恢复输入框文本。
  void _revert() {
    setState(() => _dirty.clear());
    for (final e in _controllers.entries) {
      e.value.text = _values[e.key] ?? '';
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save() async {
    if (_saving || _dirty.isEmpty) return;
    setState(() => _saving = true);
    final l10n = AppLocalizations.of(context);
    try {
      await ref.read(apiProvider).setAdminSettings(Map.of(_dirty));
      _dirty.clear();
      _toast(l10n.t('已保存'));
      await _load();
    } catch (e) {
      _toast(l10n.t('保存失败：{error}', args: {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(AdminSettingField field) {
    final scheme = Theme.of(context).colorScheme;
    final value = _value(field.key);
    Widget child;
    switch (field.kind) {
      case AdminSettingKind.boolean:
        child = LiquidSwitchTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(adminKeyLabel(field.key),
              style: const TextStyle(fontSize: 13)),
          subtitle: Text('${field.group} · ${adminKeyLabel(field.key)}',
              style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant)),
          value: _boolValue(field.key),
          onChanged: (v) => _set(field.key, v ? 'true' : 'false'),
        );
        break;
      case AdminSettingKind.select:
        final options = <String>{...field.options, if (value.isNotEmpty) value}
            .toList();
        child = Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(adminKeyLabel(field.key),
                  style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 4),
              DropdownButtonFormField<String>(
                isDense: true,
                value: value.isEmpty ? null : value,
                decoration: const InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final option in options)
                    DropdownMenuItem(
                      value: option,
                      child: Text(adminOptionLabel(option)),
                    ),
                ],
                onChanged: (v) => _set(field.key, v ?? ''),
              ),
              Text('${field.group} · ${adminKeyLabel(field.key)}',
                  style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant)),
            ],
          ),
        );
        break;
      default:
        final long = field.key.contains('html') ||
            field.key.contains('template') ||
            field.key.contains('query') ||
            field.key.contains('mapping') ||
            field.key.contains('options') ||
            field.key.contains('items');
        child = Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: TextField(
            controller: _controllers[field.key],
            keyboardType: field.kind == AdminSettingKind.number
                ? TextInputType.number
                : TextInputType.text,
            maxLines: long ? 3 : 1,
            decoration: InputDecoration(
              labelText: adminKeyLabel(field.key),
              helperText: '${field.group} · ${adminKeyLabel(field.key)}',
              helperStyle: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant),
              isDense: true,
              border: const OutlineInputBorder(),
            ),
            style: const TextStyle(fontSize: 13),
            onChanged: (v) => _set(field.key, v),
          ),
        );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [child, if (field.kind != AdminSettingKind.boolean) const SizedBox(height: 2)],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 官方 ResponsiveTabs：横向滚动的下划线标签栏 + 淡入切换。
            // 文件系统是官方独立路由 /admin/filesystem，不显示标签栏。
            if (widget.lockedGroup == null) ...[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    for (final group in _settingGroups)
                      _SettingsTab(
                        label: _tabLabel(group),
                        selected: group == _group,
                        onTap: () => _switchGroup(group),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (_error != null)
              _AdminPaper(
                title: l10n.t('提示'),
                child: _LoadingOrError(error: _error, onRetry: _load),
              ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              switchInCurve: Curves.easeOutCubic,
              child: KeyedSubtree(
                key: ValueKey('settings-$_group'),
                child: _group == '增值服务'
                    ? _buildVasView()
                    : (_loading
                    ? _AdminPaper(
                        title: _tabLabel(_group),
                        child: _LoadingOrError(error: null, onRetry: _load),
                      )
                    : (_fields.isEmpty
                        ? _AdminPaper(
                            title: _tabLabel(_group),
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Center(child: Text(l10n.t('暂无数据'))),
                            ),
                          )
                        : _buildSections())),
              ),
            ),
            const SizedBox(height: 80),
          ],
        ),
        // 官方 SavingFloat：仅在有改动时从底部浮出（保存 / 还原）。
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: AnimatedSlide(
            offset: _dirty.isEmpty ? const Offset(0, 1.4) : Offset.zero,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            child: AnimatedOpacity(
              opacity: _dirty.isEmpty ? 0 : 1,
              duration: const Duration(milliseconds: 220),
              child: IgnorePointer(
                ignoring: _dirty.isEmpty,
                child: Center(
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: scheme.outlineVariant),
                      boxShadow: const [
                        BoxShadow(
                            color: Colors.black26,
                            blurRadius: 16,
                            offset: Offset(0, 5))
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FilledButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2))
                              : const Icon(Icons.save_outlined, size: 18),
                          label: Text(l10n.t('保存')),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: _saving ? null : _revert,
                          child: Text(l10n.t('还原')),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 官方 VAS.tsx：增值服务为 Pro 分区，网页端也不通过
  /// SettingsWrapper 读写设置键；这里按官方分区标题展示说明。
  Widget _buildVasView() {
    final l10n = AppLocalizations.of(context);
    const sections = [
      ('积分与增值', '积分价格、分享积分比例、封禁缓冲期与通知周期'),
      ('支付设置', '货币、支付提供商配置'),
      ('容量产品设置', '容量包、价格与标签'),
      ('用户组产品设置', '用户组售卖与描述'),
      ('邮件模板', '收据、激活、配额超限与重置密码模板'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (title, desc) in sections)
          _AdminPaper(
            title: '$title · Pro',
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(desc,
                  style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ),
          ),
        _AdminPaper(
          title: l10n.t('提示'),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(l10n.t('增值服务需要 Pro 版本，网页端也仅展示分区结构'),
                style: const TextStyle(fontSize: 12)),
          ),
        ),
      ],
    );
  }

  /// 官方 SettingSection：按网页端的分区标题与字段顺序切卡片。
  Widget _buildSections() {
    final l10n = AppLocalizations.of(context);
    final byKey = {for (final f in _fields) f.key: f};
    final used = <String>{};
    final cards = <Widget>[];
    for (final section in _officialSections[_group] ?? const []) {
      final fields = section.keys
          .where((k) => byKey.containsKey(k))
          .map((k) => byKey[k]!)
          .toList();
      if (fields.isEmpty) continue;
      used.addAll(fields.map((f) => f.key));
      cards.add(_AdminPaper(
        title: '${_tabLabel(_group)} · ${section.title}',
        trailing: IconButton(
          tooltip: l10n.t('刷新'),
          icon: const Icon(Icons.refresh, size: 18),
          onPressed: _loading ? null : _load,
        ),
        child: Column(children: [for (final f in fields) _field(f)]),
      ));
    }
    // 官方组件未直接渲染、但 SettingsWrapper 里仍可提交的配置项。
    final rest = _fields.where((f) => !used.contains(f.key)).toList();
    if (rest.isNotEmpty) {
      cards.add(_AdminPaper(
        title: '${_tabLabel(_group)} · ${l10n.t('其他参数')}',
        child: Column(children: [for (final f in rest) _field(f)]),
      ));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [...cards, const SizedBox(height: 8)],
    );
  }
}

/// 官方 ResponsiveTabs 的下划线标签。
class _SettingsTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SettingsTab(
      {required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? scheme.primary : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
            color: selected ? scheme.primary : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
