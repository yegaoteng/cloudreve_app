import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/fixed_site.dart';
import '../models/site.dart';

/// 固定站点列表：本应用只连接 [fixedSite]，不再持久化或管理多个站点。
final sitesProvider = NotifierProvider<SitesNotifier, List<Site>>(
  SitesNotifier.new,
);

class SitesNotifier extends Notifier<List<Site>> {
  @override
  List<Site> build() => const [fixedSite];

  /// 保留接口以兼容历史调用，但单站点模式下不做任何修改。
  Future<void> addSite(Site site) async {}

  Future<void> updateSite(Site site) => addSite(site);

  Future<void> removeSite(String id) async {}

  Future<void> removeInvalidSites() async {}
}
