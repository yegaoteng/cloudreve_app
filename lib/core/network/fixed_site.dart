import '../../models/site.dart';

/// 本应用唯一使用的站点地址。
///
/// 站点列表、添加/编辑站点、站点切换等功能已移除，所有请求都指向这里。
/// 修改站点时只需改这一个常量。
const String fixedSiteUrl = 'https://pan.ffurry.cc.cd';

/// 固定站点对象。id 保持稳定，保证已保存的登录令牌不会失效。
const Site fixedSite = Site(
  id: 'pan_ffurry_cc_cd',
  name: '新帆 · 云盘',
  baseUrl: fixedSiteUrl,
);

/// 可选：手动指定 Cloudflare Turnstile Site Key。
///
/// 正常情况下由站点配置的 `turnstile_site_id` 自动下发；只有当配置接口
/// 拿不到、但站点确实启用了 Turnstile 时，才需要把 Site Key 填在这里。
const String fixedTurnstileSiteKey = '';

/// Site Key 属于 Cloudflare 中国网络时改为 true（使用国内挑战脚本）。
const bool fixedTurnstileChinaNetwork = false;
