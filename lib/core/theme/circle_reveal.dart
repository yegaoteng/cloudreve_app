import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/settings_provider.dart';
import 'app_colors.dart';

/// 「圆形扩散换肤」在 Flutter 侧的稳定实现。
///
/// 参考原理：点击按钮时以按钮中心为圆心，用新主题底色画一个圆，
/// 半径按 `cubic-bezier(0.4, 0, 0.2, 1)` 长到离最远屏幕角的距离；
/// 深色→浅色时反过来把旧主题底色的圆收回按钮。
///
/// 这里刻意不使用 `RepaintBoundary.toImage()` 截图，也不把真实页面同时
/// 放进 Stack 的两个分支：后者会让同一个子树（含 Navigator / GlobalKey）
/// 被挂载两次，或在截图失败时留下一张纯白覆盖层，导致切深浅色、
/// 切到参数设置页时白屏。现在只在一层轻量 Overlay 上做圆形扩散，
/// 主题在遮罩盖住屏幕后立即切换，动画结束移除 Overlay，任何异常都
/// 先清遮罩再直接切主题，保证内容始终可见。
const Duration circleRevealDuration = Duration(milliseconds: 600);
const Cubic circleRevealCurve = Cubic(0.4, 0, 0.2, 1);

final circleRevealControllerProvider =
    Provider<CircleRevealController>((ref) => CircleRevealController());

/// 全局控制器：由 [CircleRevealScope] 注册，由主题切换入口调用。
class CircleRevealController {
  final GlobalKey boundaryKey = GlobalKey();
  _CircleRevealScopeState? _state;
  bool _busy = false;

  bool get available => _state?.mounted ?? false;

  /// 执行一次圆形扩散 / 收回；返回 false 表示调用方应直接切换主题。
  Future<bool> reveal({
    required Offset globalOrigin,
    required bool reverse,
    required Color baseColor,
    required Color circleColor,
    required Future<void> Function() apply,
  }) async {
    final state = _state;
    if (state == null || !state.mounted || _busy) return false;
    _busy = true;
    OverlayEntry? entry;
    AnimationController? animation;
    try {
      final overlay = Overlay.of(state.context, rootOverlay: true);
      final box = overlay.context.findRenderObject();
      Offset origin = globalOrigin;
      Size size = MediaQuery.of(state.context).size;
      if (box is RenderBox && box.hasSize) {
        origin = box.globalToLocal(globalOrigin);
        size = box.size;
      }
      var maxRadius = 0.0;
      for (final corner in <Offset>[
        Offset.zero,
        Offset(size.width, 0),
        Offset(0, size.height),
        Offset(size.width, size.height),
      ]) {
        final d = (corner - origin).distance;
        if (d > maxRadius) maxRadius = d;
      }
      if (maxRadius <= 0) return false;

      animation = AnimationController(
        vsync: state,
        duration: circleRevealDuration,
      );
      final curved =
          CurvedAnimation(parent: animation, curve: circleRevealCurve);
      final tween = Tween<double>(
        begin: reverse ? maxRadius : 0,
        end: reverse ? 0 : maxRadius,
      );
      entry = OverlayEntry(
        builder: (_) => Positioned.fill(
          child: AnimatedBuilder(
            animation: curved,
            builder: (_, __) => CustomPaint(
              painter: _CircleRevealPainter(
                origin: origin,
                radius: tween.evaluate(curved),
                baseColor: baseColor,
                circleColor: circleColor,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      overlay.insert(entry);
      // 遮罩已经盖住屏幕，此刻换主题不会闪一下旧/新界面。
      await apply();
      await WidgetsBinding.instance.endOfFrame;
      await animation.forward();
      return true;
    } catch (_) {
      return false;
    } finally {
      try {
        entry?.remove();
      } catch (_) {}
      animation?.dispose();
      _busy = false;
    }
  }
}

/// 需要圆形换肤的区域；这里只注册作用域，不再截图或复制 [child]。
class CircleRevealScope extends StatefulWidget {
  final CircleRevealController controller;
  final Widget child;

  const CircleRevealScope({
    super.key,
    required this.controller,
    required this.child,
  });

  @override
  State<CircleRevealScope> createState() => _CircleRevealScopeState();
}

class _CircleRevealScopeState extends State<CircleRevealScope>
    with SingleTickerProviderStateMixin {
  @override
  void initState() {
    super.initState();
    widget.controller._state = this;
  }

  @override
  void dispose() {
    if (widget.controller._state == this) widget.controller._state = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => KeyedSubtree(
        key: widget.controller.boundaryKey,
        child: widget.child,
      );
}

class _CircleRevealPainter extends CustomPainter {
  final Offset origin;
  final double radius;
  final Color baseColor;
  final Color circleColor;

  const _CircleRevealPainter({
    required this.origin,
    required this.radius,
    required this.baseColor,
    required this.circleColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint()..color = baseColor,
    );
    if (radius > 0) {
      canvas.drawCircle(
        origin,
        radius,
        Paint()..color = circleColor,
      );
    }
  }

  @override
  bool shouldRepaint(_CircleRevealPainter old) =>
      old.origin != origin ||
      old.radius != radius ||
      old.baseColor != baseColor ||
      old.circleColor != circleColor;
}

/// 主题切换统一入口：点击按钮时传按钮中心的全局坐标与新模式。
///
/// - 减少动态或没有可用区域时直接换主题；
/// - 亮→暗为正向扩散，暗→亮为反向收回；
/// - 遮罩使用不透明的官方亮/暗底色，避免任何透明层或白屏。
Future<void> setThemeModeWithCircleReveal({
  required BuildContext context,
  required WidgetRef ref,
  required String mode,
  required Offset origin,
}) async {
  final reduceMotion = MediaQuery.of(context).disableAnimations;
  final brightness = MediaQuery.platformBrightnessOf(context);
  bool isDark(String v) =>
      v == 'dark' || (v == 'system' && brightness == Brightness.dark);
  final current = ref.read(settingsProvider).themeMode;
  final fromDark = isDark(current);
  final toDark = isDark(mode);
  final reverse = fromDark && !toDark;
  final dark = AppColors.dark.contentBg;
  final light = AppColors.light.contentBg;
  final baseColor = reverse ? light : (fromDark ? dark : light);
  final circleColor = reverse ? dark : (toDark ? dark : light);

  var animated = false;
  if (!reduceMotion && mode != current) {
    animated = await ref.read(circleRevealControllerProvider).reveal(
          globalOrigin: origin,
          reverse: reverse,
          baseColor: baseColor,
          circleColor: circleColor,
          apply: () => ref.read(settingsProvider.notifier).setThemeMode(mode),
        );
  }
  if (!animated) {
    await ref.read(settingsProvider.notifier).setThemeMode(mode);
  }
}
