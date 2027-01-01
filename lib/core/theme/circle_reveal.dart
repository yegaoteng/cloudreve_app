import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/settings_provider.dart';

/// 「圆形扩散换肤」在 Flutter 侧的等效实现。
///
/// 参考原理：点击按钮时先给旧主题截一张图，换好新主题，再让新页面用
/// 圆形裁剪（等效 `clip-path: circle()`）从按钮中心长大，半径长到按钮离
/// 最远屏幕角的距离正好盖满；换回去时反过来，旧页面的圆收回按钮。
///
/// - 时长 600ms，缓动 `cubic-bezier(0.4, 0, 0.2, 1)`（Flutter 的
///   [Curves.fastOutSlowIn] 即该曲线，这里显式写出便于对照）；
/// - 只作用于传入 [CircleRevealScope] 的区域，其他区域（弹窗、提示条等）
///   不受影响，等效「只改传入区域的 data-theme」；
/// - 减少动态、截图失败、动画出错时直接换主题，并且最终一定会清掉覆盖层，
///   保证内容始终可见。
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

  /// 执行一次圆形扩散/收回；返回 false 表示调用方应直接切换主题。
  Future<bool> reveal({
    required Offset globalOrigin,
    required bool reverse,
    required Future<void> Function() apply,
  }) async {
    final state = _state;
    if (state == null || !state.mounted || _busy) return false;
    _busy = true;
    ui.Image? image;
    try {
      final ctx = boundaryKey.currentContext;
      if (ctx == null) return false;
      final render = ctx.findRenderObject();
      if (render is! RenderBox || !render.hasSize) return false;
      final pixelRatio = MediaQuery.devicePixelRatioOf(ctx);
      final boundary = render as RenderRepaintBoundary;
      final ui.Image captured = await boundary.toImage(pixelRatio: pixelRatio);
      image = captured;
      final origin = render.globalToLocal(globalOrigin);
      final size = render.size;
      final corners = <Offset>[
        Offset.zero,
        Offset(size.width, 0),
        Offset(0, size.height),
        Offset(size.width, size.height),
      ];
      var maxRadius = 0.0;
      for (final corner in corners) {
        final d = (corner - origin).distance;
        if (d > maxRadius) maxRadius = d;
      }

      // 先把旧主题截图铺好（等效 ::view-transition-old(root)），
      // 再换主题，最后跑圆形裁剪动画，避免中间闪一下新主题。
      state.prepare(
        image: captured,
        scale: pixelRatio,
        origin: origin,
        maxRadius: maxRadius,
        reverse: reverse,
      );
      await apply();
      await WidgetsBinding.instance.endOfFrame;
      await state.animate(reverse: reverse);
      return true;
    } catch (_) {
      return false;
    } finally {
      // 无论成功、失败还是脚本没执行完，都恢复成正常内容，保证可见。
      _state?.clear();
      image?.dispose();
      _busy = false;
    }
  }
}

/// 需要圆形换肤的区域；[child] 之外的一切都不参与截图与裁剪。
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
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: circleRevealDuration,
  );

  ui.Image? _image;
  double _scale = 1;
  Offset _origin = Offset.zero;
  double _radius = 0;
  double _maxRadius = 0;
  bool _reverse = false;

  @override
  void initState() {
    super.initState();
    widget.controller._state = this;
  }

  @override
  void dispose() {
    if (widget.controller._state == this) widget.controller._state = null;
    _controller.dispose();
    super.dispose();
  }

  /// 摆好过渡初始态：正向半径 0（新主题被裁掉），反向满半径（旧截图盖住）。
  void prepare({
    required ui.Image image,
    required double scale,
    required Offset origin,
    required double maxRadius,
    required bool reverse,
  }) {
    if (!mounted) return;
    _controller.stop();
    setState(() {
      _image = image;
      _scale = scale;
      _origin = origin;
      _maxRadius = maxRadius;
      _reverse = reverse;
      _radius = reverse ? maxRadius : 0;
    });
  }

  /// 600ms 圆形长大 / 收回，缓动 cubic-bezier(0.4, 0, 0.2, 1)。
  Future<void> animate({required bool reverse}) async {
    if (!mounted || _image == null) return;
    final begin = _radius;
    final end = reverse ? 0.0 : _maxRadius;
    final tween = Tween<double>(begin: begin, end: end);
    _controller.reset();
    final curved = CurvedAnimation(parent: _controller, curve: circleRevealCurve);
    void listener() {
      if (!mounted) return;
      setState(() => _radius = tween.evaluate(curved));
    }

    _controller.addListener(listener);
    try {
      await _controller.forward();
    } finally {
      _controller.removeListener(listener);
      curved.dispose();
    }
  }

  void clear() {
    if (!mounted) return;
    if (_image == null && _radius == 0) return;
    setState(() {
      _image = null;
      _radius = 0;
      _maxRadius = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      key: widget.controller.boundaryKey,
      child: _image == null ? widget.child : _stack(),
    );
  }

  Widget _stack() {
    final image = _image!;
    final screenshot = Positioned.fill(
      child: RawImage(
        image: image,
        scale: _scale,
        fit: BoxFit.fill,
      ),
    );
    final live = Positioned.fill(child: widget.child);
    // 正向：旧截图铺底，新主题从按钮中心长大盖满；
    // 反向：新主题铺底，旧主题的圆收回按钮。
    final Widget base = _reverse ? live : screenshot;
    final Widget reveal = _reverse ? screenshot : live;
    return Stack(
      fit: StackFit.expand,
      children: [
        base,
        ClipPath(
          clipper: _CircleClipper(center: _origin, radius: _radius),
          child: reveal,
        ),
      ],
    );
  }
}

class _CircleClipper extends CustomClipper<Path> {
  final Offset center;
  final double radius;

  const _CircleClipper({required this.center, required this.radius});

  @override
  Path getClip(Size size) => Path()
    ..addOval(Rect.fromCircle(center: center, radius: radius < 0 ? 0 : radius));

  @override
  bool shouldReclip(covariant _CircleClipper old) =>
      old.center != center || old.radius != radius;
}

/// 主题切换统一入口：点击按钮时传按钮中心的全局坐标与新模式。
///
/// - 减少动态（[MediaQueryData.disableAnimations]）或没有可用区域时直接换主题；
/// - 亮→暗为正向扩散，暗→亮为反向收回；
/// - 任何异常都由 [CircleRevealController.reveal] 兜底为直接切换。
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
  final reverse = isDark(current) && !isDark(mode);

  var animated = false;
  if (!reduceMotion && mode != current) {
    animated = await ref.read(circleRevealControllerProvider).reveal(
          globalOrigin: origin,
          reverse: reverse,
          apply: () =>
              ref.read(settingsProvider.notifier).setThemeMode(mode),
        );
  }
  if (!animated) {
    await ref.read(settingsProvider.notifier).setThemeMode(mode);
  }
}
