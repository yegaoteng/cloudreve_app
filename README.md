# Cloudreve App（新帆 · 云盘 定制版）

Cloudreve v4 的第三方客户端，界面与交互对齐 Web 端。本分支为单站点定制版：只连接 `https://pan.ffurry.cc.cd`，已移除添加 / 编辑 / 切换站点相关页面，并在登录页加入 Cloudflare Turnstile（Cloudflare 验证码）支持。

[下载最新版本](https://github.com/TimeRunis/cloudreve_app/releases/latest)（Android 6.0+）

## 演示
https://github.com/user-attachments/assets/276030b9-a942-46e3-9c81-ebfb45b70a8a

## 功能

### 站点与账号

- 固定连接 `https://pan.ffurry.cc.cd`，无需配置站点
- 邮箱密码登录，自动识别并完成登录验证码
- 支持 Cloudflare Turnstile 人机验证（站点开启时自动显示 widget，令牌随登录请求提交）
- 自动同步站点 logo、主题色和用户头像
- 管理员用户菜单显示「管理面板」：原版仪表盘风格（左侧导航 + 卡片式内容），包含面板首页、用户 / 用户组 / 存储策略 / 文件 / 文件 Blob / 分享 / 后台任务 / 节点 / OAuth 应用列表，以及参数设置（读取与保存）

### 文件管理

- 网格 / 列表布局，可开关缩略图、调整排序与分页大小
- 网格视图按屏幕宽度自适应 2 / 3 / 4 列
- 文件夹与文件分区展示，面包屑导航，关键词搜索
- 打开方式与官方一致：读取 `/site/config/explorer` 的 `file_viewers` 与 `default_viewer_mapping`，按扩展名列出可用文件应用（图片、视频、音乐、PDF、EPUB、Markdown/代码、Office、draw.io、Photopea、Excalidraw、压缩包、3D 模型等），内置 viewer 由官方前端页面承载，custom/WOPI 走实体直链或 viewer 会话
- 长按文件/文件夹弹出原版风格「详情 / 属性」面板：缩略图、EXIF/音乐/媒体流信息、自定义属性、基本信息、标签、文件 Blob 与完整 JSON 属性
- 多选、全选、反选，支持批量下载与删除
- 图片、视频、音乐、文档分类浏览
- 侧边栏目录树，实时显示存储空间用量
- 回收站：恢复文件、彻底删除

### 分享

- 创建分享：无密码 / 随机密码 / 自定义密码，可设置有效期、README 展示与视图设置
- 创建后直接复制链接，可选是否在链接中携带密码
- 「我的分享」列表：打开、复制链接、删除
- 「与我共享」：集中查看他人分享，支持密码访问
- 已分享内容显示角标；他人分享的快捷方式显示分享者头像，点击直接进入

### 上传与下载

- 全局下载队列：多任务同时下载、暂停 / 继续 / 重试、断点续传
- 锁屏或切换后台不中断，网络恢复后自动重试
- 通知栏实时进度，点击通知直达下载页
- 下载页按「下载中 / 已完成 / 失败」分类，显示总进度与图片 / 视频缩略图
- 下载线程数可调，重启应用后任务继续
- 下载完成可直接打开文件
- 上传队列：选择本地文件上传、暂停 / 取消、断点续传、通知栏进度

### 图片与视频

- 图片：全屏黑底浏览，左右滑动切换整个目录，一键保存到相册
- 视频：单击显隐控制层、双击暂停、左右滑动快进快退、左侧调亮度 / 右侧调音量，支持全屏、倍速与锁定控制层

### 外观与设置

- 跟随系统 / 亮色 / 暗色主题，配色取自站点主题色
- 简体中文与 English，可跟随系统
- 检查更新：从 GitHub Releases 获取版本，检查频率可调，新版本 APK 直接加入下载队列并安装
- 返回键逐级返回目录，根目录连按两次退出

## 定制说明

- 站点地址与名称：`lib/core/network/fixed_site.dart` 的 `fixedSiteUrl` / `fixedSite`，改这里即可换站点。
- Cloudflare 验证码：站点后台把登录验证码设为 Cloudflare Turnstile 后，App 从 `/api/v4/site/config/basic` 读取 `captcha_type` 与 `turnstile_site_id` 自动渲染 widget，验证得到的 token 作为 `ticket` 字段提交给 `/session/token`（与官方前端一致；普通图片验证码才是 `captcha` + `ticket`）。若配置接口无法下发 Site Key，可在 `fixed_site.dart` 里手动填写 `fixedTurnstileSiteKey`；国内网络 widget 把 `fixedTurnstileChinaNetwork` 改为 `true`。
- 依赖变动：新增 `webview_flutter: 4.8.0`（Flutter 3.24 / Dart 3.5 可用），首次构建前先执行 `flutter pub get` 重新生成 `pubspec.lock`。
- 若站点另外开启了 Cloudflare 全站 Managed Challenge / Zero Trust 访问策略，还需要在策略中放行客户端请求并同步 `cf_clearance` cookie，本定制未包含该部分。

## 构建与发布

`.github/workflows/build-android-apk.yml` 负责 Android 构建与发布：

- 推送到 `v4`（改动 `lib/`、`pubspec.yaml`、`android/` 或该 workflow 本身）、手动 `workflow_dispatch`、或发布 Release 时触发。
- 用 Flutter 3.24.5 + JDK 17 执行 `flutter pub get` / `flutter build apk --release`，产物按 `cloudreve-<版本>.apk` 命名并附 `.sha256`，同时上传为 Actions artifact。
- push / 手动运行时自动创建或更新 `v<版本>` Release 并上传 APK；手工发布 Release 时则把 APK 追加到该 Release。
- 正式签名可选：在仓库 Secrets 配置 `ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`，未配置时回退 debug 签名。
- 应用内「检查更新」已指向 `yegaoteng/cloudreve_app` 的 Releases。

## 管理面板说明

- 入口判定与官方前端一致：`group.permission` 是 base64 编码的 boolset，第 0 位 `is_admin` 为 1 时，右上角用户菜单出现「管理面板」。
- 接口路径、字段与分组名称对照官方前端 `src/api/api.ts`、`src/api/dashboard.ts`、`public/locales/zh-CN/dashboard.json` 与后端 `routers/router.go` 的 `admin` 路由组，均走 `/api/v4/admin/...` 并携带登录 JWT。
- 网格文件卡片沿用原版 Web 交互：单击选中、双击打开预览。双击窗口放宽到 450ms，且首次单击会等双击判定结束再选中，避免第一次点击立刻进入多选态导致双击失效。
- 参数设置按官方 `Settings.tsx` 全部分组（站点信息、用户会话、验证码、文件系统、媒体处理、邮件、外观、事件、服务器、队列）开放 175 个 key，按开关 / 数字 / 下拉 / 文本控件编辑，只以 `PATCH /admin/settings` 提交改动项；面板首页趋势图带 1.5s 描线动画；列表行点开可查看该条目的全部属性。
- 官方前端支持 `?path=&viewer=&open=&size=&user_hint=` 直接进入 viewer，登录态存于 localStorage 的 `cloudreve_session`；App 在 WebView 里注入会话后跳转到该地址，因此原版能打开的文件类型这里都能打开。

## 原生交互与签名

- **正式签名**：本地生成 RSA 2048 发布密钥（别名 `cloudreve`，有效期约 100 年），通过仓库 Actions Secrets 配置给 CI，Release APK 使用正式签名而非 debug 签名；覆盖安装旧 debug 包需先卸载。
- **列表视图缩略图**：列表行左侧按视图设置显示缩略图，点击仍为选择。
- **单击选中 / 双击预览**：网格卡片与列表行统一为点一下选中、点两下打开预览；双击会清掉第一次点击产生的选中态。
- **长按选项菜单**：长按文件/文件夹弹出与官方右键菜单（ContextMenu.tsx）一致的 5 组选项——打开/打开方式/进入/下载/解压/上传、新建/分享/重命名/复制/获取源链接、标签/整理/更多操作（级联子菜单）、打开父目录/查看详情、刷新/删除；「查看详情」才进入属性面板。
- **顶部音乐播放器控制台**：音乐文件不再打开网页，改为官方 MusicPlayer 风格的顶部控制台（封面、曲目/艺术家/专辑、进度、循环模式、上一首/播放暂停/下一首、播放列表、音量与倍速），播放列表为同目录同类文件，音源取 `POST /file/url` 实体直链。
- **管理面板可编辑全部属性**：列表行点开进入原生编辑页（字段来自 `GET /admin/{path}/{id}`，全部属性可改并 `PUT` 回写）；支持「新增」的分区（用户、用户组、存储策略、文件、节点、OAuth 应用）给出与原版编辑表单一致的字段模板，其中存储策略包含 BasicInfo / StorageAndUpload / Download / Thumbnails / MediaMetadata / Encryption 对应的完整 `settings`。

## beta.10 交互与设置

- **管理面板全中文**：设置项、编辑页字段、列表行属性名、下拉候选值统一走中文标签映射，界面不再出现英文 key。
- **切换源设置**：设置中心 →「连接源」，可在原版源 `https://pan.ffurry.cc.cd` 与腾讯 CDN 源 `https://pancdn.ffurry.cc.cd` 之间切换；滑块按图 1 的 `translateX(0) → translateX(100%)` 效果（黑色胶囊 `AnimatedSlide` + 白色选中块）左右移动。站点 id 不变，登录状态保留。
- **音乐控制台**：双击音乐先弹出控制台，播放按钮显示转圈，加载完成后再播放；连接失败自动重试 3 次；弹出幂等不叠加；顶部图标仅在存在播放会话时显示（播放/暂停都在）。
- **加载百分比**：图片查看器用真实下载进度、视频播放器用初始化进度，中间显示圆环百分比。
- **视图切换动画**：网格/列表切换有缩放淡入过渡，条目错峰自动排列。
- **最高刷新率**：Android 端在 onCreate / onResume 把窗口 `preferredDisplayModeId` 设为当前分辨率下设备支持的最高刷新率模式。
- **右键「复制直链」**：长按菜单新增"复制直链"，直接把源链接写入剪贴板。

## beta.11 加载态修正

- 视频加载改为「一直转的圈 + 中间百分比文字」，图片保留带进度的圆弧。
- 音乐：只要已缓冲开头一部分（`bufferedPosition > 0`）、播放器进入 `ready` 或开始播放，加载转圈立即停止并显示播放/暂停按钮，不再等整首或 `play()` 返回。

## beta.12 服务端离线下载、直链与布局

- **新建离线下载**：右上角「+」新增入口，弹窗里一行一个 URL / 磁力链，提交官方 `POST /workflow/download`，目标目录为当前文件夹 URI。
- **布局读取服务端用户数据**：目录列表响应里的 `view`（官方 ExplorerView：`view` / `thumbnail` / `page_size`）会应用到「我的文件」布局；本地切换视图、缩略图、分页、排序时通过 `PATCH /file/view` 同步回服务端。
- **永久直链**：复制直链 / 获取源链接改用官方 `PUT /file/source`，得到 `/f/{id}/{name}` 形式的永久直链，不再是带 `sign` 的临时内容地址。
- **后台容量简便配置**：用户 / 用户组的容量字段按 MB / GB / TB 填写，保存时自动换算回字节；单位切换会保持实际容量不变。
- **缩略图缓存**：专用 CacheManager（180 天、2000 个对象），缩略图直链过期前复用磁盘缓存。
- **更新代理**：检查更新（GitHub API / Atom）经 `https://gh-proxy.com/`，安装包下载经 `https://v4.gh-proxy.com/`。
- 设置中心移除「关于」分区。
- 图片预览单击进入沉浸式全屏（隐藏状态栏与控件，再点退出），双指缩放沿用 InteractiveViewer。
- 应用与启动图标更换为圆形浅色云盘图标（官方 Cloudreve logo 加浅色圆底）。注：用户指定的 1yunpan 图标地址在构建环境不可下载，故以同风格官方 logo 合成；把 PNG 放进 `assets/icon/cloudreve_1024.png` 即可替换。

## beta.13 图标

- 应用图标与全套 Android 启动图标替换为用户提供的「云盘logo_圆形_浅色.png」（1800×1800 原图缩放），圆形分区底、深蓝云链图案与「yun」字样完整保留。
- 自适应图标前景按安全区缩至 64%，背景调整为协调的近白浅色 `#F2F6FB`。

## beta.14 任务进度、液态玻璃 UI 与缓存

- **离线下载任务进度**：「+」新增「离线下载任务」，创建完成后自动进入任务页。任务页对齐官方 `GET /workflow`（进行中/已完成/全部）与 `GET /workflow/progress/{id}`，展示阶段进度、下载状态（总量/已下载/上下行速度/文件清单）、节点、重试次数与错误历史，2 秒轮询，可取消任务。
- **后台按网页端布局**：设置页改为官方 ResponsiveTabs 下划线标签（基本设置/用户会话/验证码/媒体处理/文件系统/邮件/任务队列/外观/事件推送/服务器），每 tab 只读取与提交该组 keys；字段按开关/枚举/数值/文本切成官方 BorderedCard 卡片；有改动时底部浮出保存/还原条（官方 SavingFloat）。
- **直链修复**：官方 `PUT /file/source` 返回 `{file_url, link}`，永久直链是 `link` 而非 `url`（之前读错导致「获取直链失败」「获取源链接失败」）。「获取源链接」改为官方风格直链对话框，「复制直链」直接复制永久直链。
- **缓存**：图片内存 LRU 之外新增 512MB 磁盘缓存（命中直接完成、下载后落盘）；歌曲播放优先读本地缓存、首次播放后台缓存整曲；缩略图继续用 180 天专用 CacheManager。
- **长按菜单**：未接通的动作在右侧显示「未实现」标识。
- **液态玻璃 UI**：新增 `lib/widgets/liquid_glass/`（BackdropFilter 实时模糊 + 白 tint + SDF 风格边缘折射环与 RGB 色散 + 果冻按压 scale(1.05,0.93) + `springEase` 500ms 回弹 + 体积光核 + 光源距离线性衰减照亮）。设置中心新增「个性化」，可随时切换原版 / 液态玻璃。
- **滑块**：文字固定不动只变颜色，滑块改为纯色胶囊（顶部高光 / 底部内阴影 / 外阴影层次感）；液态玻璃模式下换成玻璃表面。
- **顶栏形变过渡**：选中文件时工具组与多选组在 Stack 中交融，圆角/缩放/位移/透明度同步形变，共享胶囊底板用 AnimatedContainer 过渡合成。

## beta.15 通透磨砂材质

- **修复椭圆/蓝色**：液态玻璃按钮此前用主题色做 tint，且弹簧初值让常态被压成 0.95/1.07 椭圆；现在常态 1:1 正圆，tint 改为极淡白（不带任何主题色），顶栏按钮与滑块都是透明玻璃。
- **滑块透明**：原版与液态玻璃模式的滑块都改为不带颜色的透明磨砂胶囊（顶部高光 + 底部内阴影 + 外阴影层次），文字固定不动只变颜色。
- **整体磨砂透光**：液态玻璃模式下主页铺柔和渐变底，工具栏、文件卡片/文件夹卡片/列表行、设置卡片、全部弹出菜单与视图面板、长按菜单、开关轨道统一为通透磨砂材质（实时模糊 + 淡白 tint + 边缘高光）；开关改为磨砂轨道 + 果冻滑块。

## beta.16 存储策略切换、个人设置与网页端后台布局

- **服务端版本**：配套服务端为官方原版 Cloudreve（`cloudreve/cloudreve`），管理面板概览版本卡只显示版本号与 commit。
- **切换存储策略**：右上角「⋯」菜单新增入口，列出服务端存储策略（官方 `POST /admin/policy`），选择后新建上传会话带上官方 `UploadSessionRequest.policy_id`；可随时切回「跟随目录默认」，无法拉取列表时可手动填策略 ID。
- **个人设置**：用户菜单新增入口，按官方 `Setting.tsx` 三个 tab 布局——个人资料（头像/邮箱/昵称/UID/注册时间/用户组/个人主页分享可见范围）、偏好设置（语言/时区/深色模式/主题色/版本保留/同步视图/目录树/文件夹单击动作）、安全（修改密码/两步验证/通行密钥/已授权应用）。读写走官方 `GET/PATCH /user/setting`。
- **后台设置按网页端布局**：不再按控件类型切卡片，改为对照官方各 SettingSection 的分区标题与字段顺序（基本信息/品牌标识/条款与政策/应用推广、账户管理/头像、验证码/验证码提供商/图形验证码、缩略图基础/生成器/媒体元数据、SMTP/邮件模板、主题选项/自定义、服务器等），未直接渲染的 key 归入「其他参数」，全部属性仍可编辑。

## beta.17 头像修复、后台网页端对齐与圆形扩散换肤

- **头像**：个人设置页此前用昵称 UTF-16 首单元做占位，emoji 昵称会显示成 ◆?，且完全没有加载图片。现在头像统一走官方 `GET /user/avatar/{id}`，复用主 Dio 的鉴权与 TLS 策略取字节，失败回退昵称首字（按 rune 取完整字符）；新增官方「编辑」菜单：上传图片 / 使用 Gravatar（`PUT /user/setting/avatar`），更新后带头像版本号强制刷新。
- **管理面板对齐网页端**：编辑页按官方 `GroupForm` / `UserForm` / `EditStoragePolicy` / `EditNode` / `EditOAuthClient` 的分区顺序拆卡片，字段用官方 zh-CN 语言包文案，嵌套 settings/edges/props 展开成可编辑项并在保存时重新组装；用户编辑补上「校准存储空间 / 打开用户文件 / 移除头像 / 关闭二步验证」。列表加入官方表头、过滤、官方「新建 / 新建节点 / 添加存储策略 / 新建 OAuth 应用 / 导入」按钮文案，行内文字改为官方列名。参数设置补齐文件系统、队列、事件、增值服务分区，标签改为官方 nav 文案。
- **圆形扩散换肤**：深浅色切换改为点击按钮后先截旧主题图、换主题、再让新主题以圆形裁剪从按钮中心长大到最远屏幕角；换回去时旧主题的圆收回按钮。600ms、`cubic-bezier(0.4, 0, 0.2, 1)`；只作用于传入的内容区域，弹窗与提示条不受影响；减少动态、截图或动画失败时直接切主题，且始终清掉覆盖层，内容保持可见。

## beta.18 管理面板 WebView 化、加号同款策略弹窗、背景图设置、省流更新

- **管理面板改网页 WebView**：入口改为 `/admin/home`，沿用 WebFileViewer 的同源会话注入（写 `cloudreve_session` 后跳转），分区、文案、表单、配置项全部由官方前端渲染，移除原生管理面板代码。
- **切换存储策略**：不再用居中对话框，改为与右上角「+」菜单同款的 `AppPopup` / `PopupItem` 悬浮窗，锚在加号按钮下方；策略行带选中勾，支持刷新与手动输入策略 ID。
- **背景图设置**：设置 → 个性化 新增「背景图片」，可选本地图片（复制到应用私有目录持久化），实时调整暗化（0～80%）与模糊（0～20 sigma），可关闭或清除；底层此前已有 provider 与全局背景层，补齐设置入口。
- **省流更新**：发布流程对比上一版 Release 的 APK 生成 BSDIFF40 差分包与 `cloudreve-<版本>.delta.json` 元信息（差分包 ≥ 完整包 70% 时不发布）；新旧 APK 完全一致时跳过资产覆盖上传。App 端检查到新版本后优先取差分包，用当前已安装的 APK（平台通道取 `sourceDir`）合成完整包，全流程校验旧包 / 差分包 / 合成结果的 SHA256，任一步不符即回退全量下载；更新弹窗展示省流比例与进度。

## beta.19 回到原版 Cloudreve 行为

- 移除「切换存储策略」入口与弹窗，以及上传会话的 `policy_id` 注入、本地策略偏好存取与后台策略列表接口；上传恢复为原版按目录默认策略建会话。
- 移除省流增量更新（差分包生成步骤、客户端合成器与进度弹窗），更新恢复为原版「加入下载队列下载完整安装包」。
- 管理面板去掉原生标题栏与刷新按钮，整屏由站点官方 `/admin/home` 前端绘制，UI、颜色、布局与浏览器打开原版后台一致，且不受 App 自定义背景图影响；返回使用系统返回键。
- 背景图设置保留，默认暗化改为 0%（新装及未调整过滑块时生效）。

## beta.20 服务端回原版、管理面板原生 1:1、恢复省流更新

- **服务端原版**：去除定制分支服务端（`ghcr.io/sfr97/cloudreve-new`）相关标注与文档，配套服务端按官方原版 Cloudreve 对齐；App 内不再有切换存储策略等新服务端专属功能。
- **管理面板改回原生 1:1**：不再用 WebView 加载网页后台（避免加载白屏卡顿），恢复原生绘制的官方后台界面——左侧分组导航、下划线标签栏、卡片分区、官方字段文案与颜色全部按官方前端 1:1 呈现；参数设置标签顺序与官方 `Settings.tsx` 一致，「文件系统」按官方 `/admin/filesystem` 拆为独立分区；版本卡去掉定制镜像行。
- **省流更新恢复**：差分包生成（CI 对比上一版 APK）、客户端 BSDIFF40 合成、三重 SHA256 校验与省流进度弹窗全部恢复，任一步不符仍回退全量下载。
- 背景图默认暗化维持 0%。

## beta.21 后台表单重写、头像裁剪、圆形换肤与省流修复

- **后台编辑页完全重写**：按官方 `UserForm` / `GroupForm` / `EditStoragePolicy` / `EditNode` / `EditOAuthClient` 的分区与字段清单重新实现，只显示网页端真正渲染且可提交的属性（中文标签、开关/下拉/数值/容量单位控件），只读信息按官方 SettingForm 展示；彻底移除「其他属性」里英文 key 与 JSON 文本框，保存时只组装官方 upsert 结构。
- **头像裁剪**：个人设置上传头像时先弹官方同款「裁剪头像」（拖动 + 双指缩放 + 白色虚线圆形裁剪框 + 四角标记），确定后导出 512px 圆形 PNG 再上传。
- **刷新重新取头像**：个人设置右上角刷新按钮现在同时让头像版本号自增，强制重新获取头像。
- **圆形扩散换肤**：侧边栏「主题」快捷切换此前绕过动画直接换肤，现改为先收起侧边栏、以按钮中心为圆心走 600ms / cubic-bezier(0.4,0,0.2,1) 的圆形扩散或收回（减少动态时直接切换）。
- **文件边框与滚动透明**：液态玻璃模式下文件边框统一为纯白；滚动列表内每个文件行的实时背景模糊改为稳定半透明白底（BackdropFilter 随列表滚动重新合成 layer 会采样不到背景导致整行只剩边框）。
- **省流更新修复**：差分包元信息与差分包下载都增加 gh-proxy.com / v4.gh-proxy.com / 直连多源回退，任一代理不通不再直接退化全量；旧版 App 内没有省流代码时本次仍走全量，装上本版后下一版才生效。

## beta.22 后台按官方源码完全重写

- **后台编辑页完全重写**：用户组表单 1:1 复刻官方 `GroupForm.tsx` 的 5 个分区（基本信息 / 分享 / 默认固定分享 / 文件管理 / 上传和下载），字段顺序、中文标题、每项说明文字、Pro 标记、折叠依赖（WebDAV 代理、压缩大小、离线下载参数、直链子项）全部对齐；权限开关落在官方 `GroupPermission` 的 base64 Boolset 位上（含「重用已有直链」取反语义），保存按官方 `GroupSettingWrapper` 提交完整实体。
- **其它实体表单重写**：用户 / 存储策略 / 节点 / OAuth 应用 / 文件按官方 `UserForm`、`EditStoragePolicy`、`EditNode`、`EditOAuthClient` 的可编辑项与只读项重建，中文标签取自官方语言包。
- **全部设置项重写**：新增由官方 `Settings.tsx` 的 SettingsWrapper keys、`settings_sections/*` 组件与 `zh-CN/dashboard.json` 生成的 175 项配置表；每项显示官方中文标题 + 官方说明文字，控件类型（开关 / 下拉 / 数字 / 长文本）与官方一致，下拉候选值用官方文案，分区标题改为官方叫法（图标 / 注册与登录 / 验证码的形式 / 缩略图 / 媒体信息提取 / 发信 / 服务器设置 等）。

## beta.23 紧凑列表、白屏修复与 iOS 安装

- **我的文件列表缩小**：列表行改为 dense 紧凑布局，去掉 `IconButton` 默认 48px 触控区（缩略图 26px、选择圈 18px），标题 12px / 副标题 10px，上下留白与行间距收紧，圆角 8px；网格视图不变。
- **切换深/浅色白屏修复**：圆形扩散换肤不再用 `RepaintBoundary.toImage()` 截图，也不把真实页面子树同时挂进 Stack 的两个分支（会重复挂载 Navigator / GlobalKey 或留下纯白截图层）。改为一层轻量 Overlay 做不透明亮/暗底色的圆形扩散与收回，主题在遮罩盖住后立即切换，动画结束或异常时必定移除遮罩，保留 600ms / cubic-bezier(0.4,0,0.2,1) 与按钮圆心。
- **参数设置白屏修复**：参数设置页原先在 `SingleChildScrollView`（无限高度）里用 `Stack + Positioned(bottom:0)` 放保存浮条，定位子项会拿到无穷高度导致整页布局失败；改为普通 Column 内的内联保存条，保留浮出/淡入动画。
- **iOS 版自动发版**：Android 工作流用 `GITHUB_TOKEN` 创建 Release 不会触发 `release` 事件，iOS 工作流增加 `workflow_run`（Android 构建成功后）自动构建并附加未签名 IPA；也支持手动 `workflow_dispatch` 指定 `release_tag`。

### iOS 怎么装

Release 里的 `cloudreve-<版本>-unsigned.ipa` 是**未签名**包，不能像 App Store 那样直接点 Safari 安装，也不能用企业签描述文件。按设备情况选一种：

1. **TrollStore（推荐，免签、不掉签）**：设备系统版本在 TrollStore 支持范围内 → 先装 TrollStore → 把 IPA 存到 iPhone「文件」→ 用 TrollStore 打开 IPA → Install → 完成。之后可在 TrollStore 里长按更新/卸载。
2. **AltStore / SideStore**：电脑装 AltServer（或与 SideStore 配对），用 Apple ID 做个人签名后把 IPA 侧载到手机；免费 Apple ID 每 7 天需连一次电脑/本地服务刷新签名，付费开发者账号可签 1 年。
3. **Sideloadly / Xcode 手动签**：iPhone 连电脑，Sideloadly 选 IPA + Apple ID 签名安装；或把 `Runner.app` 用 Xcode 选个人 Team 签名后 Run 到设备。同样受 7 天/1 年签名周期限制。

未签名 IPA 面向越狱 / TrollStore / 自签侧载场景，没有 App Store 上架包；安装前请确认系统版本与签名工具支持范围。

## beta.24 重命名输入框安全键盘修复

重命名 / 新建文件夹共用的名称输入框原先设了 `autocorrect: false` 与 `enableSuggestions: false`，Flutter Android 引擎会据此给输入框打上 `TYPE_TEXT_FLAG_NO_SUGGESTIONS`（部分机型还会叠加 `TYPE_TEXT_VARIATION_VISIBLE_PASSWORD`），国产输入法（搜狗 / 百度 / 讯飞等）识别为敏感字段后自动切到「安全密码键盘」，导致中文候选、剪贴板与云输入不可用。现改为显式 `TextInputType.text`、开启联想与个性化学习，恢复普通中文键盘；密码类输入框不受影响。

## beta.25 按存储策略筛选与胶囊切换快捷滑块

- **排序 / 筛选栏新增「按存储策略筛选」**：管理员在原来的 8 项排序下方多出策略分组（全部策略 + 各存储策略），选中后按官方 `POST /admin/file` 的 `conditions.file_policy` 拉取该策略下的文件列表；普通用户与策略接口失败时保持原有 8 项不变。
- **侧边栏胶囊切换滑块**：放在「设置」下面，仅管理员显示（普通用户完全不渲染）。等宽 64px 网格底层放胶囊，切换索引 idx 时以 `translateX(idx * 64)` 滑移，460ms、`cubic-bezier(0.22, 1, 0.36, 1)`；按钮同步 Semantics `selected`（对应 aria-current）与文字对比度；开启「减少动态」时 duration 归零直接落位。胶囊只是底层装饰，声明式渲染，动画异常时按钮与文字仍可见可点。
- **上传跟随所选策略**：滑块选中的策略 ID 持久化到本地，创建上传会话时按官方 `UploadSessionRequest.policy_id` 提交；「默认」或不具管理员身份时不带该字段，沿用目录默认策略。

## beta.26 修复切换存储策略后上传失败与文件变更自动刷新

- **unknown policy id 根因**：`/admin/policy` 返回的 `policies[].id` 是后台数字主键（`StoragePolicy extends CommonMixin`），而 `/file/upload` 的 `UploadSessionRequest.policy_id` 要的是 `StoragePolicy.hash_id`（HashID，形如 `kKh9`，与 `GET /file` 响应 `storage_policy.id` 同编码）。beta.25 把数字主键提交上去，后端解码不到策略，于是切到非默认策略时全部报 `unknown policy id`。现在滑块选中的值改为 `hash_id`；列表不带该字段时从 `GET /admin/policy/{id}` 详情补齐，仍拿不到的策略不展示（避免点了必然失败）。
- **旧值隔离**：beta.25 曾把数字 id 写进 `upload_policy_id`，改用 `upload_policy_hash_id` 新 key，升级后滑块回到「默认」；上传注入处也把纯数字值视为无效，杜绝旧数据继续报错。
- **自动刷新**：新增 Dart 侧 `files_changed` 事件。上传任务完成、服务端离线下载任务完成、删除 / 重命名 / 新建文件夹 / 创建离线下载 / 回收站恢复或彻底删除 / 删除分享后，主页自动重新拉取当前目录，并同步刷新容量与「与我共享」列表；上传队列页与任务页在后台完成时同样生效。

## beta.27 恢复策略滑块与筛选、改用服务端 HashID 上传

- **UI 消失根因**：beta.26 为了修 `unknown policy id`，只保留能从列表/详情拿到 `hash_id` 的策略；而 v4 的 `POST /admin/policy` 返回 `*ent.StoragePolicy`（数字主键），`GET /admin/policy/{id}` 同样不下发 `hash_id`，于是策略被全部过滤，侧边栏胶囊滑块和排序菜单底部的「按存储策略筛选」分组一起消失。现在策略列表一次请求拿全、不再逐条查详情、不再按 hash_id 过滤；管理员只要站点有策略，两处都会显示。
- **上传策略改走官方路径**：`DirectoryListing` 解析 `GET /file` 的 `storage_policy.id`（HashID 字符串，与官方 `UploadSessionRequest.policy_id` 一致）。滑块选中策略时提交官方 `UserSetting.preferred_policy`（后台数字主键），随后发 `files_changed` 重新拉目录；创建上传会话时优先用列表自带的 `hash_id`，否则用服务端目录响应的 HashID，绝不再把数字主键提交给 `/file/upload`。服务端忽略 `preferred_policy` 时回退目录默认策略，不会报 `unknown policy id`。
- **筛选**：排序菜单的「按存储策略筛选」分组用 `p.id` 走 `conditions.file_policy`，在普通目录、分类、搜索等视图下都可用；选中后展示该策略的后台文件列表。

## beta.28 切换存储策略改为直接修改管理员用户组

之前 beta.27 用 `PATCH /user/setting` 提交 `preferred_policy`，但官方 `PatchUserSetting` 根本没有该字段（它属于后台 `User.settings`），所以点击滑块后服务端完全没变，切换不生效。

现在改为与官方后台「用户组 → 可用存储策略」完全一致的做法：

- `GET /admin/group/{id}` 取当前管理员所属用户组的完整 `GroupEnt`（组 id 取登录响应的 `group.id`；若不是数字，则从 `POST /admin/group` 列表里找 permissions boolset 第 0 位为 1 的管理员组）。
- 按官方 `groupValueFilter` 把 `edges.storage_policies` 设为 `{"id": <策略数字ID>}`，`PUT /admin/group/{id}` 提交 `{"group": GroupEnt}`。
- 只改这一个管理员用户组，其它普通用户组与所有用户个人设置都不动；滑块本身仍仅管理员可见。
- 保存成功后发 `files_changed` 重新拉目录，服务端 `GET /file` 的 `storage_policy.id` 随即变成新策略的 HashID；上传会话继续取该 HashID 作为 `policy_id`，不会再出现 `unknown policy id`。
- 选「默认」时不写后台，仅清本地选中，上传回退目录默认策略；后台保存失败会回滚滑块选中态并提示，避免界面与服务端不一致。

## beta.29 S3 兼容策略上传 + 存储策略编辑保存修复

- **「没有适配的上传策略: s3」**：beta.28 修改管理员用户组策略已生效（网页端上传正常、后台显示 s3 兼容），但 App 的上传策略列表只有 local / onedrive / remote_chunk，且 remote_chunk 明确排除 s3。新增 `S3LikeUploadStrategy`：按官方上传文档和 `sendS3LikeCompleteUpload`，用创建会话返回的 `upload_urls`（每个分片一个预签名 URL，S3 UploadPart）逐个 PUT 直传二进制分片，覆盖全局 Dio 默认的 `application/json`，不注入 Authorization 等可能破坏签名的头；全部完成后按后端 callback 路由调用 `GET /callback/s3/{sessionId}/{key}`（ks3/cos 同 GET，oss/obs 用 POST）。`UploadTask` 持久化完整 `upload_urls` 列表以支持断点续传。
- **「保存失败: JSON marshall error」**：存储策略编辑页保存时把 `GET /admin/policy/{id}` 的完整回传实体原样提交，而 ent 有时把 `settings` 以 JSON 字符串返回（官方 `StoragePolicy.settings` 是对象），还夹杂 `edges`、`created_at` 等只读元数据；Go 端反序列化 `UpsertStoragePolicyService` 失败。现在加载与提交时统一把 settings 还原成 Map、容器非 Map 时重建、提交只保留官方 `StoragePolicy` 可写字段白名单（id/name/type/server/bucket_name/.../settings），数值统一转 int。

## beta.30 修复 S3 上传 error(-1)：补齐 CompleteMultipartUpload

`error(-1)` 来自服务端响应 `{"code":-1,"msg":""}`（Cloudreve 在 S3 回调处理失败时常这样返回，见 issue #2847 同类现象），App 的空 message 异常在上传队列里就显示成 `Error (-1)`。

根因是 beta.29 的 S3 策略漏了官方上传流程的第 3 步：Cloudreve v4 的 S3/KS3 上传要求客户端**先自行完成 CompleteMultipartUpload，再调回调**。之前只把分片 PUT 完就直接 `GET /callback/s3/{session}/{key}`，服务端发现分片没合并，返回 code -1 空 msg。

现在按官方流程补齐：
- 每个分片 PUT 成功后从响应头取 `ETag`（兼容 `x-amz-etag` 等变体），按顺序持久化到任务；
- 全部分片完成后，用 ETag 构造 `<CompleteMultipartUpload><Part><PartNumber>n</PartNumber><ETag>...</ETag></Part>...</CompleteMultipartUpload>`，POST 到会话返回的 `completeURL`（`Content-Type: application/xml`），并检查 200 响应体里是否夹带 `<Error>`；
- 合并成功后才调用 `GET /callback/s3/{session_id}/{callback_secret}`（ks3/cos GET，oss/obs POST）落库；
- `UploadTask` 持久化 `completeURL` 与 `etags` 支持断点续传；beta.29 残留的旧 S3 任务因缺少这两个字段会强制重建上传会话；
- 空 message 的 ApiException 现在显示「服务端返回错误（code -1）」，回调失败再带上阶段说明，不再只有一个无信息的 error(-1)。

## beta.31 修复 S3 上传最后一步 403

beta.30 装好后分片全部传到 100%，但在「合并分片 / 回调」阶段报 `DioException [bad response] ... status code of 403`。根因是 App 复用了全局 Dio：它在构造时把 `Authorization: Bearer <JWT>`、`Accept: application/json`、`Content-Type: application/json` 写进 `dio.options.headers`，于是这些头也被带到**外部 S3 预签名 URL** 上。AWS SigV4 预签名的鉴权在 query 里，多一个 Bearer Authorization 会让不少 S3 兼容实现改按 Authorization 头解析签名，导致 SignatureDoesNotMatch / AccessDenied → 403。分片 PUT 有时被容忍，CompleteMultipartUpload 则通常直接拒绝；另外 Cloudflare / 反代也可能按未知头拒绝。

修复：
- 新增预签名 URL 专用的干净 Dio（无全局头、无鉴权/日志拦截器，证书信任仍走全局 HttpOverrides/TlsTrustManager），分片 PUT 与合并分片 POST 都改用它；
- 合并分片对齐 Cloudreve v4 的 S3 完成实现，只设 `Content-Type: application/xml`，响应按纯文本读取；
- 所有预签名请求的异常都带上阶段（上传分片 N / 合并分片）、HTTP 状态码和 S3 返回的 XML 错误体；回调阶段异常同样包装，不再只显示一个裸的 `DioException [bad response]` 或 `error(-1)`。

这样即使仍失败，详情里会直接出现 `SignatureDoesNotMatch`、`AccessDenied`、`RequestTimeTooSkewed` 等具体原因，便于按存储端配置定位。

## beta.32 修复合并分片 SignatureDoesNotMatch

beta.31 的详情已经定位到：分片 100% 上传成功，向 `completeURL` 发合并请求时返回 HTTP 403 + `<Error><Code>SignatureDoesNotMatch</Code></Error>`。SigV4 预签名的签名覆盖「HTTP 方法 + URL 参数 + `X-Amz-SignedHeaders` 列出的头」，因此合并请求与签发时的形状不一致（最常见是 `content-type` 被签入，或 HTTP 库自动追加了 `charset`、`User-Agent`、`Accept-Encoding` 等头）。

修复：
- 从 `completeURL` 读出 `X-Amz-SignedHeaders`，按是否签入 `content-type` 自适应选择候选请求头（`application/octet-stream` / `application/xml` / 不带），并把 `POST`、`PUT` 两种签发方法纳入候选，任一成功即停止；
- 合并请求改用 `dart:io HttpClient` 精确发送：清掉自动附加的 `Accept-Encoding` / `User-Agent` / `Accept`，只保留签名要求的头与自动的 `Host` / 显式设置的 `Content-Length`（避免 chunked 传输），证书信任仍走全局 HttpOverrides；
- XML 里 ETag 保留原始引号（与官方实现一致），只转义 `&`、`<`、`>`，避免某些 S3 兼容端把 `&quot;` 当字面值；
- 全部候选失败时，错误信息会列出 `X-Amz-SignedHeaders` 以及每种「方法 / Content-Type」组合的状态码与响应体，可直接据此定位签发配置。

## beta.33 按官方前端源码 1:1 修正 S3 合并分片

对照官方源码（前端仓库 `cloudreve/frontend`、后端 `cloudreve/Cloudreve`）：

- `frontend/src/component/Uploader/core/uploader/s3.ts` 的 `afterUpload()`：先 `s3LikeFinishUpload(session.completeURL, false, chunkProgress, cancelToken)`，再 `s3LikeUploadCallback(session_id, callback_secret, PolicyType.s3)`。
- `frontend/src/component/Uploader/core/api/index.ts` 的 `s3LikeFinishUpload()`：**POST** `completeURL`，`headers: {"content-type": "application/octet-stream"}`，`data` 为 `encodePartsXML(chunks)` 生成的 `<CompleteMultipartUpload><Part><PartNumber>n</PartNumber><ETag>...</ETag></Part>...</CompleteMultipartUpload>`，`validateStatus: status == 200`。
- `frontend/src/component/Uploader/core/api/index.ts` 的 `s3LikeUploadChunk()`：**PUT** `upload_urls[index]`，同样 `content-type: application/octet-stream`，取响应头 `etag`。
- 后端 `pkg/filemanager/driver/s3/s3.go` 的 `Token()` 在 `Presign` 前对分片和合并请求都执行了 `signedReq.HTTPRequest.Header.Set("Content-Type", "application/octet-stream")`，该头因此进入 `X-Amz-SignedHeaders`，客户端请求的值必须完全一致。
- `frontend/src/api/api.ts` 的 `sendS3LikeCompleteUpload()`：`GET /callback/{policyType}/{sessionID}/{sessionKey}`，`sessionKey` 即 `callback_secret`。

beta.31 用 `application/xml` 发合并请求 → 403 SignatureDoesNotMatch；beta.32 改成按签入头自适应试错，绕了弯路。本版删除自适应与 dart:io 自定义请求，改回与官方前端完全一致的形状：预签名专用 Dio 固定 `contentType: application/octet-stream`，POST 合并 + XML body，仅接受 200，再 GET 回调落库。错误包装保留（阶段、HTTP 码、S3 XML 错误体）。
