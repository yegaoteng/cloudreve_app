import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// 立即出水波纹的点击区域。
///
/// 只要给 [InkWell] 设置了 `onDoubleTap`，点击就必须等手势竞技场结算
/// （双击超时，约 300ms）才会触发 `onTapDown`，墨水扩散因此明显滞后；
/// 没设双击的按钮则立刻扩散，手感不一致。
///
/// 这里把水波纹改成监听 PointerDown 后直接画到最近的 [Material] 上。
/// 点击 / 双击 / 长按在 [Listener] 层自行识别（[GestureDetector] 只保留长按）：
/// - 双击窗口放宽到 450ms，比系统默认的 300ms 更适合手指操作；
/// - 第一次点击先挂起，确认不是双击后才派发 [onTap]。
///   这样「单击选中、双击打开」的卡片不会因为第一次点击立刻进入多选态，
///   导致父组件把 [onDoubleTap] 置空、双击永远打不开预览。
class InstantInk extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onLongPress;

  /// 长按时是否触发系统反馈（震动 / 提示音），与 [InkWell] 的默认行为一致。
  final bool enableFeedback;

  /// 是否绘制水波纹。无需墨水反馈的场景可关闭，避免 Material 上的
  /// InkFeature ticker 与 Hero 等立即销毁页面的动画冲突。
  final bool enableSplash;

  const InstantInk({
    super.key,
    required this.child,
    this.onTap,
    this.onDoubleTap,
    this.onLongPress,
    this.enableFeedback = true,
    this.enableSplash = true,
  });

  @override
  State<InstantInk> createState() => _InstantInkState();
}

/// 两次点击之间允许的最大间隔。
const Duration _doubleTapWindow = Duration(milliseconds: 450);

/// 两次点击之间允许的最大位移（逻辑像素）。
const double _doubleTapSlop = 100.0;

class _TapInfo {
  final DateTime time;
  final Offset position;

  const _TapInfo(this.time, this.position);
}

class _InstantInkState extends State<InstantInk> {
  InteractiveInkFeature? _splash;

  /// 按下位置：移动超过滑动阈值就取消水波纹（避免滚动时留下水花）。
  Offset? _downPosition;
  bool _dragged = false;
  bool _longPressed = false;

  /// 挂起的单击：等双击窗口过去才派发。
  Timer? _pendingTap;
  _TapInfo? _lastTap;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _handlePointerDown,
      onPointerMove: _handlePointerMove,
      onPointerUp: _handlePointerUp,
      onPointerCancel: (_) {
        _cancelSplash();
        _cancelPendingTap();
        _lastTap = null;
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // 长按仍交给 GestureDetector；点击 / 双击由下面的 Pointer 事件识别。
        onLongPress: widget.onLongPress == null ? null : _handleLongPress,
        child: widget.child,
      ),
    );
  }

  void _handleLongPress() {
    _longPressed = true;
    _cancelPendingTap();
    _lastTap = null;
    if (widget.enableFeedback) {
      Feedback.forLongPress(context);
    }
    widget.onLongPress?.call();
  }

  @override
  void dispose() {
    _cancelPendingTap();
    _cancelSplash();
    super.dispose();
  }

  void _handlePointerDown(PointerDownEvent event) {
    _cancelSplash();
    _dragged = false;
    _longPressed = false;
    // 即使不画水波纹也要记录按下位置：拖动识别依赖它。
    _downPosition = event.position;
    if (!widget.enableSplash) return;
    final material = Material.maybeOf(context);
    final box = context.findRenderObject();
    if (material == null || box is! RenderBox || !box.hasSize) return;
    _splash = Theme.of(context).splashFactory.create(
          controller: material,
          referenceBox: box,
          position: box.globalToLocal(event.position),
          // 与 InkWell 的取色逻辑保持一致。
          color: Theme.of(context).splashColor,
          textDirection: Directionality.of(context),
          containedInkWell: true,
          rectCallback: () => Offset.zero & box.size,
        );
  }

  void _handlePointerMove(PointerMoveEvent event) {
    final down = _downPosition;
    if (down == null) return;
    if ((event.position - down).distance <= kTouchSlop) return;
    _downPosition = null;
    _dragged = true;
    _cancelPendingTap();
    _lastTap = null;
    _cancelSplash();
  }

  void _handlePointerUp(PointerUpEvent event) {
    _confirmSplash();
    if (_dragged || _longPressed) return;

    // 没有双击回调时立即派发单击（例如多选状态下的卡片）。
    if (widget.onDoubleTap == null) {
      _cancelPendingTap();
      _lastTap = null;
      widget.onTap?.call();
      return;
    }

    final now = DateTime.now();
    final last = _lastTap;
    if (last != null &&
        now.difference(last.time) <= _doubleTapWindow &&
        (event.position - last.position).distance <= _doubleTapSlop) {
      // 第二次点击：取消挂起的单击，直接打开。
      _cancelPendingTap();
      _lastTap = null;
      widget.onDoubleTap!.call();
      return;
    }

    _lastTap = _TapInfo(now, event.position);
    _pendingTap = Timer(_doubleTapWindow, () {
      _pendingTap = null;
      _lastTap = null;
      if (mounted) widget.onTap?.call();
    });
  }

  void _cancelPendingTap() {
    _pendingTap?.cancel();
    _pendingTap = null;
  }

  void _confirmSplash() {
    _downPosition = null;
    _splash?.confirm();
    _splash = null;
  }

  void _cancelSplash() {
    _splash?.cancel();
    _splash = null;
  }
}
