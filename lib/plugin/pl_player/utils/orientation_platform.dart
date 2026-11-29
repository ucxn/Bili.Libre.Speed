import 'dart:async' show Stream;
import 'dart:io' show Platform;

import 'package:flutter/services.dart';

abstract final class OrientationPlatform {
  static const _channel = MethodChannel('pilibro/orientation');
  static const _proposedRotationChannel =
      EventChannel('pilibro/orientation_proposed');

  static final Stream<int> proposedRotations = _proposedRotationChannel
      .receiveBroadcastStream()
      .where((value) => value is int)
      .cast<int>();

  // 正向被窝模式生效时为 true：强行视作旋转锁开启，并拦截系统自动转屏
  static bool virtualLock = false;
  // 反向被窝模式非被窝时段为 true：强行视作旋转锁关闭，放行自动转屏
  static bool virtualUnlock = false;

  static Future<bool> systemAutoRotate() async {
    if (virtualLock) return false;
    if (virtualUnlock) return true;
    if (!Platform.isAndroid) return true;
    return await _channel.invokeMethod<bool>('systemAutoRotate') ?? true;
  }

  static Future<void> setAndroidRequestedOrientation(int value) async {
    if (!Platform.isAndroid) return;
    if (virtualLock) {
      value = switch (value) {
        AndroidRequestedOrientation.unspecified ||
        AndroidRequestedOrientation.user ||
        AndroidRequestedOrientation.sensor ||
        AndroidRequestedOrientation.sensorLandscape ||
        AndroidRequestedOrientation.sensorPortrait ||
        AndroidRequestedOrientation.fullSensor ||
        AndroidRequestedOrientation.userLandscape ||
        AndroidRequestedOrientation.userPortrait ||
        AndroidRequestedOrientation.fullUser =>
          AndroidRequestedOrientation.locked,
        _ => value,
      };
    } else if (virtualUnlock) {
      value = switch (value) {
        AndroidRequestedOrientation.user => AndroidRequestedOrientation.sensor,
        AndroidRequestedOrientation.fullUser =>
          AndroidRequestedOrientation.fullSensor,
        AndroidRequestedOrientation.userLandscape =>
          AndroidRequestedOrientation.sensorLandscape,
        AndroidRequestedOrientation.userPortrait =>
          AndroidRequestedOrientation.sensorPortrait,
        _ => value,
      };
    }
    await _channel.invokeMethod<void>('setRequestedOrientation', value);
  }

  static Future<int?> currentOrientationBit() async {
    if (!Platform.isAndroid) return null;
    final value = await _channel.invokeMethod<int>('currentOrientation');
    return switch (value) {
      AndroidRequestedOrientation.portrait => 1,
      AndroidRequestedOrientation.reversePortrait => 2,
      AndroidRequestedOrientation.landscape => 4,
      AndroidRequestedOrientation.reverseLandscape => 8,
      _ => null,
    };
  }
}

abstract final class AndroidRequestedOrientation {
  static const int unspecified = -1;
  static const int landscape = 0;
  static const int portrait = 1;
  static const int user = 2;
  static const int behind = 3;
  static const int sensor = 4;
  static const int noSensor = 5;
  static const int sensorLandscape = 6;
  static const int sensorPortrait = 7;
  static const int reverseLandscape = 8;
  static const int reversePortrait = 9;
  static const int fullSensor = 10;
  static const int userLandscape = 11;
  static const int userPortrait = 12;
  static const int fullUser = 13;
  static const int locked = 14;
}
