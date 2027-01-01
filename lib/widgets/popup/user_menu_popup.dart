import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../models/user.dart';
import 'app_popup.dart';
import 'popup_item.dart';
import '../../core/i18n/app_localizations.dart';

/// 用户菜单动作。
enum UserMenuAction { managePanel, settings, profile, logout }

/// 用户头像弹出的悬浮菜单（纯组件：只通过 [onAction] 传出所选动作）。
class UserMenuPopup extends StatelessWidget {
  final User? user;
  final ValueChanged<UserMenuAction> onAction;

  const UserMenuPopup({super.key, required this.user, required this.onAction});

  @override
  Widget build(BuildContext context) {
    final name = user?.nickname ?? '';
    final email = user?.email ?? '';
    final tag = user?.group?.name ?? '';

    return AppPopup(
      child: SizedBox(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 15),
                        ),
                      ),
                      if (tag.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: context.appColors.surfaceMuted,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(tag,
                              style: TextStyle(
                                  fontSize: 10,
                                  color: context.appColors.textSecondary)),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13, color: context.appColors.textMuted)),
                ],
              ),
            ),
            Divider(height: 1, color: context.appColors.border),
            // 与官方前端一致：仅当用户组权限位 is_admin 开启时显示仪表盘入口。
            if (user?.isAdmin ?? false)
              PopupItem(
                  icon: Icons.admin_panel_settings_outlined,
                  label: tr('管理面板'),
                  onTap: () => onAction(UserMenuAction.managePanel)),
            PopupItem(
                icon: Icons.person_outline,
                label: tr('个人设置'),
                onTap: () => onAction(UserMenuAction.profile)),
            PopupItem(
                icon: Icons.logout,
                label: tr('退出登录'),
                onTap: () => onAction(UserMenuAction.logout)),
          ],
        ),
      ),
    );
  }
}
