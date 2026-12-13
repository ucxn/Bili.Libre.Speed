import 'dart:async';
import 'dart:io' show Platform;

import 'package:PiliBro/models/common/network_profile.dart';
import 'package:PiliBro/models/common/video/video_decode_type.dart';
import 'package:PiliBro/utils/android/android_helper.dart';
import 'package:PiliBro/utils/cross_isp_ipv6.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:PiliBro/utils/windows/network_info.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart' show EventChannel;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:nm/nm.dart';

abstract final class ConnectivityUtils {
  static final _changes = StreamController<NetworkProfile>.broadcast(
    sync: true,
  );
  static final _connectivity = Connectivity();

  static bool _wiredNetworkPolicy = false;
  static int _wiredMinLinkSpeed = 1000;
  static bool _wiredNonstandardLinkSpeed = false;
  static bool _wifiNetworkPolicy = false;
  static int _wifiNetworkPolicyMode = 0;
  static int _wifiRssiThreshold = -70;
  static int _wifiMinLinkSpeed = 100;
  static int _cellularQualityMode = 0;
  static int _cellularQualityJudgeMode = 3;
  static int _cellularDownstreamThresholdKbps = 100000;
  static int _cellularDbmThreshold = -105;
  static int _cellularSignalLevelThreshold = 3;
  static Set<String> _cellularQualityMatches = const {};
  static List<Map<String, dynamic>> _networkPeakPeriods = const [];
  static List<VideoDecodeFormatType> _networkPeakCodecs = const [];

  static Stream<NetworkProfile> get changes => _changes.stream;

  // App-lifetime observer; ConnectivityUtils lives for the whole process.
  // ignore: cancel_subscriptions
  static StreamSubscription<List<ConnectivityResult>>? _subscription;
  static NetworkProfile? _current;
  static NetworkManagerClient? _linuxNm;
  static bool _bufferingWeak = false;
  static bool _cellularCarrierCacheValid = false;
  static String? _cachedCarrierName;
  static ({List<String> details, Set<String> matchValues})
  _cachedCellularFlattened = (
    details: const <String>[],
    matchValues: const <String>{},
  );
  static bool _cellularCarrierMatched = false;
  static int _refreshSeq = 0;

  static NetworkProfile? get current => _current;

  static Future<void> initialize() async {
    if (_subscription != null) return;
    _refreshPolicyCache();
    _current = await _sample();
    _subscription = _connectivity.onConnectivityChanged.skip(1).listen((
      results,
    ) {
      if (results.length == 1 && results.single == ConnectivityResult.none) {
        return;
      }
      _bufferingWeak = false;
      _cellularCarrierCacheValid = false;
      _refresh();
    });
    if (Platform.isAndroid) {
      const EventChannel('pilibro/default_data_sub')
          .receiveBroadcastStream()
          .listen((_) {
            _cellularCarrierCacheValid = false;
            if (_current?.transport == NetworkTransport.cellular) _refresh();
          });
    }
  }

  static bool _needsDynamicCheck(NetworkProfile profile) => switch (profile.transport) {
    NetworkTransport.wifi => _wifiNetworkPolicy,
    NetworkTransport.wired => _wiredNetworkPolicy,
    NetworkTransport.cellular =>
      _cellularQualityMode != 0 &&
          (_cellularQualityMatches.isEmpty || _cellularCarrierMatched),
    NetworkTransport.other => true,
  };

  static Future<NetworkProfile> resolveForPlayback({bool force = false}) async {
    if (_subscription == null) {
      await initialize();
      if (!force) return _current!;
    }
    if (force) {
      _cellularCarrierCacheValid = false;
      return _refresh(includeDiagnostics: true);
    }
    final current = _current;
    if (current != null && !_needsDynamicCheck(current)) {
      return current;
    }
    return _refresh();
  }

  static Future<bool> get isWiFi async =>
      !(await resolveForPlayback()).useCellularPreferences;

  static Future<NetworkProfile> _refresh({
    bool includeDiagnostics = false,
  }) async {
    final seq = ++_refreshSeq;
    final next = await _sample(includeDiagnostics: includeDiagnostics);
    if (seq != _refreshSeq) return _current ?? next;
    final previous = _current;
    _current = next;
    if (previous != null && previous.identity != next.identity) {
      CrossIspIpv6.invalidateLocalPrefix();
      _changes.add(next);
    }
    return next;
  }

  static Future<void> notifySettingsChanged() async {
    _refreshPolicyCache();
    _cellularCarrierCacheValid = false;
    if (_subscription == null) {
      await initialize();
      return;
    }
    await _refresh();
  }

  static void _refreshPolicyCache() {
    _wiredNetworkPolicy = Pref.wiredNetworkPolicy;
    _wiredMinLinkSpeed = Pref.wiredMinLinkSpeed;
    _wiredNonstandardLinkSpeed = Pref.wiredNonstandardLinkSpeed;
    _wifiNetworkPolicy = Pref.wifiNetworkPolicy;
    _wifiNetworkPolicyMode = Pref.wifiNetworkPolicyMode;
    _wifiRssiThreshold = Pref.wifiRssiThreshold;
    _wifiMinLinkSpeed = Pref.wifiMinLinkSpeed;
    _cellularQualityMode = Pref.cellularQualityMode;
    _cellularQualityJudgeMode = Pref.cellularQualityJudgeMode;
    _cellularDownstreamThresholdKbps = Pref.cellularDownstreamThresholdKbps;
    _cellularDbmThreshold = Pref.cellularDbmThreshold;
    _cellularSignalLevelThreshold = Pref.cellularSignalLevelThreshold;
    _networkPeakPeriods = Pref.networkPeakPeriods;
    _networkPeakCodecs = Pref.networkPeakCodecs;
    final cellularMatch = Pref.cellularQualityMatch;
    if (cellularMatch.isEmpty) {
      _cellularQualityMatches = const {};
    } else {
      final values = <String>{};
      for (final item in cellularMatch.split(',')) {
        final value = item.trim();
        if (value.isNotEmpty) values.add(value);
      }
      _cellularQualityMatches = values;
    }
  }

  static Future<NetworkProfile?> markCurrentWifiWeak() async {
    if (!Platform.isAndroid ||
        _current?.transport != NetworkTransport.wifi ||
        !_wifiNetworkPolicy ||
        _wifiRssiThreshold != 0 ||
        _bufferingWeak) {
      return null;
    }
    _bufferingWeak = true;
    final wasCellular = _current!.useCellularPreferences;
    final next = await _refresh();
    if (!wasCellular &&
        next.transport == NetworkTransport.wifi &&
        next.useCellularPreferences) {
      SmartDialog.showToast(
        '播放连续卡顿 5 秒，当前 Wi-Fi 改按等效移网处理，直到网络切换',
        displayTime: const Duration(seconds: 4),
      );
      return next;
    }
    return null;
  }

  static bool get useAdaptiveCellularBuffer =>
      _cellularQualityMode == 3 && _cellularCarrierMatched;

  static List<VideoDecodeFormatType> effectiveCodecs() {
    final peak = _networkPeakCodecs;
    return List.of(peak.isEmpty ? Pref.preferCodecsCellular : peak);
  }

  static bool isNetworkPeak(NetworkProfile profile, [DateTime? now]) {
    final time = now ?? DateTime.now();
    final currentMinute = time.hour * 60 + time.minute;
    for (final period in _networkPeakPeriods) {
      if (period['enabled'] != true) continue;
      final start = period['start'] as int?;
      final end = period['end'] as int?;
      if (start == null || end == null) continue;
      final inPeriod = start == end
          ? true
          : start < end
          ? currentMinute >= start && currentMinute < end
          : currentMinute >= start || currentMinute < end;
      if (inPeriod &&
          (period['scope'] == 1 || !profile.useCellularPreferences)) {
        return true;
      }
    }
    return false;
  }

  static Future<NetworkProfile> _sample({
    bool includeDiagnostics = false,
  }) async {
    final isWindows = Platform.isWindows;
    final isAndroid = Platform.isAndroid;
    final android = isAndroid ? PiliAndroidHelper.networkInfo() : null;
    final bool hasWifi;
    final bool hasEthernet;
    final bool hasMobile;
    if (isAndroid) {
      if (android == null) return _current ?? _fallback;
      hasWifi = android.hasWifi;
      hasEthernet = android.hasEthernet;
      hasMobile = android.hasCellular;
    } else {
      final connectivity = await _connectivity.checkConnectivity();
      if (connectivity.length == 1 &&
          connectivity.single == ConnectivityResult.none) {
        return _current ?? _fallback;
      }
      hasWifi = connectivity.contains(ConnectivityResult.wifi);
      hasEthernet = connectivity.contains(ConnectivityResult.ethernet);
      hasMobile = connectivity.contains(ConnectivityResult.mobile);
    }
    final bool? androidSystemVpn = isAndroid && includeDiagnostics
        ? PiliAndroidHelper.vpnFlags() & 2 != 0
        : null;
    // Linux 认不出热点、USB 共享这类走手机流量的连接，按 NetworkManager 的计费标记当移动网络
    final linuxMetered = Platform.isLinux ? await _isLinuxMetered() : false;
    final windows = isWindows
        ? WindowsNetworkInfoReader.read(
            needWifi: hasWifi,
            needWired: hasEthernet,
          )
        : null;
    var wiredActive = hasEthernet && !hasWifi;
    if (isWindows && hasEthernet && hasWifi) {
      final wired = windows?.wired;
      final wifi = windows?.wifi;
      wiredActive = wired != null &&
          (wifi == null || wired.metric < wifi.metric); // 正常有线的跳数应该会更小，我看到有的电脑如果WiFi和有线一样，要么是人为设定过，要么是系统莫名其妙的评估，所以这里去掉等号是合理的。
    }

    if (hasWifi && !wiredActive) {
      final windowsLink = windows?.wifi;
      final rssi = windows?.rssi ?? android?.rssi;
      final linkSpeed = windowsLink?.minimumSpeedMbps ?? android?.linkSpeed;
      final signalLevel = android?.signalLevel;
      final metered = android?.metered ?? linuxMetered;
      final weakHint = _bufferingWeak || (android?.weakHint ?? false);

      final wifiWeak =
          _wifiNetworkPolicy &&
          switch (_wifiNetworkPolicyMode) {
            0 =>
              isAndroid && _wifiRssiThreshold == 0
                  ? (signalLevel != null && signalLevel < 3) || weakHint
                  : rssi != null && rssi < _wifiRssiThreshold,
            1 => linkSpeed != null && linkSpeed < _wifiMinLinkSpeed,
            2 =>
              (isAndroid && _wifiRssiThreshold == 0
                      ? (signalLevel != null && signalLevel < 3) || weakHint
                      : rssi != null && rssi < _wifiRssiThreshold) &&
                  linkSpeed != null &&
                  linkSpeed < _wifiMinLinkSpeed,
            _ =>
              (isAndroid && _wifiRssiThreshold == 0
                      ? (signalLevel != null && signalLevel < 3) || weakHint
                      : rssi != null && rssi < _wifiRssiThreshold) ||
                  (linkSpeed != null && linkSpeed < _wifiMinLinkSpeed),
          };
      return NetworkProfile(
        transport: NetworkTransport.wifi,
        useCellularPreferences: metered || wifiWeak,
        rssi: rssi,
        linkSpeedMbps: linkSpeed,
        signalLevel: signalLevel,
        downstreamKbps: android?.downstreamKbps,
        upstreamKbps: android?.upstreamKbps,
        networkType: android?.networkType,
        adapterName: windowsLink?.name,
        adapterDescription: windowsLink?.description,
        receiveLinkSpeedMbps: windowsLink?.receiveSpeedMbps,
        transmitLinkSpeedMbps: windowsLink?.transmitSpeedMbps,
        interfaceMetric: windowsLink?.metric,
        mtu: windowsLink?.mtu,
        metered: metered,
        captivePortal: android?.captivePortal ?? false,
        congested: android?.congested ?? false,
        bandwidthConstrained: android?.bandwidthConstrained ?? false,
        validated: android?.validated ?? false,
        internet: android?.internet ?? false,
        vpn: android?.vpn ?? false,
        systemVpn: androidSystemVpn,
        roaming: android?.roaming ?? false,
        weakHint: weakHint,
      );
    }

    if (hasEthernet) {
      final windowsLink = windows?.wired;
      final speed = windowsLink?.minimumSpeedMbps;
      final isNonstandard = speed != null && !_isStandardWiredSpeed(speed);
      final wiredWeak =
          _wiredNetworkPolicy &&
          speed != null &&
          (speed < _wiredMinLinkSpeed ||
              _wiredNonstandardLinkSpeed && isNonstandard);
      return NetworkProfile(
        transport: NetworkTransport.wired,
        useCellularPreferences: wiredWeak || linuxMetered,
        linkSpeedMbps: speed,
        adapterName: windowsLink?.name,
        adapterDescription: windowsLink?.description,
        receiveLinkSpeedMbps: windowsLink?.receiveSpeedMbps,
        transmitLinkSpeedMbps: windowsLink?.transmitSpeedMbps,
        interfaceMetric: windowsLink?.metric,
        mtu: windowsLink?.mtu,
        metered: linuxMetered,
      );
    }

    if (hasMobile) {
      final godMode = _cellularQualityMode == 3;
      final hasCellularFilter = _cellularQualityMatches.isNotEmpty;
      final checkCellularQuality =
          _cellularQualityMode != 0 && (hasCellularFilter || godMode);
      final String? carrierName;
      final ({List<String> details, Set<String> matchValues}) flattened;
      if (checkCellularQuality && hasCellularFilter) {
        if (!_cellularCarrierCacheValid) {
          _cachedCarrierName = PiliAndroidHelper.networkOperator();
          _cachedCellularFlattened = _flattenCellularDetails(
            PiliAndroidHelper.subscriptionInfo(),
          );
          _cellularCarrierCacheValid = true;
        }
        carrierName = _cachedCarrierName;
        flattened = _cachedCellularFlattened;
      } else {
        carrierName = null;
        flattened = (details: const <String>[], matchValues: const <String>{});
      }
      final matched = checkCellularQuality &&
          (!hasCellularFilter ||
              _cellularQualityMatches.contains(carrierName?.trim()) ||
              _cellularQualityMatches.any(flattened.matchValues.contains));
      _cellularCarrierMatched = matched;

      var useCellularPreferences = true;
      if (matched) {
        final preferCellular = _cellularQualityMode == 2;
        if (android == null) {
          useCellularPreferences = preferCellular;
        } else {
          useCellularPreferences =
              preferCellular !=
              switch (_cellularQualityJudgeMode) {
                0 =>
                  android.cellularDbm != null
                      ? (preferCellular
                            ? android.cellularDbm! > _cellularDbmThreshold
                            : android.cellularDbm! < _cellularDbmThreshold)
                      : android.signalLevel != null &&
                            (preferCellular
                                ? android.signalLevel! >
                                      _cellularSignalLevelThreshold
                                : android.signalLevel! <
                                      _cellularSignalLevelThreshold),
                1 =>
                  android.downstreamKbps != null &&
                      (preferCellular
                          ? android.downstreamKbps! >
                                _cellularDownstreamThresholdKbps
                          : android.downstreamKbps! <
                                _cellularDownstreamThresholdKbps),
                2 =>
                  (android.cellularDbm != null
                          ? (preferCellular
                                ? android.cellularDbm! > _cellularDbmThreshold
                                : android.cellularDbm! < _cellularDbmThreshold)
                          : android.signalLevel != null &&
                                (preferCellular
                                    ? android.signalLevel! >
                                          _cellularSignalLevelThreshold
                                    : android.signalLevel! <
                                          _cellularSignalLevelThreshold)) &&
                      android.downstreamKbps != null &&
                      (preferCellular
                          ? android.downstreamKbps! >
                                _cellularDownstreamThresholdKbps
                          : android.downstreamKbps! <
                                _cellularDownstreamThresholdKbps),
                _ =>
                  (android.cellularDbm != null
                          ? (preferCellular
                                ? android.cellularDbm! > _cellularDbmThreshold
                                : android.cellularDbm! < _cellularDbmThreshold)
                          : android.signalLevel != null &&
                                (preferCellular
                                    ? android.signalLevel! >
                                          _cellularSignalLevelThreshold
                                    : android.signalLevel! <
                                          _cellularSignalLevelThreshold)) ||
                      (android.downstreamKbps != null &&
                          (preferCellular
                              ? android.downstreamKbps! >
                                    _cellularDownstreamThresholdKbps
                              : android.downstreamKbps! <
                                    _cellularDownstreamThresholdKbps)),
              };
        }
      }

      return NetworkProfile(
        transport: NetworkTransport.cellular,
        useCellularPreferences: useCellularPreferences,
        signalLevel: android?.signalLevel,
        downstreamKbps: android?.downstreamKbps,
        upstreamKbps: android?.upstreamKbps,
        networkType: android?.networkType,
        carrierName: carrierName,
        cellularDbm: android?.cellularDbm,
        cellularDetails: flattened.details,
        metered: true,
        captivePortal: android?.captivePortal ?? false,
        congested: android?.congested ?? false,
        bandwidthConstrained: android?.bandwidthConstrained ?? false,
        validated: android?.validated ?? false,
        internet: android?.internet ?? false,
        vpn: android?.vpn ?? false,
        systemVpn: androidSystemVpn,
        roaming: android?.roaming ?? false,
        weakHint: android?.weakHint ?? false,
      );
    }
    return _current ?? _fallback;
  }

  static Future<bool> _isLinuxMetered() async {
    try {
      var nm = _linuxNm;
      if (nm == null) {
        nm = NetworkManagerClient();
        await nm.connect();
        _linuxNm = nm;
      }
      return switch (nm.metered) {
        NetworkManagerMetered.yes || NetworkManagerMetered.guessYes => true,
        _ => false,
      };
    } catch (_) {
      final stale = _linuxNm;
      _linuxNm = null;
      if (stale != null) {
        unawaited(stale.close().catchError((_) {}));
      }
      return false;
    }
  }

  static ({List<String> details, Set<String> matchValues})
  _flattenCellularDetails(Map<String, dynamic>? value) {
    final details = <String>[];
    final matchValues = <String>{};
    void walk(Object? current, String path) {
      if (current is Map) {
        for (final entry in current.entries) {
          walk(
            entry.value,
            path.isEmpty ? entry.key.toString() : '$path.${entry.key}',
          );
        }
        return;
      }
      if (current is List) {
        for (final (index, item) in current.indexed) {
          walk(item, '$path[$index]');
        }
        return;
      }
      if (current == null) return;
      final raw = current.toString();
      if (raw.isEmpty) return;
      final line = '$path=$raw';
      details.add(line);
      // 所有 SubscriptionInfo 都展示，但只有当前默认数据订阅和根级
      // Telephony 字段参与匹配，避免双卡时另一张闲置 SIM 误触发策略。
      if (!path.startsWith('subscriptions[')) {
        matchValues
          ..add(raw)
          ..add(line);
      }
    }

    if (value != null) walk(value, '');
    return (details: details, matchValues: matchValues);
  }

  static bool _isStandardWiredSpeed(int speed) => _standardWiredSpeeds.any(
    (standard) => (speed - standard).abs() <= standard * 0.035,
  );

  // Nominal Ethernet MAC rates from 1BASE5 through 800GbE (and emerging
  // 1.6TbE), plus legacy and current PON optical line rates. The tolerance
  // also covers 1.244/2.488/9.953/10.3125G and similar reported values.
  static const _standardWiredSpeeds = {
    1,
    10,
    100,
    155,
    622,
    1000,
    1250,
    2500,
    5000,
    10000,
    25000,
    40000,
    50000,
    100000,
    200000,
    400000,
    800000,
    1600000,
  };

  static const _fallback = NetworkProfile(
    transport: NetworkTransport.other,
    useCellularPreferences: false,
  );
}