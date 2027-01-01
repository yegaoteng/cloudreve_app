import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/background_provider.dart';

/// 全局背景图层：只在启用本地背景图时叠一层图片，否则直接返回 [child]。
///
/// 图片按 cover 铺满，先做高斯模糊，再叠一层黑色做暗化；暗化与模糊
/// 都取自 App 设置，实时可调。放在内容下方，不拦截任何点击。
class AppBackground extends ConsumerWidget {
  final Widget child;

  const AppBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cfg = ref.watch(backgroundProvider);
    if (!cfg.hasImage) return child;
    final file = File(cfg.path);
    if (!file.existsSync()) return child;

    Widget image = Image.file(
      file,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
    );
    if (cfg.blur > 0) {
      image = ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: cfg.blur, sigmaY: cfg.blur),
        child: image,
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(child: image),
        if (cfg.dim > 0)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black.withAlpha((cfg.dim * 255).round()),
            ),
          ),
        child,
      ],
    );
  }
}
