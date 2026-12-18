import 'dart:convert';
import 'dart:typed_data';

import 'package:PiliBro/grpc/bilibili/metadata/device.pb.dart';
import 'package:PiliBro/grpc/bilibili/metadata/locale.pb.dart';
import 'package:PiliBro/grpc/bilibili/metadata/network.pb.dart' as network;
import 'package:PiliBro/utils/accounts.dart';
import 'package:PiliBro/utils/id_utils.dart';
import 'package:PiliBro/utils/login_utils.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:PiliBro/utils/utils.dart';
import 'package:crypto/crypto.dart';
import 'package:fixnum/fixnum.dart';

final class _DeviceProfile {
  final String brand;
  final String manufacturer;
  final String model;
  final String device;
  final String osVer;
  final int sdkInt;
  final String buildId;
  final String displayId;
  final String radio;
  final String kernel;
  final String fingerprint;
  final String channel;
  final int screenWidth;
  final int screenHeight;
  final int densityDpi;
  final String soc;
  final String socVendor;
  final String romVer;

  const _DeviceProfile({
    required this.brand,
    required this.manufacturer,
    required this.model,
    required this.device,
    required this.osVer,
    required this.sdkInt,
    required this.buildId,
    required this.displayId,
    required this.radio,
    required this.kernel,
    required this.fingerprint,
    required this.channel,
    required this.screenWidth,
    required this.screenHeight,
    required this.densityDpi,
    required this.soc,
    required this.socVendor,
    required this.romVer,
  });
}

/// 向 B 站自报的设备，按主账号 UID 尾号（0~9）分流，未登录默认取尾号 1（作者本机）。
/// 只填机型、系统这类公开信息，不碰 IMEI、MAC、AndroidID、OAID
abstract final class BiliDevice {
  static const _profiles = <_DeviceProfile>[
    // 0: 三星 Galaxy S24 Ultra（国行）
    _DeviceProfile(
      brand: 'samsung',
      manufacturer: 'samsung',
      model: 'SM-S9280',
      device: 'e3q',
      osVer: '15',
      sdkInt: 35,
      buildId: 'AP3A.240905.015.A2',
      displayId: 'AP3A.240905.015.A2.S9280ZCU4BYD9',
      radio: 'S9280ZCU4BYD9,S9280ZCU4BYD9',
      kernel: '6.1.99-android14-11-29861456-abS9280ZCU4BYD9',
      fingerprint:
          'samsung/e3qzcx/e3q:15/AP3A.240905.015.A2/S9280ZCU4BYD9:user/release-keys',
      channel: 'samsung',
      screenWidth: 1440,
      screenHeight: 3120,
      densityDpi: 600,
      soc: 'Qualcomm Technologies, Inc PINEAPPLE',
      socVendor: 'Qualcomm',
      romVer: 'OneUI7.0',
    ),
    // 1: 小米 13 Ultra（ishtar），参数取自作者手中这台的「全部参数与信息」
    _DeviceProfile(
      brand: 'Xiaomi',
      manufacturer: 'Xiaomi',
      model: '2304FPN6DC',
      device: 'ishtar',
      osVer: '17',
      sdkInt: 37,
      // 截图没有 Build ID，按小米 Android 17 的格式填
      buildId: 'CP2A.260605.031.A1',
      displayId: 'OS4.0.2.0.XMACNXM',
      radio: 'MPSS.DE.3.0-CN-2e2a2d5c2f',
      kernel: '5.15.197-android13-8-00017-g6a42d5ffa908-ab15936251',
      fingerprint:
          'Xiaomi/ishtar/ishtar:17/CP2A.260605.031.A1/OS4.0.2.0.XMACNXM:user/release-keys',
      channel: 'xiaomi',
      screenWidth: 1440,
      screenHeight: 3200,
      densityDpi: 560,
      soc: 'Qualcomm Technologies, Inc KALAMA',
      socVendor: 'Qualcomm',
      romVer: 'OS4.0.2.0',
    ),
    // 2: Redmi K80 至尊版（dali）
    _DeviceProfile(
      brand: 'Redmi',
      manufacturer: 'Xiaomi',
      model: '25053RT47C',
      device: 'dali',
      osVer: '15',
      sdkInt: 35,
      buildId: 'AP3A.240905.015.A2',
      displayId: 'OS2.0.210.0.VONCNXM',
      radio: 'MOLY.NR17.R1.TC8.PR1.SP.V3.P56',
      kernel: '6.6.56-android15-8-g8a1e4c92d310',
      fingerprint:
          'Redmi/dali/dali:15/AP3A.240905.015.A2/OS2.0.210.0.VONCNXM:user/release-keys',
      channel: 'xiaomi',
      screenWidth: 1280,
      screenHeight: 2772,
      densityDpi: 480,
      soc: 'MT6991',
      socVendor: 'MediaTek',
      romVer: 'OS2.0.210.0',
    ),
    // 3: OPPO Find X8 Pro（国行）
    _DeviceProfile(
      brand: 'OPPO',
      manufacturer: 'OPPO',
      model: 'PKC110',
      device: 'OP5D55L1',
      osVer: '15',
      sdkInt: 35,
      buildId: 'AP3A.240617.008',
      displayId: 'PKC110_15.0.0.820(CN01)',
      radio: 'MOLY.NR17.R1.TC8.PR1.SP.V3.P48',
      kernel: '6.6.56-android15-8-g6c2d7b41f902',
      fingerprint:
          'OPPO/PKC110/OP5D55L1:15/AP3A.240617.008/V.1c8a9e2-1-2:user/release-keys',
      channel: 'oppo',
      screenWidth: 1264,
      screenHeight: 2780,
      densityDpi: 480,
      soc: 'MT6991',
      socVendor: 'MediaTek',
      romVer: 'ColorOS15.0',
    ),
    // 4: 一加 13（国行）
    _DeviceProfile(
      brand: 'OnePlus',
      manufacturer: 'OnePlus',
      model: 'PJZ110',
      device: 'OP5CF9L1',
      osVer: '15',
      sdkInt: 35,
      buildId: 'AP3A.240617.008',
      displayId: 'PJZ110_15.0.0.831(CN01)',
      radio: 'MPSS.DE.6.0-00382-PAKALA_GEN_PACK-1',
      kernel: '6.6.56-android15-8-g4f9c2a1b8e30',
      fingerprint:
          'OnePlus/PJZ110/OP5CF9L1:15/AP3A.240617.008/V.1d4e6f1-2-1:user/release-keys',
      channel: 'oppo',
      screenWidth: 1440,
      screenHeight: 3168,
      densityDpi: 560,
      soc: 'Qualcomm Technologies, Inc SUN',
      socVendor: 'Qualcomm',
      romVer: 'ColorOS15.0',
    ),
    // 5: vivo X200 Pro（国行）
    _DeviceProfile(
      brand: 'vivo',
      manufacturer: 'vivo',
      model: 'V2405A',
      device: 'PD2405',
      osVer: '15',
      sdkInt: 35,
      buildId: 'AP3A.240905.015.A2',
      displayId: 'PD2405_A_15.0.21.5.W10.V000L1',
      radio: 'MOLY.NR17.R1.TC8.PR1.SP.V3.P51',
      kernel: '6.6.56-android15-8-g3b7a1f5e9c12',
      fingerprint:
          'vivo/PD2405/PD2405:15/AP3A.240905.015.A2/compiler04121630:user/release-keys',
      channel: 'vivo',
      screenWidth: 1260,
      screenHeight: 2800,
      densityDpi: 480,
      soc: 'MT6991',
      socVendor: 'MediaTek',
      romVer: 'OriginOS 5',
    ),
    // 6: 荣耀 WIN RT（国行）
    _DeviceProfile(
      brand: 'HONOR',
      manufacturer: 'HONOR',
      model: 'AAK-AN00',
      device: 'HNAAK',
      osVer: '16',
      sdkInt: 36,
      buildId: 'HONORAAK-AN00',
      displayId: '10.0.0.132(C00E130R2P1)',
      radio: 'MPSS.DE.6.0-00410-SUN_GEN_PACK-1',
      kernel: '6.6.66-android15-8-g9d2e5c1a4b07',
      fingerprint:
          'HONOR/AAK-AN00/HNAAK:16/HONORAAK-AN00/10.0.0.132C00:user/release-keys',
      channel: 'honor',
      screenWidth: 1272,
      screenHeight: 2800,
      densityDpi: 480,
      soc: 'Qualcomm Technologies, Inc SUN',
      socVendor: 'Qualcomm',
      romVer: 'MagicOS 10.0',
    ),
    // 7: 真我 GT7 Pro（国行）
    _DeviceProfile(
      brand: 'realme',
      manufacturer: 'realme',
      model: 'RMX5010',
      device: 'RE5C5BL1',
      osVer: '15',
      sdkInt: 35,
      buildId: 'AP3A.240617.008',
      displayId: 'RMX5010_15.0.0.720(CN01)',
      radio: 'MPSS.DE.6.0-00368-SUN_GEN_PACK-1',
      kernel: '6.6.56-android15-8-g7a4c8d2f1e55',
      fingerprint:
          'realme/RMX5010/RE5C5BL1:15/AP3A.240617.008/U.1b6c4e0-1-1:user/release-keys',
      channel: 'oppo',
      screenWidth: 1264,
      screenHeight: 2780,
      densityDpi: 480,
      soc: 'Qualcomm Technologies, Inc SUN',
      socVendor: 'Qualcomm',
      romVer: 'realmeUI 6.0',
    ),
    // 8: 华为 Mate 60 Pro（国行）
    _DeviceProfile(
      brand: 'HUAWEI',
      manufacturer: 'HUAWEI',
      model: 'ALN-AL00',
      device: 'HWALN',
      osVer: '12',
      sdkInt: 31,
      buildId: 'HUAWEIALN-AL00',
      displayId: 'ALN-AL00 4.2.0.172(C00E170R4P2)',
      radio: '21C20B369S000C000,21C20B369S000C000',
      kernel: '5.10.149-g4c8a2d71e903',
      fingerprint:
          'HUAWEI/ALN-AL00/HWALN:12/HUAWEIALN-AL00/104.2.0.172C00:user/release-keys',
      channel: 'huawei',
      screenWidth: 1260,
      screenHeight: 2720,
      densityDpi: 480,
      soc: 'Kirin 9000S',
      socVendor: 'HiSilicon',
      romVer: 'HarmonyOS 4.2.0',
    ),
    // 9: 索尼 Xperia 1 VI
    _DeviceProfile(
      brand: 'Sony',
      manufacturer: 'Sony',
      model: 'XQ-EC72',
      device: 'XQ-EC72',
      osVer: '15',
      sdkInt: 35,
      buildId: '69.1.A.2.189',
      displayId: '69.1.A.2.189',
      radio: 'MPSS.DE.5.0-00188-PINEAPPLE_GEN_PACK-1',
      kernel: '6.1.99-android14-11-g5e3b9a4c2d11',
      fingerprint:
          'Sony/XQ-EC72/XQ-EC72:15/69.1.A.2.189/069001A002018902189:user/release-keys',
      channel: 'bili',
      screenWidth: 1080,
      screenHeight: 2340,
      densityDpi: 420,
      soc: 'Qualcomm Technologies, Inc PINEAPPLE',
      socVendor: 'Qualcomm',
      romVer: '69.1.A.2.189',
    ),
  ];

  static _DeviceProfile get _cur {
    final mid = Accounts.main.mid;
    return _profiles[mid > 0 ? mid % 10 : 1];
  }

  static String get brand => _cur.brand;
  static String get manufacturer => _cur.manufacturer;
  static String get model => _cur.model;
  static String get device => _cur.device;
  static String get osVer => _cur.osVer;
  static int get sdkInt => _cur.sdkInt;
  static String get buildId => _cur.buildId;
  static String get displayId => _cur.displayId;
  static String get radio => _cur.radio;
  static String get kernel => _cur.kernel;
  static String get fingerprint => _cur.fingerprint;
  static String get channel => _cur.channel;
  static int get screenWidth => _cur.screenWidth;
  static int get screenHeight => _cur.screenHeight;
  static int get densityDpi => _cur.densityDpi;
  static String get soc => _cur.soc;
  static String get socVendor => _cur.socVendor;
  static String get romVer => _cur.romVer;

  static String get buvid => LoginUtils.buvid;

  /// 设备指纹：md5(buvid + 机型 + 基带) + 时间 + 16 位随机 + 2 位校验，首次生成后存下
  static final String fp =
      GStorage.localCache.get(LocalCacheKey.fp) as String? ?? _newFp();

  static String _newFp() {
    final value = genFp(buvid);
    GStorage.localCache.put(LocalCacheKey.fp, value);
    return value;
  }

  /// 按 [buvid] 生成设备指纹，不存
  static String genFp(String buvid) {
    final now = DateTime.now();
    String two(int v) => v < 10 ? '0$v' : '$v';
    final raw =
        '${md5.convert(utf8.encode('$buvid$model$radio'))}'
        '${now.year}${two(now.month)}${two(now.day)}'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}'
        '${_hex(16)}';
    var veri = 0;
    for (var i = 0; i < 62; i += 2) {
      veri += int.parse(raw.substring(i, i + 2), radix: 16);
    }
    return '$raw${(veri & 255).toRadixString(16).padLeft(2, '0')}';
  }

  static String _hex(int length) => String.fromCharCodes(
    Iterable.generate(
      length,
      (_) => '0123456789abcdef'.codeUnitAt(Utils.random.nextInt(16)),
    ),
  );

  /// 每次启动换一个，与官方客户端一样是 8 位十六进制
  static final String sessionId = _hex(8);

  /// 首次安装时间（秒），首次生成后存下
  static final int fts =
      GStorage.localCache.get(LocalCacheKey.fts) as int? ?? _newFts();

  static int _newFts() {
    final value = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    GStorage.localCache.put(LocalCacheKey.fts, value);
    return value;
  }

  /// x-bili-trace-id：前 13 字节随机，后 3 字节放秒级时间戳的高 3 字节
  static String traceId() {
    final bytes = Uint8List(16);
    for (var i = 0; i < 13; i++) {
      bytes[i] = Utils.random.nextInt(256);
    }
    final ts = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    bytes[13] = ts >> 24;
    bytes[14] = ts >> 16;
    bytes[15] = ts >> 8;
    final hex = [
      for (final b in bytes) b.toRadixString(16).padLeft(2, '0'),
    ].join();
    return '$hex:${hex.substring(16)}:0:0';
  }

  static final String localeBin = base64Encode(
    Locale(
      cLocale: LocaleIds(language: 'zh', script: 'Hans', region: 'CN'),
      sLocale: LocaleIds(language: 'zh', script: 'Hans', region: 'CN'),
      timezone: 'Asia/Shanghai',
      utcOffset: '+08:00',
    ).writeToBuffer(),
  );

  static final String networkBin = base64Encode(
    network.Network(
      type: network.NetworkType.WIFI,
      tf: network.TFType.TF_UNKNOWN,
      oid: '46000',
    ).writeToBuffer(),
  );

  static String deviceBin(BiliApp app, {int? build, String? version}) =>
      base64Encode(
    Device(
      appId: app.appId,
      build: build ?? app.build,
      buvid: buvid,
      mobiApp: app.mobiApp,
      platform: 'android',
      channel: channel,
      brand: brand,
      model: model,
      osver: osVer,
      fpLocal: fp,
      fpRemote: fp,
      versionName: version ?? app.version,
      fp: fp,
      fts: Int64(fts),
    ).writeToBuffer(),
  );

  /// App 端 REST 请求的公共请求头，按官方顺序；trace-id 由拦截器每次请求现生成
  static Map<String, String> appHeaders(BiliApp app, int mid) => {
    'accept': '*/*',
    'app-key': app.keyName,
    'bili-http-engine': 'ignet',
    'buvid': buvid,
    'env': 'prod',
    'fp_local': fp,
    'fp_remote': fp,
    'session_id': sessionId,
    'user-agent': app.userAgent,
    if (mid > 0) 'x-bili-aurora-eid': IdUtils.genAuroraEid(mid),
    'x-bili-locale-bin': localeBin,
    'x-bili-metadata-ip-region': 'CN',
    if (mid > 0) 'x-bili-mid': '$mid',
    'x-bili-network-bin': networkBin,
  };
}

const phoneVersion = '8.62.0';
const phoneBuild = 8620300;
const hdVersion = '2.3.1';
const hdBuild = 2031100;
const _phoneStatistics =
    '{"appId":1,"platform":3,"version":"$phoneVersion","abtest":""}';
const _hdStatistics =
    '{"appId":5,"platform":3,"version":"$hdVersion","abtest":""}';
String get phoneUserAgent =>
    'Mozilla/5.0 BiliDroid/$phoneVersion (bbcallen@gmail.com) '
    'os/android model/${BiliDevice.model} mobi_app/android build/$phoneBuild '
    'channel/${BiliDevice.channel} innerVer/$phoneBuild '
    'osVer/${BiliDevice.osVer} network/2';
String get hdUserAgent =>
    'Mozilla/5.0 BiliDroid/$hdVersion (bbcallen@gmail.com) '
    'os/android model/${BiliDevice.model} mobi_app/android_hd build/$hdBuild '
    'channel/${BiliDevice.channel} innerVer/$hdBuild '
    'osVer/${BiliDevice.osVer} network/2';

/// 客户端身份。key、build、mobi_app、statistics、UA 成套出现，签名用哪套就自报哪套
enum BiliApp {
  /// 粉版手机客户端
  phone(
    appKey: '1d8b6e7d45233436',
    appSec: '560c52ccd288fed045859ed18bffd973',
    keyName: 'android64',
    mobiApp: 'android',
    build: phoneBuild,
    version: phoneVersion,
    appId: 1,
    statistics: _phoneStatistics,
  ),

  /// HD 平板客户端
  hd(
    appKey: 'dfca71928277209b',
    appSec: 'b5475a8825547a4fc26c7d518eaaa02e',
    keyName: 'android_hd',
    mobiApp: 'android_hd',
    build: hdBuild,
    version: hdVersion,
    appId: 5,
    statistics: _hdStatistics,
  ),

  /// 短信登录专用 key，拿到的 token 归粉版使用
  sms(
    appKey: '783bbb7264451d82',
    appSec: '2653583c8873dea268ab9386918b1d65',
    keyName: 'android64',
    mobiApp: 'android',
    build: phoneBuild,
    version: phoneVersion,
    appId: 1,
    statistics: _phoneStatistics,
  );

  final String appKey;
  final String appSec;
  final String keyName;
  final String mobiApp;
  final int build;
  final String version;
  final int appId;
  final String statistics;

  const BiliApp({
    required this.appKey,
    required this.appSec,
    required this.keyName,
    required this.mobiApp,
    required this.build,
    required this.version,
    required this.appId,
    required this.statistics,
  });

  String get userAgent => this == hd ? hdUserAgent : phoneUserAgent;

  /// gRPC 请求用 Dalvik 开头的 UA
  String get grpcUserAgent =>
      'Dalvik/2.1.0 (Linux; U; Android ${BiliDevice.osVer}; '
      '${BiliDevice.model} Build/${BiliDevice.buildId}) $version '
      '${userAgent.substring(userAgent.indexOf('os/'))}';

  /// App 接口的公共参数
  Map<String, dynamic> get commonParams => {
    'build': build,
    'c_locale': 'zh-Hans_CN',
    'channel': BiliDevice.channel,
    'mobi_app': mobiApp,
    'platform': 'android',
    's_locale': 'zh-Hans_CN',
    'statistics': statistics,
  };
}