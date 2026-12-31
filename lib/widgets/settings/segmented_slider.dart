import 'package:flutter/material.dart';

/// 图 1 所示的分段滑块：黑色胶囊通过 `translateX(0) → translateX(100%)`
/// 左右移动（Flutter 里用 AnimatedSlide 的 offset 按自身宽度百分比位移），
/// 白色圆角选中块跟随，未选中项为灰字。
class SegmentedSlider extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  /// 移动动画时长。
  final Duration duration;

  const SegmentedSlider({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.duration = const Duration(milliseconds: 420),
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final segment = width / labels.length;
        const height = 58.0;
        return Container(
          height: height,
          width: width,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(height / 2),
            border: Border.all(color: const Color(0xFFECECEC), width: 2),
            boxShadow: const [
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
              // 黑色滑块：offset=1 即 translateX(100%)。
              AnimatedSlide(
                offset: Offset(index.toDouble(), 0),
                duration: duration,
                curve: Curves.easeOutCubic,
                child: SizedBox(
                  width: segment,
                  height: height,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(height / 2),
                    ),
                  ),
                ),
              ),
              // 白色圆形选中块，与黑色滑块同步左右移动。
              AnimatedSlide(
                offset: Offset(index.toDouble(), 0),
                duration: duration,
                curve: Curves.easeOutCubic,
                child: SizedBox(
                  width: segment,
                  height: height,
                  child: Center(
                    child: Container(
                      width: segment * 0.78,
                      height: height - 16,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(height / 2),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        labels[index],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // 未选中项文字 + 点击热区。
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
                          child: Text(
                            labels[i],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: i == index
                                  ? Colors.transparent
                                  : const Color(0xFF9A9A9A),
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
