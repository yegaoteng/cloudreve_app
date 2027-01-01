import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/i18n/app_localizations.dart';

/// 官方网页端上传头像时的「裁剪头像」对话框（1:1 复刻）：
/// 图片可拖动 / 双指缩放，中间固定圆形裁剪框，确定后导出圆形 PNG。
///
/// 不引入第三方裁剪库，直接用 dart:ui 的 PictureRecorder 按当前视图
/// 变换把原图绘制进圆形裁剪区，避免滚动列表与 WebView 的加载开销。
Future<Uint8List?> showAvatarCropDialog(
  BuildContext context,
  Uint8List bytes,
) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final image = frame.image;
  if (!context.mounted) {
    image.dispose();
    codec.dispose();
    return null;
  }
  return showDialog<Uint8List>(
    context: context,
    barrierDismissible: true,
    builder: (_) => AvatarCropDialog(image: image, sourceBytes: bytes),
  );
}

class AvatarCropDialog extends StatefulWidget {
  final ui.Image image;
  final Uint8List sourceBytes;

  const AvatarCropDialog({
    super.key,
    required this.image,
    required this.sourceBytes,
  });

  @override
  State<AvatarCropDialog> createState() => _AvatarCropDialogState();
}

class _AvatarCropDialogState extends State<AvatarCropDialog> {
  double _scale = 1;
  Offset _offset = Offset.zero;
  double _startScale = 1;
  Offset _startOffset = Offset.zero;
  Offset _startFocal = Offset.zero;
  bool _exporting = false;

  static const double _viewport = 300;
  static const int _outputSize = 512;

  /// 把原图按 cover 铺进 viewport 时的基准缩放。
  double _baseScale(double size) => (size / widget.image.width) >
          (size / widget.image.height)
      ? size / widget.image.width
      : size / widget.image.height;

  ui.Rect _dst(double size, Offset center) {
    final base = _baseScale(size);
    final s = base * _scale;
    return ui.Rect.fromCenter(
      center: center + _offset,
      width: widget.image.width * s,
      height: widget.image.height * s,
    );
  }

  Future<void> _confirm() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final out = _outputSize.toDouble();
      final k = out / _viewport;
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      final center = Offset(out / 2, out / 2);
      canvas.clipPath(ui.Path()
        ..addOval(ui.Rect.fromCircle(center: center, radius: out / 2)));
      final base = _baseScale(_viewport);
      final s = base * _scale * k;
      final dst = ui.Rect.fromCenter(
        center: center + _offset * k,
        width: widget.image.width * s,
        height: widget.image.height * s,
      );
      canvas.drawImageRect(
        widget.image,
        ui.Rect.fromLTWH(
            0, 0, widget.image.width.toDouble(), widget.image.height.toDouble()),
        dst,
        ui.Paint()..filterQuality = ui.FilterQuality.high,
      );
      final picture = recorder.endRecording();
      final result = await picture.toImage(_outputSize, _outputSize);
      final data =
          await result.toByteData(format: ui.ImageByteFormat.png);
      picture.dispose();
      result.dispose();
      if (data == null) throw StateError('头像导出失败');
      if (!mounted) return;
      Navigator.of(context).pop(Uint8List.fromList(data.buffer.asUint8List()));
    } catch (e) {
      if (mounted) {
        setState(() => _exporting = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('裁剪失败：$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Dialog(
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(l10n.t('裁剪头像'),
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w500)),
                ),
                IconButton(
                  tooltip: l10n.t('取消'),
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Center(
              child: SizedBox(
                width: _viewport,
                height: _viewport,
                child: GestureDetector(
                  onScaleStart: (d) {
                    _startScale = _scale;
                    _startOffset = _offset;
                    _startFocal = d.focalPoint;
                  },
                  onScaleUpdate: (d) {
                    setState(() {
                      _scale = (_startScale * d.scale).clamp(1.0, 4.0);
                      _offset = _startOffset + (d.focalPoint - _startFocal);
                    });
                  },
                  child: ClipRect(
                    child: CustomPaint(
                      painter: _AvatarCropPainter(
                        image: widget.image,
                        dst: _dst(_viewport,
                            const Offset(_viewport / 2, _viewport / 2)),
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n.t('取消')),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _exporting ? null : _confirm,
                  child: _exporting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(l10n.t('确定')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AvatarCropPainter extends CustomPainter {
  final ui.Image image;
  final ui.Rect dst;

  const _AvatarCropPainter({required this.image, required this.dst});

  @override
  void paint(ui.Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 6;
    canvas.drawImageRect(
      image,
      ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      dst,
      ui.Paint()..filterQuality = ui.FilterQuality.high,
    );
    // 圆形外压暗，突出裁剪区域。
    final dim = ui.Paint()..color = const Color(0x66000000);
    canvas.drawPath(
      ui.Path()
        ..addRect(ui.Rect.fromLTWH(0, 0, size.width, size.height))
        ..addOval(ui.Rect.fromCircle(center: center, radius: radius))
        ..fillType = ui.PathFillType.evenOdd,
      dim,
    );
    // 官方风格的白色虚线圆。
    final dash = ui.Paint()
      ..color = Colors.white
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 1.5;
    const dashCount = 90;
    for (var i = 0; i < dashCount; i += 2) {
      final start = i * 2 * 3.1415926535 / dashCount;
      final sweep = 2 * 3.1415926535 / dashCount;
      canvas.drawArc(ui.Rect.fromCircle(center: center, radius: radius), start,
          sweep, false, dash);
    }
    // 四角 L 形裁剪标记。
    final handle = ui.Paint()
      ..color = Colors.white.withAlpha(200)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 3;
    const arm = 22.0;
    final box = ui.Rect.fromCircle(center: center, radius: radius);
    for (final dx in <double>[-1, 1]) {
      for (final dy in <double>[-1, 1]) {
        final p = Offset(center.dx + dx * box.width / 2 * 0.72,
            center.dy + dy * box.height / 2 * 0.72);
        canvas.drawLine(p, Offset(p.dx + dx * arm, p.dy), handle);
        canvas.drawLine(p, Offset(p.dx, p.dy + dy * arm), handle);
      }
    }
  }

  @override
  bool shouldRepaint(_AvatarCropPainter old) =>
      old.dst != dst || old.image != image;
}
