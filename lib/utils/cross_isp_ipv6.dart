import 'dart:async';
import 'dart:io';

import 'package:PiliBro/common/widgets/custom_toast.dart';
import 'package:PiliBro/models/common/video/cdn_type.dart';
import 'package:PiliBro/utils/android/android_helper.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:PiliBro/utils/video_utils.dart';
import 'package:flutter/widgets.dart'
    show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;

typedef CrossIspPickResult = ({
  String? url,
  int cdnIndex,
  CDNService cdn,
  String host,
  int blockedPrefix,
  bool switchedCdn,
});

abstract final class CrossIspIpv6 {
  static const int modeAll = 0;
  static const int modeMatrix = 1;
  static const int defaultMatrix = 0xEA;
  static const int defaultStartMinutes = 17 * 60;
  static const int defaultEndMinutes = 23 * 60;

  static const int probeOff = 0;
  static const int probeAllDay = 1;
  static const int probeTimed = 2;

  static const int toastOff = 0;
  static const int toastFallbackOnly = 1;
  static const int toastAlways = 2;

  static const int blockReasonPcdnDomain = -1;
  static const int blockReasonNonStdPort = -2;
  static const int blockReasonIpHost = -3;
  static const int blockReasonProbeTimeout = -4;
  static const int blockReasonMinorIsp = -5;

  static const int prefixCu = 0x2408;
  static const int prefixCm = 0x2409;
  static const int prefixCt = 0x240e;

  static const List<({String name, int prefix})> matrixIsps = [
    (name: '联通', prefix: prefixCu),
    (name: '移动', prefix: prefixCm),
    (name: '电信', prefix: prefixCt),
  ];

  static final Map<String, String> _cdnHostNames = {
    for (final cdn in CDNService.values)
      ?cdn.host: cdn.desc,
  };

  static const String _probeUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36';
  static final HttpClient _probeClient = HttpClient()
    ..autoUncompress = false
    ..idleTimeout = const Duration(seconds: 10);

  // 常驻内存的配置镜像，仅在设置弹窗改动时更新，起播时不碰本地存储
  static bool enabled = Pref.avoidCrossIspIpv6Enable;
  static int mode = Pref.avoidCrossIspIpv6Mode;
  static int matrix = Pref.avoidCrossIspIpv6Matrix;
  static int startMinutes = Pref.avoidCrossIspIpv6Start;
  static int endMinutes = Pref.avoidCrossIspIpv6End;
  // false = 白名单模式（仅看系统 RFC 6724 排第一的 IPv6）；true = 黑名单模式（任一 IPv6 命中即拦）
  static bool strictMatch = Pref.avoidCrossIspIpv6Strict;
  static int toastMode = Pref.avoidCrossIspIpv6ToastMode;
  static int ipv6ProbeSchedule = Pref.avoidCrossIspIpv6ProbeSchedule;

  static bool blockPcdnDomain = Pref.nodeGuardBlockPcdnDomain;
  static bool blockNonStdPort = Pref.nodeGuardBlockNonStdPort;
  static bool blockIpHost = Pref.nodeGuardBlockIpHost;
  static bool blockMinorIsp = Pref.nodeGuardBlockMinorIsp;
  static bool staticFollowTime = Pref.nodeGuardStaticFollowTime;
  static int pcdnProbeSchedule = Pref.nodeGuardProbeSchedule;
  static bool probeUseRedirect = Pref.nodeGuardProbeUseRedirect;
  static bool probeTimeoutBlock = Pref.nodeGuardProbeTimeoutBlock;
  static bool directHostCache = Pref.nodeGuardDirectHostCache;
  static bool cacheAudit = Pref.nodeGuardCacheAudit;
  static int nodeGuardToastMode = Pref.nodeGuardToastMode;

  static const int _fStatic = 1;
  static const int _fIpv6 = 2;
  static const int _fPcdnProbe = 4;
  static const int _fIpv6Probe = 8;
  static const int _fProbeCheckStatic = 16;
  static const int _fProbeCheckIpv6 = 32;
  static const int _fUseRedirect = 64;
  static const int _fNeedProbe = 128;

  // 编译后的起播热路径状态：只在启动、改设置、唯一共享时间点翻转或回前台时更新，起播时不碰系统时钟
  static bool active = false;
  static int _flags = 0;
  static final _GuardScheduleObserver _schedule = _GuardScheduleObserver();

  // 进程级直连免检缓存（首跳 2xx 不 302 的主机名），随切网 / 改设置 / 状态翻转清空，零时钟零 TTL
  static final Set<String> _directHosts = <String>{};
  static final Set<String> _auditingHosts = <String>{};

  static int? _cachedLocalPrefix;
  static Future<int>? _inFlightLocalProbe;
  static int _cacheGeneration = 0;
  static int get cacheGeneration => _cacheGeneration;

  static bool get hasPcdnGuardEnabled =>
      blockPcdnDomain ||
      blockNonStdPort ||
      blockIpHost ||
      blockMinorIsp ||
      pcdnProbeSchedule != probeOff;

  static bool _toastAllows(int mode, bool isFallback) =>
      mode == toastAlways || (mode == toastFallbackOnly && isFallback);

  static bool shouldToast(int reason, {bool isFallback = false}) {
    if (reason == 0) return false;
    if (reason > 0) return _toastAllows(toastMode, isFallback);
    if (reason == blockReasonProbeTimeout) {
      return ((_flags & _fIpv6Probe) != 0 && _toastAllows(toastMode, isFallback)) ||
          ((_flags & _fPcdnProbe) != 0 && _toastAllows(nodeGuardToastMode, isFallback));
    }
    return _toastAllows(nodeGuardToastMode, isFallback);
  }

  static void compile() {
    final hasStatic =
        blockPcdnDomain || blockNonStdPort || blockIpHost || blockMinorIsp;
    final s = startMinutes;
    final e = endMinutes;
    final fullDay = s == e;
    final needTimer =
        !fullDay &&
        (enabled ||
            (hasStatic && staticFollowTime) ||
            pcdnProbeSchedule == probeTimed);
    DateTime? now;
    var inWindow = true;
    if (needTimer) {
      now = DateTime.now();
      final cur = now.hour * 60 + now.minute;
      inWindow = s < e ? (cur >= s && cur < e) : (cur >= s || cur < e);
    }
    final nextStatic = hasStatic && (!staticFollowTime || inWindow);
    final nextIpv6 = enabled && inWindow;
    final nextPcdnProbe =
        pcdnProbeSchedule == probeAllDay ||
        (pcdnProbeSchedule == probeTimed && inWindow);
    final nextIpv6Probe =
        enabled &&
        (ipv6ProbeSchedule == probeAllDay ||
            (ipv6ProbeSchedule == probeTimed && inWindow));
    final anyProbe = nextPcdnProbe || nextIpv6Probe;
    final nextProbeCheckStatic = nextPcdnProbe && nextStatic;
    final nextProbeCheckIpv6 = nextIpv6Probe;
    final nextUseRedirect = anyProbe && probeUseRedirect;
    final nextNeedProbe =
        nextProbeCheckStatic ||
        nextProbeCheckIpv6 ||
        nextUseRedirect ||
        (anyProbe && probeTimeoutBlock);
    final nextFlags =
        (nextStatic ? _fStatic : 0) |
        (nextIpv6 ? _fIpv6 : 0) |
        (nextPcdnProbe ? _fPcdnProbe : 0) |
        (nextIpv6Probe ? _fIpv6Probe : 0) |
        (nextProbeCheckStatic ? _fProbeCheckStatic : 0) |
        (nextProbeCheckIpv6 ? _fProbeCheckIpv6 : 0) |
        (nextUseRedirect ? _fUseRedirect : 0) |
        (nextNeedProbe ? _fNeedProbe : 0);
    if (nextFlags != _flags) {
      _flags = nextFlags;
      _directHosts.clear();
      _cacheGeneration++;
    }
    active = (nextFlags & (_fStatic | _fIpv6 | _fNeedProbe)) != 0;
    _schedule.update(needTimer, s, e, inWindow, now);
  }

  static int ispIndexOf(int prefix16) => switch (prefix16) {
    prefixCu => 0,
    prefixCm => 1,
    prefixCt => 2,
    _ => -1,
  };

  static String describePrefix(int prefix16) => switch (prefix16) {
    prefixCu => '联通 2408::/16',
    prefixCm => '移动 2409::/16',
    prefixCt => '电信 240e::/16',
    _ => '${prefix16.toRadixString(16).padLeft(4, '0')}::/16',
  };

  static String describeReason(int code) => switch (code) {
    blockReasonPcdnDomain => 'PCDN 域名',
    blockReasonNonStdPort => '非标准端口',
    blockReasonIpHost => '纯 IP 节点',
    blockReasonProbeTimeout => '302 探测超时',
    blockReasonMinorIsp => '小众运营商节点',
    _ => '跨网 IPv6（${describePrefix(code)}）',
  };

  static String describeHost(String host) => _cdnHostNames[host] ?? host;

  static String formatMinutes(int minutes) {
    final m = minutes.clamp(0, 1439);
    final h = m ~/ 60;
    final mm = m - h * 60;
    return '${h.toString().padLeft(2, '0')}:${mm.toString().padLeft(2, '0')}';
  }

  static String? extractHost(String url) {
    final s = url.indexOf('://');
    if (s < 0) return null;
    final start = s + 3;
    final slash = url.indexOf('/', start);
    final end = slash < 0 ? url.length : slash;
    if (end <= start) return null;
    if (url.codeUnitAt(start) == 91) {
      final close = url.indexOf(']', start + 1);
      return (close > start + 1 && close < end)
          ? url.substring(start + 1, close)
          : null;
    }
    final colon = url.indexOf(':', start);
    final hostEnd = (colon > start && colon < end) ? colon : end;
    return url.substring(start, hostEnd);
  }

  static ({String host, bool nonStdPort, bool hasUpper})? _scanUrl(String url) {
    final s = url.indexOf('://');
    if (s < 0) return null;
    final start = s + 3;
    final len = url.length;
    var end = start;
    var hostStart = start;
    var hostEnd = -1;
    var colon = -1;
    var hasUpper = false;
    if (start < len && url.codeUnitAt(start) == 91) {
      hostStart = start + 1;
      var i = hostStart;
      while (i < len) {
        final c = url.codeUnitAt(i);
        if (c == 47) return null;
        if (c == 93) {
          hostEnd = i;
          break;
        }
        if (c >= 65 && c <= 90) hasUpper = true;
        i++;
      }
      if (hostEnd <= hostStart) return null;
      final slash = url.indexOf('/', hostEnd + 1);
      end = slash < 0 ? len : slash;
      if (hostEnd + 1 < end && url.codeUnitAt(hostEnd + 1) == 58) {
        colon = hostEnd + 1;
      }
    } else {
      while (end < len) {
        final c = url.codeUnitAt(end);
        if (c == 47) break;
        if (c == 58 && colon < 0) {
          colon = end;
          hostEnd = end;
        } else if (colon < 0 && c >= 65 && c <= 90) {
          hasUpper = true;
        }
        end++;
      }
      if (end <= start) return null;
      if (hostEnd < 0) hostEnd = end;
      if (hostEnd == start) colon = -1;
    }
    var nonStdPort = false;
    if (colon >= 0) {
      final pLen = end - colon - 1;
      if (pLen > 0 &&
          !(pLen == 2 &&
              url.codeUnitAt(colon + 1) == 56 &&
              url.codeUnitAt(colon + 2) == 48) &&
          !(pLen == 3 &&
              url.codeUnitAt(colon + 1) == 52 &&
              url.codeUnitAt(colon + 2) == 52 &&
              url.codeUnitAt(colon + 3) == 51)) {
        nonStdPort = true;
      }
    }
    return (
      host: url.substring(hostStart, hostEnd == start ? end : hostEnd),
      nonStdPort: nonStdPort,
      hasUpper: hasUpper,
    );
  }

  static bool _isIpHost(String host) {
    if (host.isEmpty) return false;
    final c = host.codeUnitAt(0);
    return ((c >= 48 && c <= 57) || host.contains(':')) &&
        InternetAddress.tryParse(host) != null;
  }

  // 零分配识别 B 站小众运营商边缘节点：cn-<city>-<gd|fx|cc|se|wasu>-...
  static bool _isMinorIspHost(String host) {
    final len = host.length;
    if (len < 10 ||
        host.codeUnitAt(0) != 99 ||
        host.codeUnitAt(1) != 110 ||
        host.codeUnitAt(2) != 45) {
      return false;
    }
    final i = host.indexOf('-', 3) + 1;
    if (i <= 3 || i + 3 > len) return false;
    final c0 = host.codeUnitAt(i);
    final c1 = host.codeUnitAt(i + 1);
    if (host.codeUnitAt(i + 2) == 45) {
      return (c0 == 103 && c1 == 100) || // gd 广电
          (c0 == 102 && c1 == 120) || // fx 鹏博士/方正
          (c0 == 99 && c1 == 99) || // cc 蓝汛
          (c0 == 115 && c1 == 101); // se 首云
    }
    return i + 5 <= len &&
        c0 == 119 &&
        c1 == 97 &&
        host.codeUnitAt(i + 2) == 115 &&
        host.codeUnitAt(i + 3) == 117 &&
        host.codeUnitAt(i + 4) == 45; // wasu 华数
  }

  // 单趟按首字节分流匹配 13 个 B 站 PCDN/MCDN 特征子串（刻意排除 bcache 以免误伤 hk_bcache）
  static bool _hasPcdnKeyword(String host) {
    final limit = host.length - 3;
    for (var i = 0; i <= limit; i++) {
      final hit = switch (host.codeUnitAt(i)) {
        109 => host.startsWith('mcdn', i) || host.startsWith('mountaintoys', i),
        115 => host.startsWith('szbdyd', i) || host.startsWith('saxysec', i),
        112 =>
          host.startsWith('pcdn', i) ||
              host.startsWith('p2p', i) ||
              host.startsWith('pkoplink', i),
        120 => host.startsWith('xycdn', i),
        111 => host.startsWith('onething', i),
        98 => host.startsWith('bsccdn', i),
        117 => host.startsWith('uhabo', i),
        103 => host.startsWith('gjfzpt', i),
        106 => host.startsWith('jomodns', i),
        _ => false,
      };
      if (hit) return true;
    }
    return false;
  }

  static int _checkStaticScanned(String host, bool nonStdPort, bool hasUpper) {
    if ((_flags & _fStatic) == 0) return 0;
    if (blockNonStdPort && nonStdPort) return blockReasonNonStdPort;
    if (blockIpHost && _isIpHost(host)) return blockReasonIpHost;
    if (blockMinorIsp && _isMinorIspHost(host)) return blockReasonMinorIsp;
    if (blockPcdnDomain && _hasPcdnKeyword(hasUpper ? host.toLowerCase() : host)) {
      return blockReasonPcdnDomain;
    }
    return 0;
  }

  static int checkStaticBlock(String url, String host) {
    final scanned = _scanUrl(url);
    return _checkStaticScanned(
      host,
      scanned?.nonStdPort ?? false,
      scanned?.hasUpper ?? true,
    );
  }

  static void invalidateHostCache() {
    _directHosts.clear();
    _cacheGeneration++;
  }

  static void invalidateLocalPrefix() {
    _cachedLocalPrefix = null;
    _directHosts.clear();
    _cacheGeneration++;
  }

  static int? get cachedLocalPrefix => _cachedLocalPrefix;

  static int _globalUnicastPrefix16(InternetAddress addr) {
    if (addr.type != InternetAddressType.IPv6) return 0;
    final raw = addr.rawAddress;
    if (raw.length != 16 || (raw[0] & 0xE0) != 0x20) return 0;
    return (raw[0] << 8) | raw[1];
  }

  static Future<int> getLocalPrefix({bool forceRefresh = false}) {
    if (!forceRefresh) {
      final cached = _cachedLocalPrefix;
      if (cached != null) return Future<int>.value(cached);
    }
    final inFlight = _inFlightLocalProbe;
    if (inFlight != null) return inFlight;

    final future = _probeLocalPrefix();
    _inFlightLocalProbe = future;
    return future.whenComplete(() {
      if (identical(_inFlightLocalProbe, future)) {
        _inFlightLocalProbe = null;
      }
    });
  }

  static Future<int> _probeLocalPrefix() async {
    if (Platform.isAndroid) {
      try {
        return _cachedLocalPrefix = PiliAndroidHelper.activeIpv6Prefix16();
      } catch (_) {
        return _cachedLocalPrefix = -1;
      }
    }
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv6,
        includeLoopback: false,
        includeLinkLocal: false,
      ).timeout(const Duration(seconds: 2));

      var firstGlobal = -1;
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          final p = _globalUnicastPrefix16(addr);
          if (p == 0) continue;
          if (ispIndexOf(p) >= 0) {
            _cachedLocalPrefix = p;
            return p;
          }
          if (firstGlobal < 0) firstGlobal = p;
        }
      }
      _cachedLocalPrefix = firstGlobal;
      return firstGlobal;
    } catch (_) {
      _cachedLocalPrefix = -1;
      return -1;
    }
  }

  static bool shouldBlock(int localPrefix, int remotePrefix) {
    if (remotePrefix <= 0) return false;
    if (mode == modeAll) return localPrefix != remotePrefix;
    final li = ispIndexOf(localPrefix);
    final ri = ispIndexOf(remotePrefix);
    return li >= 0 && ri >= 0 && ((matrix >> (li * 3 + ri)) & 1) != 0;
  }

  static Future<int> _lookupBlockedIpv6Prefix(
    String host,
    int localPrefix, {
    bool checkLiteral = true,
  }) async {
    if (checkLiteral && host.isNotEmpty) {
      final c = host.codeUnitAt(0);
      if ((c >= 48 && c <= 57) || host.contains(':')) {
        final literal = InternetAddress.tryParse(host);
        if (literal != null) {
          final p = _globalUnicastPrefix16(literal);
          return shouldBlock(localPrefix, p) ? p : 0;
        }
      }
    }
    try {
      final addrs = await InternetAddress.lookup(
        host,
        type: InternetAddressType.IPv6,
      ).timeout(const Duration(milliseconds: 1200));
      for (final addr in addrs) {
        final p = _globalUnicastPrefix16(addr);
        if (p == 0) continue;
        if (shouldBlock(localPrefix, p)) return p;
        if (!strictMatch) return 0;
      }
      return 0;
    } catch (_) {
      return 0;
    }
  }

  // 探测 301/302/307/308 跳转目标，单次 RTT 顺带检查静态异常节点与跨网 IPv6
  static Future<(String? url, int blockedReason, String? targetHost)>
  _probeRedirect(
    String url,
    String host,
    int localPrefix,
    bool checkStatic,
    bool checkIpv6,
    Map<String, int> hostCache, {
    bool bypassDirectCache = false,
  }) async {
    if (!bypassDirectCache && directHostCache && _directHosts.contains(host)) {
      if (cacheAudit) {
        unawaited(
          _auditDirectHost(url, host, localPrefix, checkStatic, checkIpv6),
        );
      }
      return (url, 0, null);
    }
    var curUrl = url;
    String? lastTargetHost;
    for (var hop = 0; hop < 3; hop++) {
      try {
        final curUri = Uri.parse(curUrl);
        final req = await _probeClient
            .getUrl(curUri)
            .timeout(const Duration(milliseconds: 1200));
        req.followRedirects = false;
        req.headers.set(HttpHeaders.userAgentHeader, _probeUa);
        req.headers.set(HttpHeaders.rangeHeader, 'bytes=0-0');
        req.headers.set(HttpHeaders.refererHeader, 'https://www.bilibili.com/');
        final res = await req.close().timeout(
          const Duration(milliseconds: 1200),
        );
        final status = res.statusCode;
        final location = res.headers.value(HttpHeaders.locationHeader);
        if (status >= 301 &&
            status <= 308 &&
            status != 304 &&
            status != 305 &&
            location != null &&
            location.isNotEmpty) {
          res.drain<void>().ignore();
          final nextUrl = curUri.resolve(location).toString();
          final scanned = _scanUrl(nextUrl);
          lastTargetHost = scanned?.host;
          if (scanned != null) {
            final nextHost = scanned.host;
            if (checkStatic) {
              final staticBlocked = _checkStaticScanned(
                nextHost,
                scanned.nonStdPort,
                scanned.hasUpper,
              );
              if (staticBlocked != 0) return (null, staticBlocked, nextHost);
            }
            if (checkIpv6 && localPrefix > 0) {
              final blocked = hostCache[nextHost] ??=
                  await _lookupBlockedIpv6Prefix(
                    nextHost,
                    localPrefix,
                    checkLiteral: !(checkStatic && blockIpHost),
                  );
              if (blocked != 0) return (null, blocked, nextHost);
            }
          }
          curUrl = nextUrl;
          continue;
        }
        if (res.contentLength >= 0 && res.contentLength <= 64) {
          res.drain<void>().ignore();
        } else {
          res.listen((_) {}).cancel();
        }
        if (!bypassDirectCache &&
            directHostCache &&
            hop == 0 &&
            status >= 200 &&
            status < 300) {
          _directHosts.add(host);
        }
        return (curUrl, 0, lastTargetHost);
      } catch (_) {
        return probeTimeoutBlock
            ? (null, blockReasonProbeTimeout, lastTargetHost)
            : (curUrl, 0, lastTargetHost);
      }
    }
    return (curUrl, 0, lastTargetHost);
  }

  static Future<void> _auditDirectHost(
    String url,
    String host,
    int localPrefix,
    bool checkStatic,
    bool checkIpv6,
  ) async {
    if (!_auditingHosts.add(host)) return;
    try {
      final (resolvedUrl, blocked, targetHost) = await _probeRedirect(
        url,
        host,
        localPrefix,
        checkStatic,
        checkIpv6,
        <String, int>{},
        bypassDirectCache: true,
      );
      if (blocked != 0) {
        _directHosts.remove(host);
        final route = targetHost != null && targetHost != host
            ? '${describeHost(host)} → ${describeHost(targetHost)}'
            : describeHost(host);
        showCdnSwitchToast(
          '缓存复核翻车：$route 实测命中${describeReason(blocked)}',
          style: CdnToastStyle.cacheAnomaly,
          displayTime: const Duration(seconds: 5),
        );
      } else if (resolvedUrl != null && resolvedUrl != url) {
        _directHosts.remove(host);
        final next = targetHost ?? extractHost(resolvedUrl);
        final route = next != null && next != host
            ? '${describeHost(host)} → ${describeHost(next)}'
            : describeHost(host);
        showCdnSwitchToast(
          '缓存复核翻车：$route 实测已 302 跳转（目标放行）',
          style: CdnToastStyle.cacheAnomaly,
          displayTime: const Duration(seconds: 5),
        );
      }
    } finally {
      _auditingHosts.remove(host);
    }
  }

  static Future<void> _auditBlockedHost(
    String url,
    String host,
    int cachedReason,
    int localPrefix,
    bool checkIpv6FirstHop,
    bool runProbe,
    bool checkStatic,
    bool checkIpv6OnRedirect,
  ) async {
    if (!_auditingHosts.add(host)) return;
    try {
      if (checkIpv6FirstHop) {
        final ipv6Blocked = await _lookupBlockedIpv6Prefix(host, localPrefix);
        if (ipv6Blocked != 0) return;
      }
      if (runProbe) {
        final (_, redirectBlocked, _) = await _probeRedirect(
          url,
          host,
          localPrefix,
          checkStatic,
          checkIpv6OnRedirect,
          <String, int>{},
          bypassDirectCache: true,
        );
        if (redirectBlocked != 0) return;
      }
      showCdnSwitchToast(
        '缓存复核误杀：${describeHost(host)} 原拦（${describeReason(cachedReason)}），复测已放行',
        style: CdnToastStyle.cacheAnomaly,
        displayTime: const Duration(seconds: 5),
      );
    } finally {
      _auditingHosts.remove(host);
    }
  }

  static Future<(String? finalUrl, String host, int blocked)> _evalCandidate(
    String url,
    int flags,
    int localPrefix,
    bool checkIpv6FirstHop,
    bool checkIpv6OnRedirect,
    bool runProbe,
    Map<String, int> hostCache,
  ) async {
    final scanned = _scanUrl(url);
    if (scanned == null) return (null, '', 0);
    final host = scanned.host;
    final staticActive = (flags & _fStatic) != 0;
    if (staticActive) {
      final staticBlocked = _checkStaticScanned(
        host,
        scanned.nonStdPort,
        scanned.hasUpper,
      );
      if (staticBlocked != 0) return (null, host, staticBlocked);
    }
    final probeCheckStatic = (flags & _fProbeCheckStatic) != 0;
    final cached = hostCache[host];
    if (cached != null && cached != 0) {
      if (cacheAudit) {
        unawaited(
          _auditBlockedHost(
            url,
            host,
            cached,
            localPrefix,
            checkIpv6FirstHop,
            runProbe,
            probeCheckStatic,
            checkIpv6OnRedirect,
          ),
        );
      }
      return (null, host, cached);
    }
    if (checkIpv6FirstHop && cached == null) {
      final ipv6Blocked = await _lookupBlockedIpv6Prefix(
        host,
        localPrefix,
        checkLiteral: !(staticActive && blockIpHost),
      );
      hostCache[host] = ipv6Blocked;
      if (ipv6Blocked != 0) return (null, host, ipv6Blocked);
    }
    var finalUrl = url;
    if (runProbe) {
      final (resolvedUrl, redirectBlocked, _) = await _probeRedirect(
        url,
        host,
        localPrefix,
        probeCheckStatic,
        checkIpv6OnRedirect,
        hostCache,
      );
      if (redirectBlocked != 0) {
        hostCache[host] = redirectBlocked;
        return (null, host, redirectBlocked);
      }
      if ((flags & _fUseRedirect) != 0 && resolvedUrl != null) {
        finalUrl = resolvedUrl;
      }
    }
    return (finalUrl, host, 0);
  }

  static Future<CrossIspPickResult?> pickCandidate(
    Iterable<String> playUrls, {
    required List<CDNService> cdnPriority,
    required int startCdnIndex,
    required Map<String, int> hostCache,
    bool isAudio = false,
  }) async {
    if (!active) return null;
    final flags = _flags;
    var localPrefix = 0;
    if ((flags & (_fIpv6 | _fProbeCheckIpv6)) != 0) {
      final p = _cachedLocalPrefix ?? await getLocalPrefix();
      if (p > 0 && (mode != modeMatrix || ispIndexOf(p) >= 0)) {
        localPrefix = p;
      }
    }
    final checkIpv6FirstHop = (flags & _fIpv6) != 0 && localPrefix > 0;
    final checkIpv6OnRedirect = (flags & _fProbeCheckIpv6) != 0 && localPrefix > 0;
    final runProbe =
        (flags & _fNeedProbe) != 0 &&
        (checkIpv6OnRedirect ||
            (flags & (_fProbeCheckStatic | _fUseRedirect)) != 0 ||
            ((flags & (_fPcdnProbe | _fIpv6Probe)) != 0 && probeTimeoutBlock));
    if (!checkIpv6FirstHop && (flags & _fStatic) == 0 && !runProbe) return null;

    var firstBlockedReason = 0;

    for (var i = startCdnIndex; i < cdnPriority.length; i++) {
      final cdn = cdnPriority[i];
      var checkedMirror = false;
      if (cdn == CDNService.backupUrl || (isAudio && VideoUtils.disableAudioCDN)) {
        String? first;
        for (final url in playUrls) {
          if (!VideoUtils.isMirrorCandidate(url)) continue;
          if (url == first) continue;
          first ??= url;
          checkedMirror = true;
          final (finalUrl, host, blocked) = await _evalCandidate(
            url,
            flags,
            localPrefix,
            checkIpv6FirstHop,
            checkIpv6OnRedirect,
            runProbe,
            hostCache,
          );
          if (finalUrl != null) {
            if (firstBlockedReason == 0 && finalUrl == url) return null;
            return (
              url: finalUrl,
              cdnIndex: i,
              cdn: cdn,
              host: finalUrl == url ? host : (extractHost(finalUrl) ?? host),
              blockedPrefix: firstBlockedReason,
              switchedCdn: i != startCdnIndex,
            );
          }
          if (firstBlockedReason == 0 && blocked != 0) {
            firstBlockedReason = blocked;
          }
        }
      }
      if (!checkedMirror) {
        final url = VideoUtils.getCdnUrl(
          playUrls,
          defaultCDNService: cdn,
          isAudio: isAudio,
        );
        final (finalUrl, host, blocked) = await _evalCandidate(
          url,
          flags,
          localPrefix,
          checkIpv6FirstHop,
          checkIpv6OnRedirect,
          runProbe,
          hostCache,
        );
        if (finalUrl != null) {
          if (firstBlockedReason == 0 && finalUrl == url) return null;
          return (
            url: finalUrl,
            cdnIndex: i,
            cdn: cdn,
            host: finalUrl == url ? host : (extractHost(finalUrl) ?? host),
            blockedPrefix: firstBlockedReason,
            switchedCdn: i != startCdnIndex,
          );
        }
        if (firstBlockedReason == 0 && blocked != 0) {
          firstBlockedReason = blocked;
        }
      }
    }

    if (firstBlockedReason == 0) return null;
    return (
      url: null,
      cdnIndex: startCdnIndex,
      cdn: cdnPriority[startCdnIndex],
      host: '',
      blockedPrefix: firstBlockedReason,
      switchedCdn: false,
    );
  }
}

final class _GuardScheduleObserver with WidgetsBindingObserver {
  bool _observing = false;
  Timer? _timer;

  void update(
    bool needTimer,
    int start,
    int end,
    bool inWindow,
    DateTime? now,
  ) {
    _timer?.cancel();
    _timer = null;
    if (needTimer != _observing) {
      _observing = needTimer;
      if (needTimer) {
        WidgetsBinding.instance.addObserver(this);
      } else {
        WidgetsBinding.instance.removeObserver(this);
      }
    }
    if (!needTimer) return;
    final cur = now!;
    final t = cur.hour * 60 + cur.minute;
    var minutes = (inWindow ? end : start) - t;
    if (minutes < 1) minutes += 1440;
    _timer = Timer(
      Duration(seconds: minutes * 60 - cur.second + 1),
      CrossIspIpv6.compile,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_observing) return;
    if (state == AppLifecycleState.resumed) {
      CrossIspIpv6.compile();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
      _timer = null;
    }
  }
}