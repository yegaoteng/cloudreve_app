/// Cloudreve v4 管理面板数据结构（字段对照官方前端 src/api/dashboard.ts）。

class AdminVersion {
  final String version;
  final bool pro;
  final String commit;

  const AdminVersion({
    this.version = '',
    this.pro = false,
    this.commit = '',
  });

  factory AdminVersion.fromJson(Map<String, dynamic>? json) => AdminVersion(
        version: json?['version'] as String? ?? '',
        pro: json?['pro'] as bool? ?? false,
        commit: json?['commit'] as String? ?? '',
      );
}

class MetricsSummary {
  final List<String> dates;
  final List<int> files;
  final List<int> users;
  final List<int> shares;
  final int fileTotal;
  final int userTotal;
  final int shareTotal;
  final int entitiesTotal;
  final String generatedAt;

  const MetricsSummary({
    this.dates = const [],
    this.files = const [],
    this.users = const [],
    this.shares = const [],
    this.fileTotal = 0,
    this.userTotal = 0,
    this.shareTotal = 0,
    this.entitiesTotal = 0,
    this.generatedAt = '',
  });

  static List<int> _ints(dynamic value) => value is List
      ? value.map((e) => (e as num?)?.toInt() ?? 0).toList()
      : const <int>[];

  factory MetricsSummary.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const MetricsSummary();
    return MetricsSummary(
      dates: json['dates'] is List
          ? (json['dates'] as List).map((e) => '$e').toList()
          : const [],
      files: _ints(json['files']),
      users: _ints(json['users']),
      shares: _ints(json['shares']),
      fileTotal: (json['file_total'] as num?)?.toInt() ?? 0,
      userTotal: (json['user_total'] as num?)?.toInt() ?? 0,
      shareTotal: (json['share_total'] as num?)?.toInt() ?? 0,
      entitiesTotal: (json['entities_total'] as num?)?.toInt() ?? 0,
      generatedAt: json['generated_at'] as String? ?? '',
    );
  }
}

class AdminSummary {
  final MetricsSummary? metricsSummary;
  final List<String> siteUrls;
  final AdminVersion version;

  const AdminSummary({
    this.metricsSummary,
    this.siteUrls = const [],
    this.version = const AdminVersion(),
  });

  factory AdminSummary.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const AdminSummary();
    final metrics = json['metrics_summary'];
    return AdminSummary(
      metricsSummary: metrics is Map
          ? MetricsSummary.fromJson(metrics.cast<String, dynamic>())
          : null,
      siteUrls: json['site_urls'] is List
          ? (json['site_urls'] as List).map((e) => '$e').toList()
          : const [],
      version: AdminVersion.fromJson(
          json['version'] is Map ? json['version'] as Map<String, dynamic> : null),
    );
  }
}

class AdminPagination {
  final int page;
  final int pageSize;
  final int? totalItems;
  final String? nextToken;
  final bool isCursor;

  const AdminPagination({
    this.page = 1,
    this.pageSize = 20,
    this.totalItems,
    this.nextToken,
    this.isCursor = false,
  });

  bool hasNext(int rowCount) {
    if (isCursor) return nextToken != null && nextToken!.isNotEmpty;
    final total = totalItems;
    if (total != null) return page * pageSize < total;
    return rowCount >= pageSize;
  }

  factory AdminPagination.fromJson(Map<String, dynamic>? json) =>
      AdminPagination(
        page: (json?['page'] as num?)?.toInt() ?? 1,
        pageSize: (json?['page_size'] as num?)?.toInt() ?? 20,
        totalItems: (json?['total_items'] as num?)?.toInt(),
        nextToken: json?['next_token'] as String?,
        isCursor: json?['is_cursor'] as bool? ?? false,
      );
}

/// 管理面板列表接口的通用结果（各分区只是行字段名不同）。
class AdminListResult {
  final List<Map<String, dynamic>> rows;
  final AdminPagination pagination;

  const AdminListResult({this.rows = const [], this.pagination = const AdminPagination()});

  factory AdminListResult.fromJson(Map<String, dynamic>? json, String rowsKey) {
    if (json == null) return const AdminListResult();
    final raw = json[rowsKey];
    final rows = raw is List
        ? raw
            .whereType<Map>()
            .map((e) => e.cast<String, dynamic>())
            .toList()
        : <Map<String, dynamic>>[];
    final pagination = json['pagination'];
    return AdminListResult(
      rows: rows,
      pagination: AdminPagination.fromJson(
          pagination is Map ? pagination.cast<String, dynamic>() : null),
    );
  }
}

class QueueMetric {
  final String name;
  final int busyWorkers;
  final int successTasks;
  final int failureTasks;
  final int submittedTasks;
  final int suspendingTasks;

  const QueueMetric({
    this.name = '',
    this.busyWorkers = 0,
    this.successTasks = 0,
    this.failureTasks = 0,
    this.submittedTasks = 0,
    this.suspendingTasks = 0,
  });

  factory QueueMetric.fromJson(Map<String, dynamic> json) => QueueMetric(
        name: json['name'] as String? ?? '',
        busyWorkers: (json['busy_workers'] as num?)?.toInt() ?? 0,
        successTasks: (json['success_tasks'] as num?)?.toInt() ?? 0,
        failureTasks: (json['failure_tasks'] as num?)?.toInt() ?? 0,
        submittedTasks: (json['submitted_tasks'] as num?)?.toInt() ?? 0,
        suspendingTasks: (json['suspending_tasks'] as num?)?.toInt() ?? 0,
      );
}

/// 参数设置控件的类型（对齐官方各 Settings 子组件的输入方式）。
enum AdminSettingKind { boolean, number, select, text }

/// 参数设置里一项可编辑的配置。
class AdminSettingField {
  final String key;
  final String label;

  /// 所属 tab（官方 SettingsPageTab）。
  final String group;
  final AdminSettingKind kind;
  final List<String> options;

  /// 官方 NoMarginHelperText 的说明文字。
  final String helper;

  /// 官方多行文本框（自定义 HTML / 模板 / JSON 配置）。
  final bool multiline;

  const AdminSettingField(
    this.key,
    this.label,
    this.group, {
    this.kind = AdminSettingKind.text,
    this.options = const [],
    this.helper = '',
    this.multiline = false,
  });

  bool get isBoolean => kind == AdminSettingKind.boolean;
}
