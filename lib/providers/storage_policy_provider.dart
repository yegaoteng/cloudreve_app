import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/file_item.dart';
import 'api_provider.dart';
import 'auth_provider.dart';

/// 服务端存储策略（官方 `POST /admin/policy` 的 policies[]）。
///
/// [id] 是后台实体的数字主键（`StoragePolicy extends CommonMixin`），用于
/// 后台文件列表的 `conditions.file_policy` 筛选，也是官方
/// `UserSetting.preferred_policy` 的值；列表若下发 `hash_id` 则一并保留。
/// 上传会话的 `policy_id` 一律取服务端 `GET /file` 的 `storage_policy.id`
/// （HashID，形如 `kKh9`），绝不把数字主键提交给 `/file/upload`。
class AdminPolicy {
  final String id;
  final String name;
  final String hashId;

  const AdminPolicy({required this.id, required this.name, required this.hashId});

  factory AdminPolicy.fromJson(Map<String, dynamic> json) => AdminPolicy(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? ''}',
        hashId: '${json['hash_id'] ?? ''}',
      );
}

/// 仅管理员才拉取策略列表；普通用户返回空，侧边栏滑块与筛选分组都不显示。
///
/// 一次列表请求拿全，不再逐条查详情补 hash_id：部分服务端详情接口不返回
/// 该字段，beta.26 曾因此把策略全部过滤掉，导致滑块和筛选分组整体消失。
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
      // 后台实体没有前端 path，用 id 构造一个稳定的唯一 path。
      path: 'cloudreve://admin-policy/$policyId/$id/$name',
      createdAt: DateTime.tryParse('${row['created_at'] ?? ''}'),
      updatedAt: DateTime.tryParse('${row['updated_at'] ?? ''}'),
      size: (row['size'] as num?)?.toInt() ?? 0,
      owned: true,
    );
  }).toList();
});
