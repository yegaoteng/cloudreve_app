import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/viewer.dart';
import 'api_provider.dart';

/// 固定站点的文件应用配置（打开方式选择、viewer 分发都依赖它）。
final explorerConfigProvider = FutureProvider<ExplorerConfig>((ref) async {
  final api = ref.watch(apiProvider);
  return api.getExplorerConfig();
});
