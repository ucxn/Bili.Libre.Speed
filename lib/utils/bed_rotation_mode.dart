import 'dart:async' show unawaited;

import 'package:PiliBro/plugin/pl_player/utils/orientation_platform.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/widgets.dart';

/// 90° 侧躺被窝模式独立模块（两种互斥实现，关闭时热路径仅一次整型判零）：
/// - 模式 5（旋转模式）：阳奉阴违 90° 画布旋转，零传感器，仅在根部旋转界面与安全边距并映射方向请求；
/// - 模式 6（映射模式）：原生 90° 方向重映射，由 Android 侧低频朝向监听直接平移 ±90° 下发原生方向。
abstract final class BedRotationMode {
  /// 旋转模式画布圈数：0 关，3 左侧躺（逆时针 90°），1 右侧躺（顺时针 90°）
  static final ValueNotifier<int> canvasTurns = ValueNotifier<int>(0);

  /// 映射模式原生角度偏移：0 关，90 左侧躺，270 右侧躺
  static int _nativeMapOffset = 0;

  static bool get isCanvasActive => canvasTurns.value != 0;
  static bool get isNativeMapActive => _nativeMapOffset != 0;

  /// 由被窝模式调度器在启动、时段切换、深浅切换或改设置时调用（低频路径）
  /// side: 0 左侧躺（左耳贴枕），1 右侧躺（右耳贴枕）
  /// 返回 true 表示状态发生变化，调用方应重新下发一次窗口方向
  static bool sync({
    required int bedMode,
    required bool active,
    required int side,
  }) {
    final nextTurns = bedMode == 5 && active ? (side == 0 ? 3 : 1) : 0;
    final nextOffset = bedMode == 6 && active ? (side == 0 ? 90 : 270) : 0;
    final changed =
        nextTurns != canvasTurns.value || nextOffset != _nativeMapOffset;
    if (nextTurns != canvasTurns.value) {
      canvasTurns.value = nextTurns;
    }
    if (nextOffset != _nativeMapOffset) {
      _nativeMapOffset = nextOffset;
      unawaited(OrientationPlatform.setBedMapOffset(nextOffset));
    }
    return changed;
  }

  /// 根界面包装：关闭时零多余节点，仅开启旋转模式时挂一层 RotatedBox 并轮换安全边距
  static Widget wrap(BuildContext context, Widget child) =>
      ValueListenableBuilder<int>(
        valueListenable: canvasTurns,
        child: child,
        builder: (context, turns, inner) {
          if (turns == 0) return inner!;
          final mq = MediaQuery.of(context);
          return RotatedBox(
            quarterTurns: turns,
            child: MediaQuery(
              data: mq.copyWith(
                size: Size(mq.size.height, mq.size.width),
                padding: _rotateInsets(mq.padding, turns),
                viewPadding: _rotateInsets(mq.viewPadding, turns),
                viewInsets: _rotateInsets(mq.viewInsets, turns),
              ),
              child: inner!,
            ),
          );
        },
      );

  static EdgeInsets _rotateInsets(EdgeInsets e, int turns) => turns == 1
      ? EdgeInsets.fromLTRB(e.bottom, e.left, e.top, e.right)
      : EdgeInsets.fromLTRB(e.top, e.right, e.bottom, e.left);

  /// 旋转模式启用时，把应用请求的「有效方向」逆向换算成传给 Android 系统的物理方向
  static int transformAndroidRequest(int value) {
    final turns = canvasTurns.value;
    if (turns == 0) return value;
    if (turns == 3) {
      return switch (value) {
        AndroidRequestedOrientation.portrait =>
          AndroidRequestedOrientation.landscape,
        AndroidRequestedOrientation.reverseLandscape =>
          AndroidRequestedOrientation.portrait,
        AndroidRequestedOrientation.reversePortrait =>
          AndroidRequestedOrientation.reverseLandscape,
        AndroidRequestedOrientation.landscape =>
          AndroidRequestedOrientation.reversePortrait,
        AndroidRequestedOrientation.sensorPortrait =>
          AndroidRequestedOrientation.sensorLandscape,
        AndroidRequestedOrientation.sensorLandscape =>
          AndroidRequestedOrientation.sensorPortrait,
        AndroidRequestedOrientation.userPortrait =>
          AndroidRequestedOrientation.userLandscape,
        AndroidRequestedOrientation.userLandscape =>
          AndroidRequestedOrientation.userPortrait,
        _ => value,
      };
    }
    return switch (value) {
      AndroidRequestedOrientation.portrait =>
        AndroidRequestedOrientation.reverseLandscape,
      AndroidRequestedOrientation.landscape =>
        AndroidRequestedOrientation.portrait,
      AndroidRequestedOrientation.reversePortrait =>
        AndroidRequestedOrientation.landscape,
      AndroidRequestedOrientation.reverseLandscape =>
        AndroidRequestedOrientation.reversePortrait,
      AndroidRequestedOrientation.sensorPortrait =>
        AndroidRequestedOrientation.sensorLandscape,
      AndroidRequestedOrientation.sensorLandscape =>
        AndroidRequestedOrientation.sensorPortrait,
      AndroidRequestedOrientation.userPortrait =>
        AndroidRequestedOrientation.userLandscape,
      AndroidRequestedOrientation.userLandscape =>
        AndroidRequestedOrientation.userPortrait,
      _ => value,
    };
  }

  /// 旋转模式启用时，把 Android 物理方向位（1上/2下/4左横/8右横）换成旋转后的有效方向位
  static int transformOrientationBit(int bit) {
    final turns = canvasTurns.value;
    if (turns == 0) return bit;
    if (turns == 3) {
      return switch (bit) {
        1 => 8,
        4 => 1,
        2 => 4,
        8 => 2,
        _ => bit,
      };
    }
    return switch (bit) {
      1 => 4,
      4 => 2,
      2 => 8,
      8 => 1,
      _ => bit,
    };
  }
}