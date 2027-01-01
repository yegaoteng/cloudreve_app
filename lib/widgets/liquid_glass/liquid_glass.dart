import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/settings_provider.dart';

/// 液体玻璃 UI 开关（原版 / 液态玻璃）。
final uiStyleLiquidProvider = Provider<bool>((ref) =>
    ref.watch(settingsProvider.select((s) => s.uiStyle == 'liquid')));

/// 全局光源坐标：按下任意一块玻璃时，附近玻璃按距离线性衰减被照亮。
/// 对齐文档「光照互通」：受光层朝向光源、距离线性衰减。
final ValueNotifier<Offset?> liquidLightSource = ValueNotifier<Offset?>(null);

/// 弹簧曲线：`springEase(t) = 1 − e^(−5t)·cos(9t)`，500ms 一个过冲周期。
class SpringCurve extends Curve {
  const SpringCurve();
  @override
  double transform(double t) => 1 - math.exp(-5 * t) * math.cos(9 * t);
}

/// 液态玻璃表面。
///
/// 参考 Liquid Glass Web 的三行原理在 Flutter 侧的等效实现：
/// 1. 折射/玻璃感：BackdropFilter 实时模糊 + 白色 tint + 边缘 SDF 风格高光环
///    （中心平坦、边缘一圈强烈弯曲，附 RGB 边缘色散）；
/// 2. 果冻：按下 scale(1.05, 0.93) 压扁下陷 + 反侧 transform-origin 局部鼓出，
///    松手 500ms 弹簧回弹（SpringCurve）；
/// 3. 光照：按下触发体积光核（radial-gradient、screen 混合），并广播光源让
///    附近玻璃的受光层按距离线性衰减增亮。
class LiquidGlass extends ConsumerStatefulWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final Color? baseColor;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final double blur;

  /// 是否启用果冻按压与弹簧回弹。
  final bool jelly;

  /// 光照互通半径（px）。
  final double lightRadius;

  const LiquidGlass({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(999)),
    this.baseColor,
    this.onTap,
    this.padding,
    this.blur = 12,
    this.jelly = true,
    this.lightRadius = 460,
  });

  @override
  ConsumerState<LiquidGlass> createState() => _LiquidGlassState();
}

class _LiquidGlassState extends ConsumerState<LiquidGlass>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spring = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );
  bool _pressed = false;
  double _lit = 0;

  @override
  void dispose() {
    _spring.dispose();
    super.dispose();
  }

  void _emitLight() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    liquidLightSource.value = box.localToGlobal(box.size.center(Offset.zero));
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (liquidLightSource.value != null) liquidLightSource.value = null;
    });
  }

  void _onTapDown(TapDownDetails _) {
    if (!widget.jelly) return;
    _spring.forward(from: 0);
    setState(() => _pressed = true);
    _emitLight();
  }

  void _onTapUp(TapUpDetails _) {
    if (!_pressed) return;
    setState(() => _pressed = false);
    _spring.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(settingsProvider.select((s) => s.uiStyle == 'liquid'));
    if (!enabled) {
      return _content(context, glass: false);
    }
    final base = widget.baseColor;

    return ValueListenableBuilder<Offset?>(
      valueListenable: liquidLightSource,
      builder: (context, source, _) {
        // 受光层：距离线性衰减，光源方向决定高光圆心。
        double lit = 0;
        Alignment litAt = Alignment.center;
        final src = source;
        if (src != null) {
          final box = context.findRenderObject() as RenderBox?;
          if (box != null && box.hasSize) {
            final center = box.localToGlobal(box.size.center(Offset.zero));
            final d = (center - src).distance;
            lit = (1 - d / widget.lightRadius).clamp(0.0, 1.0);
            final local = box.globalToLocal(src);
            litAt = Alignment(
              ((local.dx / box.size.width) * 2 - 1).clamp(-1.0, 1.0),
              ((local.dy / box.size.height) * 2 - 1).clamp(-1.0, 1.0),
            );
          }
        }
        _lit = lit;
        return AnimatedBuilder(
          animation: _spring,
          builder: (context, _) {
            final t = _spring.value;
            final spring = const SpringCurve().transform(t);
            // 果冻压扁 + 松手回弹：1.05/0.93 → 1.0/1.0，一个过冲周期。
            final resting = t == 0 || t == 1;
            final sx = _pressed ? 1.05 : (resting ? 1.0 : (1 + (spring - 1) * 0.05));
            final sy = _pressed ? 0.93 : (resting ? 1.0 : (1 + (spring - 1) * -0.07));
            return Transform(
              transform: Matrix4.diagonal3Values(sx, sy, 1.0),
              alignment: Alignment.center,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTapDown: _onTapDown,
                onTapUp: _onTapUp,
                onTapCancel: () {
                  if (!_pressed) return;
                  setState(() => _pressed = false);
                  _spring.forward(from: 0);
                },
                onTap: widget.onTap,
                child: ClipRRect(
                  borderRadius: widget.borderRadius,
                  child: BackdropFilter(
                    filter: ImageFilter.blur(
                        sigmaX: widget.blur, sigmaY: widget.blur),
                    child: CustomPaint(
                      painter: _GlassPainter(
                        radius: widget.borderRadius.topLeft.x,
                        color: base,
                        lit: _lit,
                        litAt: litAt,
                        volume: _pressed ? 1.0 : (1 - spring).abs(),
                      ),
                      child: _content(context, glass: true),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _content(BuildContext context, {required bool glass}) {
    final child = widget.padding == null
        ? widget.child
        : Padding(padding: widget.padding!, child: widget.child);
    if (glass || widget.onTap == null) return child;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: widget.onTap,
      child: child,
    );
  }
}

/// 玻璃本体绘制：白 tint、底部内阴影、SDF 风格边缘折射环与 RGB 色散、
/// 朝向光源的受光层、按下时的体积光核。
class _GlassPainter extends CustomPainter {
  final double radius;
  final Color? color;
  final double lit;
  final Alignment litAt;
  final double volume;

  const _GlassPainter({
    required this.radius,
    this.color,
    required this.lit,
    required this.litAt,
    required this.volume,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    // 通透磨砂：极淡白 tint（不带任何主题色），底部略厚形成玻璃质感。
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withAlpha(20),
            Colors.white.withAlpha(10),
            Colors.white.withAlpha(30),
          ],
        ).createShader(rect),
    );

    // SDF 风格边缘折射环：中心平坦，边缘一圈强烈弯曲，附 RGB 色散。
    for (var i = 0; i < 3; i++) {
      final inset = 1.5 + i * 2.2;
      final edge = RRect.fromRectAndRadius(
        rect.deflate(inset),
        Radius.circular(math.max(0, radius - inset)),
      );
      final chroma = [
        const Color(0x66FF6B6B),
        const Color(0x666BE7FF),
        const Color(0x66FFE36B),
      ][i];
      canvas.drawRRect(
        edge,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = chroma.withAlpha((52 - i * 12).clamp(0, 255))
          ..maskFilter =
              const MaskFilter.blur(BlurStyle.normal, 1.1),
      );
    }
    // 顶部高光条 + 底部内阴影。
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withAlpha(105),
    );

    // 受光层：radial-gradient 圆心朝向光源，强度按距离线性衰减。
    if (lit > 0) {
      final cx = size.width * (litAt.x + 1) / 2;
      final cy = size.height * (litAt.y + 1) / 2;
      final grad = RadialGradient(
        center: litAt,
        radius: 0.9,
        colors: [
          Colors.white.withAlpha((220 * lit).toInt()),
          Colors.white.withAlpha((60 * lit).toInt()),
          Colors.transparent,
        ],
        stops: const [0, 0.4, 1],
      );
      canvas.drawRRect(
        rrect,
        Paint()
          ..shader = grad.createShader(
              Rect.fromCircle(center: Offset(cx, cy), radius: size.width)),
      );
    }

    // 体积光核：从整个轮廓涌出（按下时播放），screen 混合近似为叠加白光。
    if (volume > 0.01) {
      final glow = RadialGradient(
        colors: [
          Colors.white.withAlpha((70 * volume).toInt()),
          Colors.transparent,
        ],
      );
      canvas.drawRRect(
        rrect.inflate(2),
        Paint()
          ..shader = glow.createShader(rect)
          ..blendMode = BlendMode.screen,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GlassPainter old) =>
      old.lit != lit || old.volume != volume || old.color != color;
}

/// 通透磨砂透光表面：液态玻璃 UI 下给布局、卡片、菜单、弹窗统一铺底。
///
/// 只做实时模糊 + 极淡白 tint + 边缘高光，不带任何主题色；
/// 原版 UI 下直接返回 [child]，不改变原有外观。
class FrostedSurface extends ConsumerWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final double blur;

  /// 背景不透明度（0~255 的 alpha 值）。
  final int alpha;

  /// 是否绘制白色边缘高光（铺满整块的布局底板可关掉）。
  final bool bordered;

  /// 只铺稳定的半透明底色、不做实时背景模糊。
  ///
  /// 滚动列表里每一行的 BackdropFilter 会随列表滚动重新合成 layer，
  /// 采样不到下方背景图时会整行变透明只剩边框；列表类表面用 tintOnly
  /// 保证滚动时底色恒定，磨砂感由外层统一的背景层提供。
  final bool tintOnly;

  const FrostedSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
    this.blur = 20,
    this.alpha = 34,
    this.bordered = true,
    this.tintOnly = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(uiStyleLiquidProvider)) return child;
    final decoration = BoxDecoration(
      color: Colors.white.withAlpha(alpha),
      borderRadius: borderRadius,
      // 文件边框统一为纯白，与原版网页端卡片描边一致。
      border: bordered ? Border.all(color: Colors.white, width: 1) : null,
      boxShadow: [
        BoxShadow(
          color: Colors.black.withAlpha(18),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ],
    );
    if (tintOnly) {
      return ClipRRect(
        borderRadius: borderRadius,
        child: Container(decoration: decoration, child: child),
      );
    }
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(decoration: decoration, child: child),
      ),
    );
  }
}

/// 磨砂透光开关：液态玻璃 UI 下轨道与滑块都透出背景；原版 UI 仍用系统 SwitchListTile。
class LiquidSwitchTile extends ConsumerWidget {
  final Widget title;
  final Widget? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool dense;
  final EdgeInsetsGeometry contentPadding;

  /// 原版 UI 下传给系统 SwitchListTile 的激活色。
  final Color? activeColor;

  const LiquidSwitchTile({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.dense = true,
    this.contentPadding = EdgeInsets.zero,
    this.activeColor,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(uiStyleLiquidProvider)) {
      return SwitchListTile(
        dense: dense,
        contentPadding: contentPadding,
        title: title,
        subtitle: subtitle,
        value: value,
        activeColor: activeColor,
        onChanged: onChanged,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: contentPadding,
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DefaultTextStyle(
                  style: TextStyle(
                      fontSize: 13, color: scheme.onSurface),
                  child: title,
                ),
                if (subtitle != null)
                  DefaultTextStyle(
                    style: TextStyle(
                        fontSize: 10, color: scheme.onSurfaceVariant),
                    child: subtitle!,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _FrostedSwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _FrostedSwitch extends StatefulWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const _FrostedSwitch({required this.value, required this.onChanged});

  @override
  State<_FrostedSwitch> createState() => _FrostedSwitchState();
}

class _FrostedSwitchState extends State<_FrostedSwitch>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    value: widget.value ? 1 : 0,
  );

  @override
  void didUpdateWidget(covariant _FrostedSwitch old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) {
      widget.value ? _controller.forward() : _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: () => widget.onChanged(!widget.value),
      child: SizedBox(
        width: 52,
        height: 30,
        child: FrostedSurface(
          borderRadius: BorderRadius.circular(15),
          blur: 12,
          alpha: widget.value ? 90 : 36,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = Curves.easeOutCubic.transform(_controller.value);
              return Stack(
                children: [
                  // 选中时的极淡主色提示（仍是通透磨砂，不是实色块）。
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.primary.withAlpha((30 * t).toInt()),
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 3 + t * 22,
                    top: 3,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(225),
                        shape: BoxShape.circle,
                        boxShadow: const [
                          BoxShadow(
                              color: Colors.black26,
                              blurRadius: 6,
                              offset: Offset(0, 2))
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
