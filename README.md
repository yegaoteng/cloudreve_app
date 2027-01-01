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

- **服务端版本**：配套服务端镜像更新为 `ghcr.io/sfr97/cloudreve-new:latest`，管理面板概览版本卡同步标注。
- **切换存储策略**：右上角「⋯」菜单新增入口，列出服务端存储策略（官方 `POST /admin/policy`），选择后新建上传会话带上官方 `UploadSessionRequest.policy_id`；可随时切回「跟随目录默认」，无法拉取列表时可手动填策略 ID。
- **个人设置**：用户菜单新增入口，按官方 `Setting.tsx` 三个 tab 布局——个人资料（头像/邮箱/昵称/UID/注册时间/用户组/个人主页分享可见范围）、偏好设置（语言/时区/深色模式/主题色/版本保留/同步视图/目录树/文件夹单击动作）、安全（修改密码/两步验证/通行密钥/已授权应用）。读写走官方 `GET/PATCH /user/setting`。
- **后台设置按网页端布局**：不再按控件类型切卡片，改为对照官方各 SettingSection 的分区标题与字段顺序（基本信息/品牌标识/条款与政策/应用推广、账户管理/头像、验证码/验证码提供商/图形验证码、缩略图基础/生成器/媒体元数据、SMTP/邮件模板、主题选项/自定义、服务器等），未直接渲染的 key 归入「其他参数」，全部属性仍可编辑。

## beta.17 头像修复、后台网页端对齐与圆形扩散换肤

- **头像**：个人设置页此前用昵称 UTF-16 首单元做占位，emoji 昵称会显示成 ◆?，且完全没有加载图片。现在头像统一走官方 `GET /user/avatar/{id}`，复用主 Dio 的鉴权与 TLS 策略取字节，失败回退昵称首字（按 rune 取完整字符）；新增官方「编辑」菜单：上传图片 / 使用 Gravatar（`PUT /user/setting/avatar`），更新后带头像版本号强制刷新。
- **管理面板对齐网页端**：编辑页按官方 `GroupForm` / `UserForm` / `EditStoragePolicy` / `EditNode` / `EditOAuthClient` 的分区顺序拆卡片，字段用官方 zh-CN 语言包文案，嵌套 settings/edges/props 展开成可编辑项并在保存时重新组装；用户编辑补上「校准存储空间 / 打开用户文件 / 移除头像 / 关闭二步验证」。列表加入官方表头、过滤、官方「新建 / 新建节点 / 添加存储策略 / 新建 OAuth 应用 / 导入」按钮文案，行内文字改为官方列名。参数设置补齐文件系统、队列、事件、增值服务分区，标签改为官方 nav 文案。
- **圆形扩散换肤**：深浅色切换改为点击按钮后先截旧主题图、换主题、再让新主题以圆形裁剪从按钮中心长大到最远屏幕角；换回去时旧主题的圆收回按钮。600ms、`cubic-bezier(0.4, 0, 0.2, 1)`；只作用于传入的内容区域，弹窗与提示条不受影响；减少动态、截图或动画失败时直接切主题，且始终清掉覆盖层，内容保持可见。
