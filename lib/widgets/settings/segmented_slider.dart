import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../liquid_glass/liquid_glass.dart';

/// 图 1 所示的分段滑块：黑色胶囊通过 `translateX(0) → translateX(100%)`
/// 左右移动（Flutter 里用 AnimatedSlide 的 offset 按自身宽度百分比位移）。
///
/// 与早期版本的区别：**文字固定不动**，只变颜色；滑块是纯色胶囊，
/// 通过顶部高光 / 底部内阴影 / 外阴影做出层次感；开启液态玻璃 UI 时
/// 滑块换成玻璃表面（实时模糊 + 边缘折射环 + 果冻弹簧）。
class SegmentedSlider extends ConsumerWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final Duration duration;

  const SegmentedSlider({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.duration = const Duration(milliseconds: 420),
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final liquid = ref.watch(uiStyleLiquidProvider);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final segment = width / labels.length;
        const height = 58.0;
        final scheme = Theme.of(context).colorScheme;
        return Container(
          height: height,
          width: width,
          decoration: BoxDecoration(
            color: liquid ? scheme.surface.withAlpha(180) : Colors.white,
            borderRadius: BorderRadius.circular(height / 2),
            border: Border.all(
                color: liquid
                    ? scheme.outlineVariant
                    : const Color(0xFFECECEC),
                width: liquid ? 1 : 2),
            boxShadow: liquid
                ? null
                : const [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 18,
                      offset: Offset(0, 6),
                    ),
                  ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              // 纯色滑块：offset=1 即 translateX(100%)；文字不跟随移动。
              AnimatedSlide(
                offset: Offset(index.toDouble(), 0),
                duration: duration,
                curve: Curves.easeOutCubic,
                child: SizedBox(
                  width: segment,
                  height: height,
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: liquid
                        ? LiquidGlass(
                            baseColor: scheme.primary,
                            onTap: () => onChanged(index),
                            child: const SizedBox.expand(),
                          )
                        : _SolidThumb(color: scheme.primary),
                  ),
                ),
              ),
              // 固定文字层：每个位置都有字，只有颜色随选中态渐变。
              Row(
                children: [
                  for (var i = 0; i < labels.length; i++)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(i),
                      child: SizedBox(
                        width: segment,
                        height: height,
                        child: Center(
                          child: AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOut,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: i == index
                                  ? (liquid
                                      ? scheme.onPrimary
                                      : Colors.white)
                                  : const Color(0xFF8C8C8C),
                            ),
                            child: Text(
                              labels[i],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 纯色胶囊：顶部高光、底部内阴影、外阴影形成层次（非渐变的纯色面）。
class _SolidThumb extends StatelessWidget {
  final Color color;
  const _SolidThumb({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: color.withAlpha(90),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
          const BoxShadow(
            color: Colors.black26,
            blurRadius: 6,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Stack(
        children: [
          // 顶部高光条
          Positioned(
            left: 12,
            right: 12,
            top: 3,
            height: 1.4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  Colors.white.withAlpha(0),
                  Colors.white.withAlpha(120),
                  Colors.white.withAlpha(0),
                ]),
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ),
          // 底部内阴影
          Positioned(
            left: 6,
            right: 6,
            bottom: 2,
            height: 8,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black.withAlpha(45)],
                ),
                borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(20)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
