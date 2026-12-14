import 'package:PiliBro/utils/storage.dart';

/// 全局共用的 Android 重力传感器底层参数；仅在订阅重力或打开设置页时按需读取。
/// 所有字段在设置页保存时换算为原生层最终单位直接落盘，启动与载入内存时零换算：
/// 0: flatHystRad (rad)          默认 5°
/// 1: tanSector (tan θ)          默认 25°
/// 2: flatMode (0关/1懒启/2常驻)  默认 1
/// 3: flatStepRad (rad)          默认 65°
/// 4: pauseInBackground (0/1)    默认 1
/// 5: accelPeriodUs (µs)         默认 200 ms
/// 6: gameRotPeriodUs (µs)       默认 200 ms
/// 7: minTotalAccel2 (a·|a|)     默认 1.0 m/s²
/// 8: minYawProj2 (sin·|sin|)    默认 12°
/// 9: confirmDurationNs (ns)     默认 0 ms
/// 10: batchLatencyUs (µs)       默认 0 ms
abstract final class GravitySensorConfig {
  static const _key = 'gravitySensorConfig';

  static const int flatHystRad = 0;
  static const int tanSector = 1;
  static const int flatMode = 2;
  static const int flatStepRad = 3;
  static const int pauseInBackground = 4;
  static const int accelPeriodUs = 5;
  static const int gameRotPeriodUs = 6;
  static const int minTotalAccel2 = 7;
  static const int minYawProj2 = 8;
  static const int confirmDurationNs = 9;
  static const int batchLatencyUs = 10;

  static const List<num> defaults = <num>[
    0.08726646259971647,
    0.4663076581549986,
    1,
    1.1344640137963142,
    1,
    200000,
    200000,
    1.0,
    0.04322727117869951,
    0,
    0,
  ];

  static List<num>? _cache;

  static List<num> get raw =>
      _cache ??=
          (GStorage.setting.get(_key) as List?)?.cast<num>().toList(
            growable: false,
          ) ??
          defaults;

  static List<num> payload(int angleDegrees) => <num>[...raw, angleDegrees];

  static Future<void> setAt(int index, num value) {
    final next = List<num>.of(raw, growable: false)..[index] = value;
    _cache = next;
    return GStorage.setting.put(_key, next);
  }

  static Future<void> reset() {
    _cache = defaults;
    return GStorage.setting.delete(_key);
  }
}