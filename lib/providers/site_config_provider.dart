import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/site_config.dart';
import 'api_provider.dart';

/// 固定站点的基础配置（标题 + 主题色 + 验证码类型等）。
final siteConfigProvider = FutureProvider<SiteConfig>((ref) async {
  final api = ref.watch(apiProvider);
  return api.getSiteConfig();
});

/// 固定站点登录页配置（验证码开关等）。
final loginConfigProvider = FutureProvider<LoginConfig>((ref) async {
  final api = ref.watch(apiProvider);
  return api.getLoginConfig();
});
