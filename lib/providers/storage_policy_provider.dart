import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/file_item.dart';
import 'api_provider.dart';
import 'auth_provider.dart';

/// 服务端存储策略（官方 `POST /admin/policy` 的 policies[]）。
class AdminPolicy {
  final String id;
  final String name;

  const AdminPolicy({required this.id, required this.name});

  factory AdminPolicy.fromJson(Map<String, dynamic> json) => AdminPolicy(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? ''}',
      );
}

/// 仅管理员才拉取策略列表；普通用户返回空，侧边栏滑块与筛选分组都不显示。
final adminPoliciesProvider = FutureProvider<List<AdminPolicy>>((ref) async {
  final isAdmin = ref.watch(authProvider).user?.isAdmin ?? false;
  if (!isAdmin) return const <AdminPolicy>[];
  try {
    final res = await ref.read(apiProvider).adminList(
          'policy',
          rowsKey: 'policies',
          page: 1,
          pageSize: 100,
          orderBy: 'id',
          orderDirection: 'asc',
        );
    return res.rows
        .map(AdminPolicy.fromJson)
        .where((p) => p.id.isNotEmpty)
        .toList();
  } catch (_) {
    // 接口失败时不影响侧边栏与排序菜单原有内容。
    return const <AdminPolicy>[];
  }
});

/// 「按存储策略筛选」的数据源：官方后台文件列表的
/// `conditions.file_policy`（见官方 pages/FileSetting.tsx）。
final policyFilesProvider =
    FutureProvider.family<List<FileItem>, String>((ref, policyId) async {
  if (policyId.isEmpty) return const <FileItem>[];
  final res = await ref.read(apiProvider).adminList(
        'file',
        rowsKey: 'files',
        page: 1,
        pageSize: 500,
        conditions: {'file_policy': policyId},
      );
  return res.rows.map((row) {
    final id = '${row['id'] ?? ''}';
    final name = '${row['name'] ?? ''}';
    final type = (row['type'] as num?)?.toInt() ?? 0;
    return FileItem(
      type: type,
      id: id,
      name: name,
      // 后台实体没有前端 path，用 hash id 构造一个稳定的唯一 path。
      path: 'cloudreve://admin-policy/$policyId/$id/$name',
      createdAt: DateTime.tryParse('${row['created_at'] ?? ''}'),
      updatedAt: DateTime.tryParse('${row['updated_at'] ?? ''}'),
      size: (row['size'] as num?)?.toInt() ?? 0,
      owned: true,
    );
  }).toList();
});
