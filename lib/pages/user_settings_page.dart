import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n/app_language.dart';
import '../core/storage/app_storage.dart';
import '../core/theme/app_colors.dart';
import '../providers/api_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/common/avatar_crop_dialog.dart';
import '../widgets/common/user_avatar.dart';
import '../widgets/liquid_glass/liquid_glass.dart';
import '../widgets/settings/segmented_slider.dart';
import '../providers/storage_provider.dart';
import '../core/theme/circle_reveal.dart';

/// 个人设置：对齐官方 `Setting.tsx` 的三个 ResponsiveTabs
/// （个人资料 / 偏好设置 / 安全），字段与分组顺序参照官方
/// `ProfileSetting.tsx`、`PreferenceSetting.tsx`、`SecuritySetting.tsx`。
class UserSettingsPage extends ConsumerStatefulWidget {
  const UserSettingsPage({super.key});

  @override
  ConsumerState<UserSettingsPage> createState() => _UserSettingsPageState();
}

class _UserSettingsPageState extends ConsumerState<UserSettingsPage> {
  static const tabs = ['个人资料', '偏好设置', '安全'];
  int _tab = 0;
  Map<String, dynamic> _setting = {};
  bool _loading = true;
  Object? _error;
  bool _saving = false;

  final TextEditingController _nick = TextEditingController();
  final TextEditingController _exts = TextEditingController();
  final TextEditingController _maxVersion = TextEditingController();
  final TextEditingController _currentPwd = TextEditingController();
  final TextEditingController _newPwd = TextEditingController();
  final TextEditingController _twoFaCode = TextEditingController();

  final GlobalKey _themeSliderKey = GlobalKey();
  late bool _retentionEnabled;
  late bool _viewSync;
  late bool _treeAutoExpand;
  late String _folderClickAction;
  late String _timeZone;
  late String _shareLinksLevel;

  @override
  void initState() {
    super.initState();
    _retentionEnabled = false;
    _viewSync = true;
    _treeAutoExpand = ref.read(storageProvider).getTreeViewAutoExpand();
    _folderClickAction = ref.read(storageProvider).getFolderClickAction();
    _timeZone = ref.read(storageProvider).getTimeZone();
    _shareLinksLevel = '';
    _load();
  }

  @override
  void dispose() {
    for (final c in [
      _nick,
      _exts,
      _maxVersion,
      _currentPwd,
      _newPwd,
      _twoFaCode
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final s = await ref.read(apiProvider).getUserSettings();
      if (!mounted) return;
      _setting = s;
      _retentionEnabled = s['version_retention_enabled'] == true;
      _viewSync = s['disable_view_sync'] != true;
      _nick.text = ref.read(authProvider).user?.nickname ?? '';
      _exts.text = (s['version_retention_ext'] as List<dynamic>? ?? [])
          .map((e) => '$e')
          .join(', ');
      _maxVersion.text = '${s['version_retention_max'] ?? 0}';
      _shareLinksLevel = '${s['share_links_in_profile'] ?? ''}';
      setState(() => _loading = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// 官方头像编辑菜单：上传图片 / 使用 Gravatar。
  Future<void> _showAvatarMenu() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.upload_outlined),
              title: const Text('上传图片', style: TextStyle(fontSize: 13)),
              onTap: () => Navigator.of(sheet).pop('upload'),
            ),
            ListTile(
              leading: const Icon(Icons.fingerprint),
              title: const Text('使用 Gravatar', style: TextStyle(fontSize: 13)),
              onTap: () => Navigator.of(sheet).pop('gravatar'),
            ),
          ],
        ),
      ),
    );
    if (choice == null) return;
    try {
      final api = ref.read(apiProvider);
      if (choice == 'upload') {
        final picked = await FilePicker.platform.pickFiles(type: FileType.image);
        final path = picked?.files.single.path;
        if (path == null) return;
        final bytes = await File(path).readAsBytes();
        // 与官方网页端一致：上传前先弹「裁剪头像」，取圆形裁剪结果。
        if (!mounted) return;
        final cropped = await showAvatarCropDialog(
            context, Uint8List.fromList(bytes));
        if (cropped == null) return;
        await api.uploadUserAvatar(
            bytes: cropped, contentType: 'image/png');
      } else {
        await api.uploadUserAvatar();
      }
      avatarRevision.value++;
      _toast('头像已更新');
    } catch (e) {
      _toast('头像更新失败：$e');
    }
  }

  Future<void> _patch(Map<String, dynamic> data, {String? ok}) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref.read(apiProvider).patchUserSettings(data);
      _setting = {..._setting, ...data};
      if (ok != null) _toast(ok);
      if (mounted) setState(() => _saving = false);
    } catch (e) {
      _toast('保存失败：$e');
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: context.appColors.contentBg,
      appBar: AppBar(
        backgroundColor: context.appColors.headerBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: context.appColors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text('个人设置',
            style: TextStyle(color: context.appColors.textPrimary)),
        actions: [
          IconButton(
            tooltip: '刷新',
            icon: Icon(Icons.refresh, color: context.appColors.textPrimary),
            onPressed: () {
              // 刷新时连头像一起重新取（版本号变化使缓存失效）。
              avatarRevision.value++;
              _load();
            },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Row(
            children: [
              for (var i = 0; i < tabs.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _tab = i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 240),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: _tab == i ? scheme.primary : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                      child: Center(
                        child: Text(tabs[i],
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  _tab == i ? FontWeight.w700 : FontWeight.w400,
                              color: _tab == i
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                            )),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('加载失败：$_error'),
                      const SizedBox(height: 8),
                      OutlinedButton(
                          onPressed: _load, child: const Text('重试')),
                    ],
                  ),
                )
              : AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  child: KeyedSubtree(
                    key: ValueKey('usettings-$_tab'),
                    child: ListView(
                      padding: const EdgeInsets.all(12),
                      children: [
                        if (_tab == 0) ..._profile(),
                        if (_tab == 1) ..._preference(),
                        if (_tab == 2) ..._security(),
                      ],
                    ),
                  ),
                ),
    );
  }

  // ---------------- 个人资料（官方 ProfileSetting 顺序） ----------------
  List<Widget> _profile() {
    final user = ref.watch(authProvider).user;
    return [
      _SectionCard(title: '头像', children: [
        Row(
          children: [
            UserAvatar(user: user, radius: 40),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(avatarStatusLabel(user?.avatar),
                      style: const TextStyle(fontSize: 13)),
                  const SizedBox(height: 4),
                  const Text('点击「编辑」可上传图片或改用 Gravatar。',
                      style: TextStyle(fontSize: 11, color: Colors.grey)),
                ],
              ),
            ),
            OutlinedButton.icon(
              onPressed: _showAvatarMenu,
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('编辑', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
      ]),
      _SectionCard(title: '账号信息', children: [
        _Field(title: '电子邮箱', child: Text(user?.email ?? '-')),
        _Field(
          title: '昵称',
          child: TextField(
            controller: _nick,
            decoration: const InputDecoration(
              isDense: true,
              border: OutlineInputBorder(),
              helperText: '用于在其他用户面前展示',
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: _saving
                ? null
                : () => _patch({'nick': _nick.text.trim()}, ok: '已保存'),
            child: const Text('保存'),
          ),
        ),
        _Field(title: 'UID', child: Text(user?.id ?? '-')),
        _Field(title: '注册时间', child: Text(user?.createdAt ?? '-')),
        _Field(title: '用户组', child: Text(user?.group?.name ?? '-')),
      ]),
      _SectionCard(title: '个人主页', children: [
        _Field(
          title: '分享链接可见范围',
          child: DropdownButtonFormField<String>(
            isDense: true,
            value: _shareLinksLevel,
            decoration: const InputDecoration(
                isDense: true, border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem(value: '', child: Text('仅公开分享')),
              DropdownMenuItem(value: 'all_share', child: Text('全部分享')),
              DropdownMenuItem(value: 'hide_share', child: Text('隐藏分享')),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() => _shareLinksLevel = v);
              _patch({'share_links_in_profile': v}, ok: '已保存');
            },
          ),
        ),
      ]),
    ];
  }

  // ---------------- 偏好设置（官方 PreferenceSetting 顺序） ----------------
  List<Widget> _preference() {
    final settings = ref.watch(settingsProvider);
    final scheme = Theme.of(context).colorScheme;
    final languages = AppLanguage.values;
    return [
      _SectionCard(title: '语言', children: [
        _Field(
          title: '界面语言',
          child: DropdownButtonFormField<AppLanguage>(
            isDense: true,
            value: settings.language,
            decoration: const InputDecoration(
                isDense: true, border: OutlineInputBorder()),
            items: [
              for (final l in languages)
                DropdownMenuItem(value: l, child: Text(l.label)),
            ],
            onChanged: (v) => ref.read(settingsProvider.notifier).setLanguage(v!),
          ),
        ),
        const Text('切换后立即生效。',
            style: TextStyle(fontSize: 11, color: Colors.grey)),
      ]),
      _SectionCard(title: '时区', children: [
        _Field(
          title: '显示时区',
          child: DropdownButtonFormField<String>(
            isDense: true,
            value: _timeZone,
            decoration: const InputDecoration(
                isDense: true, border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem(value: 'Asia/Shanghai', child: Text('Asia/Shanghai')),
              DropdownMenuItem(value: 'UTC', child: Text('UTC')),
              DropdownMenuItem(value: 'Asia/Tokyo', child: Text('Asia/Tokyo')),
              DropdownMenuItem(value: 'America/New_York', child: Text('America/New_York')),
              DropdownMenuItem(value: 'Europe/London', child: Text('Europe/London')),
            ],
            onChanged: (v) async {
              if (v == null) return;
              await ref.read(storageProvider).setTimeZone(v);
              setState(() => _timeZone = v);
            },
          ),
        ),
      ]),
      _SectionCard(title: '深色模式', children: [
        KeyedSubtree(
          key: _themeSliderKey,
          child: SegmentedSlider(
            labels: const ['跟随系统', '浅色', '深色'],
            index: settings.themeMode == 'dark'
                ? 2
                : (settings.themeMode == 'light' ? 1 : 0),
            onChanged: (i) {
              final mode = ['system', 'light', 'dark'][i];
              final box = _themeSliderKey.currentContext?.findRenderObject();
              Offset origin = Offset.zero;
              if (box is RenderBox && box.hasSize) {
                // 以被点选那一格的中心为扩散圆心。
                origin = box.localToGlobal(
                    Offset(box.size.width * (i + 0.5) / 3, box.size.height / 2));
              }
              setThemeModeWithCircleReveal(
                context: context,
                ref: ref,
                mode: mode,
                origin: origin,
              );
            },
          ),
        ),
      ]),
      _SectionCard(title: '主题色', children: [
        _Field(
          title: '首选主题色',
          child: TextField(
            controller: TextEditingController(
                text: ref.read(storageProvider).getPreferredTheme()),
            decoration: const InputDecoration(
              isDense: true,
              border: OutlineInputBorder(),
              helperText: '对应官方 preferred_theme，留空则使用站点默认主题',
            ),
            onSubmitted: (v) async {
              await ref.read(storageProvider).setPreferredTheme(v.trim());
              if (v.trim().isNotEmpty) {
                _patch({'preferred_theme': v.trim()}, ok: '已保存');
              }
            },
          ),
        ),
      ]),
      _SectionCard(title: '版本保留', children: [
        LiquidSwitchTile(
          title: const Text('启用版本保留'),
          subtitle: const Text('为指定扩展名的文件保留历史版本'),
          value: _retentionEnabled,
          onChanged: (v) => setState(() => _retentionEnabled = v),
        ),
        if (_retentionEnabled) ...[
          _Field(
            title: '保留版本的扩展名',
            child: TextField(
              controller: _exts,
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
                helperText: '用英文逗号分隔，例如 jpg, docx',
              ),
            ),
          ),
          _Field(
            title: '最大版本数',
            child: TextField(
              controller: _maxVersion,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  isDense: true, border: OutlineInputBorder()),
            ),
          ),
        ],
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: _saving
                ? null
                : () => _patch({
                      'version_retention_enabled': _retentionEnabled,
                      'version_retention_ext': _exts.text
                          .split(',')
                          .map((e) => e.trim().replaceAll('.', ''))
                          .where((e) => e.isNotEmpty)
                          .toList(),
                      'version_retention_max':
                          int.tryParse(_maxVersion.text.trim()) ?? 0,
                    }, ok: '已保存'),
            child: const Text('保存'),
          ),
        ),
      ]),
      _SectionCard(title: '同步视图设置', children: [
        SegmentedSlider(
          labels: const ['开启同步', '关闭同步'],
          index: _viewSync ? 0 : 1,
          onChanged: (i) {
            final sync = i == 0;
            setState(() => _viewSync = sync);
            _patch({'disable_view_sync': !sync}, ok: '已保存');
          },
        ),
        const SizedBox(height: 6),
        const Text('开启后，目录的布局/排序等视图设置会同步到服务器。',
            style: TextStyle(fontSize: 11, color: Colors.grey)),
      ]),
      _SectionCard(title: '目录树', children: [
        LiquidSwitchTile(
          title: const Text('自动展开目录树'),
          subtitle: const Text('打开目录时自动展开侧边栏目录树'),
          value: _treeAutoExpand,
          onChanged: (v) async {
            await ref.read(storageProvider).setTreeViewAutoExpand(v);
            setState(() => _treeAutoExpand = v);
          },
        ),
      ]),
      _SectionCard(title: '文件夹单击动作', children: [
        SegmentedSlider(
          labels: const ['打开文件夹', '选中文件夹'],
          index: _folderClickAction == 'select' ? 1 : 0,
          onChanged: (i) async {
            await ref.read(storageProvider)
                .setFolderClickAction(i == 1 ? 'select' : 'open');
            setState(() => _folderClickAction = i == 1 ? 'select' : 'open');
          },
        ),
        const SizedBox(height: 6),
        Text('当前：${_folderClickAction == 'select' ? '选中' : '打开'}',
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
      ]),
    ];
  }

  // ---------------- 安全（官方 SecuritySetting 顺序） ----------------
  List<Widget> _security() {
    final twoFa = _setting['two_fa_enabled'] == true;
    final passkeys = _setting['passkeys'];
    final grants = _setting['oauth_grants'];
    return [
      _SectionCard(title: '修改密码', children: [
        _Field(
            title: '当前密码',
            child: TextField(
              controller: _currentPwd,
              obscureText: true,
              decoration: const InputDecoration(
                  isDense: true, border: OutlineInputBorder()),
            )),
        _Field(
            title: '新密码',
            child: TextField(
              controller: _newPwd,
              obscureText: true,
              decoration: const InputDecoration(
                  isDense: true, border: OutlineInputBorder()),
            )),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: _saving
                ? null
                : () => _patch({
                      'current_password': _currentPwd.text,
                      'new_password': _newPwd.text,
                    }, ok: '密码已更新'),
            child: const Text('保存'),
          ),
        ),
      ]),
      _SectionCard(title: '两步验证', children: [
        LiquidSwitchTile(
          title: const Text('启用两步验证'),
          subtitle: Text(twoFa ? '已启用' : '未启用'),
          value: twoFa,
          onChanged: (_) => _toast('请填写验证码后再切换两步验证'),
        ),
        _Field(
            title: '验证码',
            child: TextField(
              controller: _twoFaCode,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  isDense: true, border: OutlineInputBorder()),
            )),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: _saving
                ? null
                : () => _patch({
                      'two_fa_enabled': !twoFa,
                      'two_fa_code': _twoFaCode.text.trim(),
                    }, ok: '已保存'),
            child: Text(twoFa ? '关闭两步验证' : '启用两步验证'),
          ),
        ),
      ]),
      _SectionCard(title: '通行密钥 (Passkey)', children: [
        if (passkeys is List && passkeys.isNotEmpty)
          for (final p in passkeys.whereType<Map>())
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.key_outlined, size: 18),
              title: Text('${p['name'] ?? ''}',
                  style: const TextStyle(fontSize: 12)),
              subtitle: Text('最近使用：${p['used_at'] ?? '-'}',
                  style: const TextStyle(fontSize: 10)),
            )
        else
          const Text('暂无通行密钥', style: TextStyle(fontSize: 12)),
      ]),
      _SectionCard(title: '已授权应用', children: [
        if (grants is List && grants.isNotEmpty)
          for (final g in grants.whereType<Map>())
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.apps_outlined, size: 18),
              title: Text('${g['client_name'] ?? ''}',
                  style: const TextStyle(fontSize: 12)),
              subtitle: Text('${g['client_id'] ?? ''}',
                  style: const TextStyle(fontSize: 10)),
            )
        else
          const Text('暂无已授权应用', style: TextStyle(fontSize: 12)),
      ]),
    ];
  }
}

/// 官方 SettingForm 对应的卡片分组：标题 + 控件 + 说明。
class _SectionCard extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _SectionCard({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: FrostedSurface(
        borderRadius: BorderRadius.circular(12),
        alpha: 150,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  final String title;
  final Widget child;

  const _Field({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}
