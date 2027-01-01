import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/file_item.dart';
import 'api_provider.dart';
import 'auth_provider.dart';

/// 服务端存储策略（官方 `POST /admin/policy` 的 policies[]）。
///
/// [id] 是后台实体的数字主键（`StoragePolicy extends CommonMixin`），用于
/// 后台文件列表的 `conditions.file_policy` 筛选；
/// [hashId] 是 `StoragePolicy.hash_id`，即 `/file/upload` 的
/// `UploadSessionRequest.policy_id` 所要求的 hash id（形如 `kKh9`）。
/// 二者不能混用：把数字主键当 policy_id 提交，后端会返回
/// "unknown policy id"。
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

  AdminPolicy copyWith({String? hashId}) => AdminPolicy(
        id: id,
        name: name,
        hashId: hashId ?? this.hashId,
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
    var policies = res.rows
        .map(AdminPolicy.fromJson)
        .where((p) => p.id.isNotEmpty)
        .toList();
    // 部分服务端在列表里不带 hash_id，逐个从详情接口补齐；
    // 拿不到 hash_id 的策略不展示，避免切换后上传必然失败。
    final api = ref.read(apiProvider);
    policies = await Future.wait(policies.map((p) async {
      if (p.hashId.isNotEmpty) return p;
      try {
        final detail = await api.adminGetDetail('policy', p.id);
        final entity = detail['policy'] is Map
            ? (detail['policy'] as Map).cast<String, dynamic>()
            : detail;
        final hash = '${entity['hash_id'] ?? ''}';
        return p.copyWith(hashId: hash);
      } catch (_) {
        return p;
      }
    }));
    return policies.where((p) => p.hashId.isNotEmpty).toList();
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
