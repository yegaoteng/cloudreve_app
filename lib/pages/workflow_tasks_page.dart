import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_events.dart';
import '../core/theme/app_colors.dart';
import '../providers/api_provider.dart';
import '../widgets/file/file_icon.dart';

/// 服务端工作流任务（离线下载）列表与详细进度。
///
/// 对齐官方 `GET /workflow`、`GET /workflow/progress/{id}` 与
/// TaskResponse.summary.props.download 的字段：状态、阶段、总量、已下载、
/// 上/下行速度、文件清单、节点、重试次数与错误历史。
class WorkflowTasksPage extends ConsumerStatefulWidget {
  const WorkflowTasksPage({super.key});

  @override
  ConsumerState<WorkflowTasksPage> createState() => _WorkflowTasksPageState();
}

class _WorkflowTasksPageState extends ConsumerState<WorkflowTasksPage> {
  static const List<String> _categories = [
    'downloading',
    'downloaded',
    'general',
  ];

  int _categoryIndex = 0;
  List<Map<String, dynamic>> _tasks = [];
  Map<String, dynamic> _progress = {};
  String? _selectedId;
  bool _loading = true;
  String? _error;
  Timer? _timer;

  /// 已通知过完成的任务，避免轮询每 2 秒重复刷新目录。
  Set<String> _completedTasks = {};

  @override
  void initState() {
    super.initState();
    _load();
    // 进行中的任务每 2 秒刷新进度。
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!_loading) _load(silent: true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final api = ref.read(apiProvider);
      final data = await api.listTasks(category: _categories[_categoryIndex]);
      final list = (data['tasks'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();
      Map<String, dynamic> progress = _progress;
      final id = _selectedId;
      if (id != null) {
        try {
          progress = await api.getTaskProgress(id);
        } catch (_) {
          progress = const {};
        }
      }
      if (!mounted) return;
      // 服务端离线下载完成后文件才落盘，通知主页重新拉取目录。
      final finished = list
          .where((t) => '${t['status'] ?? ''}' == 'completed')
          .map((t) => '${t['id'] ?? ''}')
          .toSet();
      final fresh = finished.difference(_completedTasks);
      _completedTasks = finished;
      if (fresh.isNotEmpty) {
        AppEventBus.emit(AppEventBus.filesChanged);
      }
      setState(() {
        _tasks = list;
        _progress = progress;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _openDetail(Map<String, dynamic> task) async {
    final id = '${task['id'] ?? ''}';
    setState(() {
      _selectedId = id;
      _progress = {};
    });
    try {
      final p = await ref.read(apiProvider).getTaskProgress(id);
      if (mounted) setState(() => _progress = p);
    } catch (_) {}
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _TaskDetailSheet(
        task: task,
        progress: _progress,
        onCancel: () async {
          try {
            await ref.read(apiProvider).cancelDownloadTask(id);
            Navigator.of(context).pop();
            _load();
          } catch (e) {
            _toast('$e');
          }
        },
      ),
    );
    if (mounted) setState(() => _selectedId = null);
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l10nLabel = _categories[_categoryIndex];
    return Scaffold(
      backgroundColor: context.appColors.contentBg,
      appBar: AppBar(
        backgroundColor: context.appColors.headerBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: context.appColors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text('离线下载任务',
            style: TextStyle(color: context.appColors.textPrimary)),
        actions: [
          IconButton(
            tooltip: '刷新',
            icon: Icon(Icons.refresh, color: context.appColors.textPrimary),
            onPressed: () => _load(),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                for (var i = 0; i < _categories.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: _CategoryChip(
                      label: _categoryName(_categories[i]),
                      selected: i == _categoryIndex,
                      onTap: () {
                        setState(() => _categoryIndex = i);
                        _load();
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      body: _loading && _tasks.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _tasks.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('加载失败：$_error'),
                      const SizedBox(height: 8),
                      OutlinedButton(
                          onPressed: () => _load(), child: const Text('重试')),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () => _load(),
                  child: _tasks.isEmpty
                      ? ListView(children: const [
                          SizedBox(height: 120),
                          Center(child: Text('暂无任务')),
                        ])
                      : ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: _tasks.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, i) => _TaskCard(
                            task: _tasks[i],
                            onTap: () => _openDetail(_tasks[i]),
                          ),
                        ),
                ),
    );
  }

  String _categoryName(String v) {
    switch (v) {
      case 'downloading':
        return '进行中';
      case 'downloaded':
        return '已完成';
      default:
        return '全部';
    }
  }
}

class _CategoryChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryChip(
      {required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      height: 36,
      decoration: BoxDecoration(
        color: selected ? scheme.primary : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Center(
            child: Text(label,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: selected ? scheme.onPrimary : scheme.onSurfaceVariant)),
          ),
        ),
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  final Map<String, dynamic> task;
  final VoidCallback onTap;

  const _TaskCard({required this.task, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final status = '${task['status'] ?? ''}';
    final props = _props(task);
    final dl = props['download'];
    final download = dl is Map ? dl.cast<String, dynamic>() : null;
    final name = '${download?['name'] ?? props['src_str'] ?? props['src'] ?? task['type'] ?? task['id'] ?? ''}';
    final total = _num(download?['total'] ?? props['total']);
    final done = _num(download?['downloaded']);
    final speed = _num(download?['download_speed']);
    final progress = total > 0 ? (done / total).clamp(0.0, 1.0) : 0.0;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 8),
                  _StatusChip(status: status),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${_statusName(status)}${props['phase'] != null ? ' · ${props['phase']}' : ''}'
                '${download?['state'] != null ? ' · ${download!['state']}' : ''}',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: total > 0 ? progress : null,
                  minHeight: 6,
                  backgroundColor: scheme.surfaceContainerHighest,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(total > 0
                      ? '${formatSize(done.toInt())} / ${formatSize(total.toInt())} · ${(progress * 100).toStringAsFixed(1)}%'
                      : '—'),
                  const Spacer(),
                  if (speed > 0) Text('${formatSize(speed.toInt())}/s'),
                ],
              ),
              const SizedBox(height: 4),
              Text('点击查看详细进度',
                  style: TextStyle(fontSize: 11, color: scheme.primary)),
            ],
          ),
        ),
      ),
    );
  }

  static Map<String, dynamic> _props(Map<String, dynamic> task) {
    final summary = task['summary'];
    if (summary is Map) {
      final p = summary['props'];
      if (p is Map) return p.cast<String, dynamic>();
    }
    return const {};
  }

  static double _num(dynamic v) =>
      v is num ? v.toDouble() : double.tryParse('$v') ?? 0;

  static String _statusName(String s) {
    switch (s) {
      case 'queued':
        return '排队中';
      case 'processing':
        return '处理中';
      case 'suspending':
        return '挂起';
      case 'error':
        return '失败';
      case 'canceled':
        return '已取消';
      case 'completed':
        return '已完成';
      default:
        return s.isEmpty ? '未知' : s;
    }
  }
}

class _StatusChip extends StatelessWidget {
  final String status;
  const _StatusChip({required this.status});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = status == 'completed'
        ? Colors.green
        : (status == 'error' || status == 'canceled'
            ? scheme.error
            : scheme.primary);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withAlpha(28),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(_TaskCard._statusName(status),
          style: TextStyle(fontSize: 10, color: color)),
    );
  }
}

/// 任务详情：阶段进度 + 下载状态 + 文件清单 + 错误历史。
class _TaskDetailSheet extends StatelessWidget {
  final Map<String, dynamic> task;
  final Map<String, dynamic> progress;
  final Future<void> Function() onCancel;

  const _TaskDetailSheet(
      {required this.task, required this.progress, required this.onCancel});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final props = _TaskCard._props(task);
    final dl = props['download'];
    final download = dl is Map ? dl.cast<String, dynamic>() : null;
    final files = download?['files'];
    final errorHistory = task['error_history'];
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) => Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.onSurfaceVariant.withAlpha(90),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text('任务详情',
                style: const TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            _kv('编号', '${task['id'] ?? ''}'),
            _kv('类型', '${task['type'] ?? ''}'),
            _kv('状态', _TaskCard._statusName('${task['status'] ?? ''}')),
            _kv('阶段', '${props['phase'] ?? '-'}'),
            _kv('节点', task['node'] is Map ? '${task['node']['name'] ?? '-'}' : '-'),
            if (task['retry_count'] != null)
              _kv('重试次数', '${task['retry_count']}'),
            if (task['duration'] != null) _kv('耗时', '${task['duration']}'),
            if (task['created_at'] != null)
              _kv('创建时间', '${task['created_at']}'),
            if (download != null) ...[
              const Divider(height: 24),
              Text('下载状态',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              _kv('名称', '${download['name'] ?? '-'}'),
              _kv('状态', '${download['state'] ?? '-'}'),
              _kv('总量', formatSize(_TaskCard._num(download['total']).toInt())),
              _kv('已下载',
                  formatSize(_TaskCard._num(download['downloaded']).toInt())),
              _kv('下载速度',
                  '${formatSize(_TaskCard._num(download['download_speed']).toInt())}/s'),
              _kv('上传速度',
                  '${formatSize(_TaskCard._num(download['upload_speed']).toInt())}/s'),
              if (download['num_pieces'] != null)
                _kv('分块数', '${download['num_pieces']}'),
            ],
            if (progress.isNotEmpty) ...[
              const Divider(height: 24),
              Text('阶段进度',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              for (final e in progress.entries)
                if (e.value is Map) ...[
                  _kv('${e.key}',
                      '${(e.value as Map)['current'] ?? 0} / ${(e.value as Map)['total'] ?? 0}'),
                  const SizedBox(height: 4),
                  LinearProgressIndicator(
                    value: () {
                      final total =
                          _TaskCard._num((e.value as Map)['total']);
                      final cur =
                          _TaskCard._num((e.value as Map)['current']);
                      return total > 0 ? (cur / total).clamp(0.0, 1.0) : 0.0;
                    }(),
                  ),
                  const SizedBox(height: 8),
                ],
            ],
            if (files is List && files.isNotEmpty) ...[
              const Divider(height: 24),
              Text('文件清单',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              for (final f in files.whereType<Map>())
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('${f['name'] ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12)),
                      ),
                      const SizedBox(width: 8),
                      Text(formatSize(_TaskCard._num(f['size']).toInt()),
                          style: const TextStyle(fontSize: 11)),
                      const SizedBox(width: 8),
                      Text('${(_TaskCard._num(f['progress']) * 100).toStringAsFixed(0)}%',
                          style: const TextStyle(fontSize: 11)),
                    ],
                  ),
                ),
            ],
            if (task['error'] != null || errorHistory is List) ...[
              const Divider(height: 24),
              Text('错误',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: scheme.error)),
              const SizedBox(height: 8),
              if (task['error'] != null)
                Text('${task['error']}',
                    style: TextStyle(fontSize: 12, color: scheme.error)),
              if (errorHistory is List)
                for (final e in errorHistory)
                  Text('$e',
                      style: TextStyle(fontSize: 11, color: scheme.error)),
            ],
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onCancel,
              icon: const Icon(Icons.cancel_outlined, size: 18),
              label: const Text('取消任务'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kv(String key, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
                width: 90,
                child: Text(key,
                    style: const TextStyle(fontSize: 12, color: Colors.grey))),
            Expanded(
                child: SelectableText(value,
                    style: const TextStyle(fontSize: 12))),
          ],
        ),
      );
}
