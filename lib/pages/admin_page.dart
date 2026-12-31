import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n/app_localizations.dart';
import '../core/network/api_exception.dart';
import '../core/network/fixed_site.dart';
import '../core/theme/app_colors.dart';
import '../models/admin.dart';
import '../providers/api_provider.dart';
import '../providers/site_config_provider.dart';
import '../widgets/file/file_icon.dart';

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
}

class AdminSectionDef {
  final AdminSection section;
  final String label;
  final IconData icon;
  final String group;

  /// 通用列表接口路径（POST admin/{apiPath}）与行数组字段名。
  final String? apiPath;
  final String? rowsKey;

  const AdminSectionDef({
    required this.section,
    required this.label,
    required this.icon,
    required this.group,
    this.apiPath,
    this.rowsKey,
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
  ),
  AdminSectionDef(
    section: AdminSection.groups,
    label: '用户组',
    icon: Icons.groups_outlined,
    group: '管理',
    apiPath: 'group',
    rowsKey: 'groups',
  ),
  AdminSectionDef(
    section: AdminSection.policies,
    label: '存储策略',
    icon: Icons.storage_outlined,
    group: '管理',
    apiPath: 'policy',
    rowsKey: 'policies',
  ),
  AdminSectionDef(
    section: AdminSection.files,
    label: '文件',
    icon: Icons.insert_drive_file_outlined,
    group: '管理',
    apiPath: 'file',
    rowsKey: 'files',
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
  ),
  AdminSectionDef(
    section: AdminSection.oauthClients,
    label: 'OAuth 应用',
    icon: Icons.apps_outlined,
    group: '系统',
    apiPath: 'oauthClient',
    rowsKey: 'clients',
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
            child: SizedBox(
              height: 180,
              child: _TrendChart(metrics: metrics),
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
              if (!s.siteUrls.contains(fixedSiteUrl))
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

/// 趋势折线（三条：用户 / 文件 / 分享），纯 CustomPaint 绘制。
class _TrendChart extends StatelessWidget {
  final MetricsSummary metrics;

  const _TrendChart({required this.metrics});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _TrendPainter(metrics: metrics, divider: Theme.of(context).dividerColor),
      size: Size.infinite,
    );
  }
}

class _TrendPainter extends CustomPainter {
  final MetricsSummary metrics;
  final Color divider;

  _TrendPainter({required this.metrics, required this.divider});

  @override
  void paint(Canvas canvas, Size size) {
    final series = [metrics.users, metrics.files, metrics.shares];
    final colors = [Colors.blue.shade600, Colors.amber.shade800, Colors.green.shade800];
    final maxValue = series
        .expand((e) => e)
        .fold<int>(0, (a, b) => b > a ? b : a)
        .toDouble();
    if (maxValue <= 0 || metrics.dates.isEmpty) return;

    final grid = Paint()
      ..color = divider
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = size.height * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    for (var s = 0; s < series.length; s++) {
      final values = series[s];
      if (values.isEmpty) continue;
      final paint = Paint()
        ..color = colors[s]
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke;
      final path = Path();
      for (var i = 0; i < values.length; i++) {
        final x = values.length == 1
            ? size.width / 2
            : size.width * i / (values.length - 1);
        final y = size.height - size.height * (values[i] / maxValue) * 0.9;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _TrendPainter old) =>
      old.metrics != metrics || old.divider != divider;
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

  void _goPage(int page) {
    _page = page;
    _load();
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
          trailing: IconButton(
            tooltip: l10n.t('刷新'),
            icon: const Icon(Icons.refresh, size: 18),
            onPressed: _loading ? null : _load,
          ),
          child: _loading && result == null
              ? _LoadingOrError(error: _error, onRetry: _load)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error != null)
                      _LoadingOrError(error: _error, onRetry: _load)
                    else if (result == null || result.rows.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(32),
                        child: Center(child: Text(l10n.t('暂无数据'))),
                      )
                    else
                      for (final row in result.rows) _AdminRow(widget.def.section, row),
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
      return name;
  }
}

/// 一行列表项：按分区从官方 dashboard.ts 的字段里取标题 / 副标题。
class _AdminRow extends StatelessWidget {
  final AdminSection section;
  final Map<String, dynamic> row;

  const _AdminRow(this.section, this.row);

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
          '${_str('email')}  ·  ${_nested('edges', 'group')}'
              '${_str('status').isNotEmpty ? '  ·  ${_str('status')}' : ''}',
          _str('created_at').split('T').first
        );
      case AdminSection.groups:
        return (
          _str('name'),
          '${_str('total_users')} 用户  ·  容量 ${formatSize(_int('max_storage'))}',
          ''
        );
      case AdminSection.policies:
        return (
          _str('name'),
          '${_str('type')}  ·  ${_str('entities_count')} 个 Blob  ·  ${formatSize(_int('entities_size'))}',
          ''
        );
      case AdminSection.files:
        return (
          _str('name'),
          '${formatSize(_int('size'))}  ·  ${_nested('edges', 'owner')}',
          _str('created_at').split('T').first
        );
      case AdminSection.entities:
        return (
          _str('source').isNotEmpty ? _str('source') : _str('id'),
          '${formatSize(_int('size'))}  ·  引用 ${_str('reference_count')}',
          ''
        );
      case AdminSection.shares:
        return (
          _str('share_link').isNotEmpty ? _str('share_link') : _str('id'),
          '浏览 ${_str('views')}  ·  下载 ${_str('downloads')}'
              '${_str('expires').isNotEmpty ? '  ·  ${_str('expires').split('T').first}' : ''}',
          ''
        );
      case AdminSection.tasks:
        return (
          _str('type').isNotEmpty ? _str('type') : _str('id'),
          '${_str('status')}  ·  ${_nested('public_state', 'error')}'
              '${_str('created_at').isNotEmpty ? '  ·  ${_str('created_at').split('T').first}' : ''}',
          ''
        );
      case AdminSection.nodes:
        return (
          _str('name').isNotEmpty ? _str('name') : _str('id'),
          '${_str('type')}  ·  ${_str('status')}  ·  ${_str('server')}',
          ''
        );
      case AdminSection.oauthClients:
        return (
          _str('name').isNotEmpty ? _str('name') : _str('guid'),
          '${_str('guid')}  ·  ${row['is_enabled'] == true ? '启用' : '停用'}',
          ''
        );
      default:
        return (_str('id'), '', '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final (title, subtitle, trailing) = _format();
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        ListTile(
          dense: true,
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

/// 常用设置项（与官方 Settings.tsx 的 settings 数组一致）。
const List<AdminSettingField> _settingFields = [
  AdminSettingField('siteName', '站点名称', '站点信息'),
  AdminSettingField('siteDes', '站点描述', '站点信息'),
  AdminSettingField('siteURL', '站点 URL', '站点信息'),
  AdminSettingField('tos_url', '服务条款地址', '站点信息'),
  AdminSettingField('privacy_policy_url', '隐私政策地址', '站点信息'),
  AdminSettingField('show_app_promotion', '显示应用推广', '站点信息',
      isBoolean: true),
  AdminSettingField('register_enabled', '开放注册', '用户会话', isBoolean: true),
  AdminSettingField('email_active', '启用邮件激活', '用户会话', isBoolean: true),
  AdminSettingField('authn_enabled', '启用通行密钥', '用户会话', isBoolean: true),
  AdminSettingField('expose_user_email', '公开用户邮箱', '用户会话',
      isBoolean: true),
  AdminSettingField('login_captcha', '登录验证码', '验证码', isBoolean: true),
  AdminSettingField('reg_captcha', '注册验证码', '验证码', isBoolean: true),
  AdminSettingField('forget_captcha', '找回密码验证码', '验证码', isBoolean: true),
  AdminSettingField('captcha_type', '验证码类型', '验证码'),
  AdminSettingField('captcha_turnstile_site_key', 'Turnstile Site Key', '验证码'),
];

class _SettingsView extends ConsumerStatefulWidget {
  const _SettingsView();

  @override
  ConsumerState<_SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends ConsumerState<_SettingsView> {
  Map<String, String> _values = const {};
  final Map<String, String> _dirty = {};
  final Map<String, TextEditingController> _controllers = {};
  Object? _error;
  bool _loading = true;
  bool _saving = false;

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

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final values = await ref.read(apiProvider).getAdminSettings(
          _settingFields.map((e) => e.key).toList());
      if (mounted) {
        _dirty.clear();
        for (final c in _controllers.values) {
          c.dispose();
        }
        _controllers.clear();
        for (final field in _settingFields) {
          if (!field.isBoolean) {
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

  bool _boolValue(String key) {
    final v = (_dirty[key] ?? _values[key] ?? '').toLowerCase();
    return v == 'true' || v == '1' || v == 'yes' || v == 'on';
  }

  void _setBool(String key, bool value) {
    setState(() => _dirty[key] = value ? 'true' : 'false');
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save() async {
    if (_saving || _dirty.isEmpty) return;
    setState(() => _saving = true);
    try {
      await ref.read(apiProvider).setAdminSettings(Map.of(_dirty));
      _dirty.clear();
      _toast(AppLocalizations.of(context).t('已保存'));
      await _load();
    } catch (e) {
      _toast(AppLocalizations.of(context)
          .t('保存失败：{error}', args: {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_loading && _values.isEmpty) {
      return _AdminPaper(
        title: l10n.t('参数设置'),
        child: _LoadingOrError(error: _error, onRetry: _load),
      );
    }
    final groups = <String>[];
    for (final f in _settingFields) {
      if (!groups.contains(f.group)) groups.add(f.group);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          _AdminPaper(
            title: l10n.t('提示'),
            child: _LoadingOrError(error: _error, onRetry: _load),
          ),
        for (final group in groups)
          _AdminPaper(
            title: group,
            child: Column(
              children: [
                for (final f
                    in _settingFields.where((e) => e.group == group)) ...[
                  if (f.isBoolean)
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(f.label, style: const TextStyle(fontSize: 13)),
                      value: _boolValue(f.key),
                      onChanged: (v) => _setBool(f.key, v),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: TextField(
                        controller: _controllers[f.key],
                        decoration: InputDecoration(
                          labelText: f.label,
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                        style: const TextStyle(fontSize: 13),
                        onChanged: (v) => _dirty[f.key] = v,
                      ),
                    ),
                ],
              ],
            ),
          ),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: _saving || _dirty.isEmpty ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save_outlined, size: 18),
            label: Text(l10n.t('保存')),
          ),
        ),
      ],
    );
  }
}
