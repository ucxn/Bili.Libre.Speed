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
  static const int defaultMatrix = 0xEE;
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

  static const List<CDNService> _domesticFallbackCdns = [
    CDNService.alib,
    CDNService.alio1,
    CDNService.cosb,
    CDNService.coso1,
    CDNService.hwb,
    CDNService.hwo1,
    CDNService.hw_08c,
    CDNService.hw_08h,
    CDNService.hw_08ct,
    CDNService.tf_hw,
    CDNService.tf_tx,
  ];

  static final HttpClient _probeClient = HttpClient()
    ..autoUncompress = false
    ..idleTimeout = const Duration(seconds: 10);

  // 常驻内存的配置镜像，仅在设置弹窗改动时更新，起播时不碰本地存储
  static bool enabled = Pref.avoidCrossIspIpv6Enable;
  static int mode = Pref.avoidCrossIspIpv6Mode;
  static int matrix = Pref.avoidCrossIspIpv6Matrix;
  static int startMinutes = Pref.avoidCrossIspIpv6Start;
  static int endMinutes = Pref.avoidCrossIspIpv6End;

  static int? _cachedLocalPrefix;
  static Future<int>? _inFlightLocalProbe;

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

  // 直接查 AAAA 并遍历全部返回记录，任一记录命中跨网即返回其 /16 前缀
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
        if (shouldBlock(localPrefix, p)) return p;
      }
      return 0;
    } catch (_) {
      return 0;
    }
  }

  // 探测 301/302/307/308 跳转目标，拦截调度节点把流量 302 到跨网 IPv6 边缘节点的情况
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

    Future<CrossIspPickResult?> tryCdn(CDNService cdn, int cdnIdx) async {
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
          if (firstBlockedPrefix == 0) firstBlockedPrefix = redirectBlocked;
          continue;
        }
        if (firstBlockedPrefix == 0) return null;
        final finalUrl = resolvedUrl ?? url;
        return (
          url: finalUrl,
          cdnIndex: cdnIdx,
          cdn: cdn,
          host: extractHost(finalUrl) ?? host,
          blockedPrefix: firstBlockedPrefix,
          switchedCdn: cdnIdx != startCdnIndex,
        );
      }
      return null;
    }

    for (var i = startCdnIndex; i < cdnPriority.length; i++) {
      final pick = await tryCdn(cdnPriority[i], i);
      if (pick != null) return pick;
      if (firstBlockedPrefix == 0) return null;
    }

    // 用户配置的 CDN 顺序全部命中跨网 IPv6 时，再顺延尝试其余国内镜像节点
    for (final cdn in _domesticFallbackCdns) {
      if (cdnPriority.contains(cdn)) continue;
      final pick = await tryCdn(cdn, -1);
      if (pick != null) return pick;
    }

    return (
      url: null,
      cdnIndex: -1,
      cdn: cdnPriority[startCdnIndex],
      host: '',
      blockedPrefix: firstBlockedPrefix,
      switchedCdn: false,
    );
  }
}
