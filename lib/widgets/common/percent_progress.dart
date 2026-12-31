import 'package:flutter/material.dart';

import '../../core/i18n/app_localizations.dart';

/// 加载进度：圆环 + 中间百分比文字（图片 / 视频共用）。
///
/// [progress] 为 0~1；为 null 时显示不确定圆环与"加载中"。
/// [spinner] 为 true 时圆环一直转（不画进度弧），仅用文字显示百分比。
class PercentProgress extends StatelessWidget {
  final double? progress;
  final Color color;

  /// 是否使用不确定转圈（视频加载用）。
  final bool spinner;

  const PercentProgress({
    super.key,
    required this.progress,
    this.color = Colors.white,
    this.spinner = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = progress;
    final percent = p == null ? null : (p.clamp(0.0, 1.0) * 100).toInt();
    return Center(
      child: SizedBox(
        width: 64,
        height: 64,
        child: Stack(
          alignment: Alignment.center,
          children: [
            CircularProgressIndicator(
              value: spinner ? null : p?.clamp(0.0, 1.0),
              color: color,
              strokeWidth: 3,
            ),
            Text(
              percent == null
                  ? AppLocalizations.of(context).t('加载中')
                  : '$percent%',
              style: TextStyle(
                fontSize: percent == null ? 11 : 14,
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
