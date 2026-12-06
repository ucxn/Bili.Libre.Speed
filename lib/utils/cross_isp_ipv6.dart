import 'dart:async';
import 'dart:io';

import 'package:PiliBro/models/common/video/cdn_type.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:PiliBro/utils/video_utils.dart';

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

  static const int prefixCu = 0x2408;
  static const int prefixCm = 0x2409;
  static const int prefixCt = 0x240e;

  static const List<({String name, int prefix})> matrixIsps = [
    (name: '联通', prefix: prefixCu),
    (name: '移动', prefix: prefixCm),
    (name: '电信', prefix: prefixCt),
  ];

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
  static bool showToast = Pref.avoidCrossIspIpv6Toast;

  static int? _cachedLocalPrefix;
  static Future<int>? _inFlightLocalProbe;
  static int _cacheGeneration = 0;
  static int get cacheGeneration => _cacheGeneration;

  static bool isActiveNow() {
    if (!enabled) return false;
    final s = startMinutes;
    final e = endMinutes;
    if (s == e) return true;
    final now = DateTime.now();
    final cur = now.hour * 60 + now.minute;
    return s < e ? (cur >= s && cur < e) : (cur >= s || cur < e);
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

  static void invalidateLocalPrefix() {
    _cachedLocalPrefix = null;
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
    int localPrefix,
  ) async {
    final literal = InternetAddress.tryParse(host);
    if (literal != null) {
      final p = _globalUnicastPrefix16(literal);
      return shouldBlock(localPrefix, p) ? p : 0;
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

  // 探测 301/302/307/308 跳转目标，拦截融合调度把流量 302 到跨网 IPv6 边缘节点的情况
  static Future<(String? url, int blockedPrefix)> _probeRedirect(
    String url,
    int localPrefix,
    Map<String, int> hostCache,
  ) async {
    var curUrl = url;
    for (var hop = 0; hop < 3; hop++) {
      try {
        final req = await _probeClient
            .getUrl(Uri.parse(curUrl))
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
          final nextUrl = Uri.parse(curUrl).resolve(location).toString();
          final nextHost = extractHost(nextUrl);
          if (nextHost != null) {
            final blocked =
                hostCache[nextHost] ??= await _lookupBlockedIpv6Prefix(
                  nextHost,
                  localPrefix,
                );
            if (blocked != 0) return (null, blocked);
          }
          curUrl = nextUrl;
          continue;
        }
        if (res.contentLength >= 0 && res.contentLength <= 64) {
          res.drain<void>().ignore();
        } else {
          res.listen((_) {}).cancel();
        }
        return (curUrl, 0);
      } catch (_) {
        return (curUrl, 0);
      }
    }
    return (curUrl, 0);
  }

  static Future<CrossIspPickResult?> pickCandidate(
    Iterable<String> playUrls, {
    required List<CDNService> cdnPriority,
    required int startCdnIndex,
    required Map<String, int> hostCache,
    bool isAudio = false,
  }) async {
    final localPrefix = await getLocalPrefix();
    if (localPrefix <= 0) return null;
    if (mode == modeMatrix && ispIndexOf(localPrefix) < 0) return null;

    var firstBlockedPrefix = 0;

    for (var i = startCdnIndex; i < cdnPriority.length; i++) {
      final cdn = cdnPriority[i];
      for (final url in VideoUtils.iterCdnCandidateUrls(
        playUrls,
        defaultCDNService: cdn,
        isAudio: isAudio,
      )) {
        final host = extractHost(url);
        if (host == null) continue;
        final blocked =
            hostCache[host] ??= await _lookupBlockedIpv6Prefix(
              host,
              localPrefix,
            );
        if (blocked != 0) {
          if (firstBlockedPrefix == 0) firstBlockedPrefix = blocked;
          continue;
        }
        final (resolvedUrl, redirectBlocked) = await _probeRedirect(
          url,
          localPrefix,
          hostCache,
        );
        if (redirectBlocked != 0) {
          hostCache[host] = redirectBlocked;
          if (firstBlockedPrefix == 0) firstBlockedPrefix = redirectBlocked;
          continue;
        }
        final finalUrl = resolvedUrl ?? url;
        if (firstBlockedPrefix == 0 && finalUrl == url) return null;
        return (
          url: finalUrl,
          cdnIndex: i,
          cdn: cdn,
          host: extractHost(finalUrl) ?? host,
          blockedPrefix: firstBlockedPrefix,
          switchedCdn: i != startCdnIndex,
        );
      }
    }

    if (firstBlockedPrefix == 0) return null;
    return (
      url: null,
      cdnIndex: startCdnIndex,
      cdn: cdnPriority[startCdnIndex],
      host: '',
      blockedPrefix: firstBlockedPrefix,
      switchedCdn: false,
    );
  }
}