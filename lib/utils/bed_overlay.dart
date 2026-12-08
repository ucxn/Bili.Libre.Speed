import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/services.dart' show DeviceOrientation;
import 'package:flutter/widgets.dart';

/// 独立于底层旋转策略的二选一叠加层（关闭为 0，热路径仅一次整型判零）：
/// - 0：关闭
/// - 1 / 2 / 3：画面旋转（阳奉阴违）顺时针 90° / 180° / 270°
/// - 5 / 6 / 7：底层方向映射 +90° / +180° / +270°（5 右侧躺，7 左侧躺）
abstract final class BedOverlay {
  static final ValueNotifier<int> canvasTurns = ValueNotifier<int>(0);
  static int mapShift = 0;

  static void sync(int mode) {
    final turns = mode > 0 && mode < 4 ? mode : 0;
    if (turns != canvasTurns.value) {
      canvasTurns.value = turns;
    }
    mapShift = mode > 4 && mode < 8 ? mode - 4 : 0;
  }

  /// 根界面包装：0 时直接返回原树，零多余节点；非 0 时先转画布与安全边距，
  /// 再在旋转后的上下文内执行下游 builder，避免下游读到未旋转尺寸。
  static Widget wrap(
    BuildContext context,
    TransitionBuilder next,
    Widget? child,
  ) => ValueListenableBuilder<int>(
    valueListenable: canvasTurns,
    builder: (context, turns, _) {
      if (turns == 0) return next(context, child);
      final mq = MediaQuery.of(context);
      return RotatedBox(
        quarterTurns: turns,
        child: MediaQuery(
          data: mq.copyWith(
            size: turns == 2 ? mq.size : mq.size.flipped,
            padding: _rotateInsets(mq.padding, turns),
            viewPadding: _rotateInsets(mq.viewPadding, turns),
            viewInsets: _rotateInsets(mq.viewInsets, turns),
          ),
          child: Builder(
            builder: (rotatedContext) => next(rotatedContext, child),
          ),
        ),
      );
    },
  );

  static EdgeInsets _rotateInsets(EdgeInsets e, int turns) => switch (turns) {
    1 => EdgeInsets.fromLTRB(e.top, e.right, e.bottom, e.left),
    2 => EdgeInsets.fromLTRB(e.right, e.bottom, e.left, e.top),
    _ => EdgeInsets.fromLTRB(e.bottom, e.left, e.top, e.right),
  };

  /// 底层方向映射启用时，对系统建议旋转方向（0/1/2/3）做纯角度平移
  static int shiftRotation(int rotation) {
    final shift = mapShift;
    return shift == 0 ? rotation : (rotation + shift) & 3;
  }

  /// 底层方向映射启用时，对应用重力传感器方向做纯角度平移
  static DeviceOrientation shiftDeviceOrientation(
    DeviceOrientation orientation,
  ) {
    final shift = mapShift;
    return shift == 0
        ? orientation
        : DeviceOrientation.values[(orientation.index + shift) & 3];
  }
}