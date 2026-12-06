import 'dart:async';
import 'dart:io';

import 'package:PiliBro/models/common/video/cdn_type.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:PiliBro/utils/video_utils.dart';

typedef CrossIspPickResult = ({
  String url,
  int cdnIndex,
  CDNService cdn,
  String host,
  int blockedPrefix,
  int blockedCount,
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

  static int? _cachedLocalPrefix;
  static Future<int>? _inFlightLocalProbe;

  static int ispIndexOf(int prefix16) => switch (prefix16) {
    prefixCu => 0,
    prefixCm => 1,
    prefixCt => 2,
    _ => -1,
  };

  static String formatPrefixHex(int prefix16) =>
      '${prefix16.toRadixString(16).padLeft(4, '0')}::/16';

  static String describePrefix(int prefix16) => switch (prefix16) {
    prefixCu => '联通 2408::/16',
    prefixCm => '移动 2409::/16',
    prefixCt => '电信 240e::/16',
    _ => formatPrefixHex(prefix16),
  };

  static String shortPeerLabel(int prefix16) => switch (prefix16) {
    prefixCu => '联通 2408::/16',
    prefixCm => '移动 2409::/16',
    prefixCt => '电信 240e::/16',
    _ => formatPrefixHex(prefix16),
  };

  static String formatMinutes(int minutes) {
    final m = minutes.clamp(0, 1439);
    final h = m ~/ 60;
    final mm = m - h * 60;
    return '${h.toString().padLeft(2, '0')}:${mm.toString().padLeft(2, '0')}';
  }

  static bool isWithinActiveWindow([DateTime? now]) {
    final start = Pref.avoidCrossIspIpv6Start;
    final end = Pref.avoidCrossIspIpv6End;
    if (start == end) return true;
    final t = now ?? DateTime.now();
    final cur = t.hour * 60 + t.minute;
    return start < end ? (cur >= start && cur < end) : (cur >= start || cur < end);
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

      int firstGlobal = -1;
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

  static bool shouldBlock(
    int localPrefix,
    int remotePrefix, {
    int? mode,
    int? matrix,
  }) {
    if (localPrefix <= 0 || remotePrefix <= 0) return false;
    final m = mode ?? Pref.avoidCrossIspIpv6Mode;
    if (m == modeAll) {
      return localPrefix != remotePrefix;
    }
    final li = ispIndexOf(localPrefix);
    final ri = ispIndexOf(remotePrefix);
    if (li < 0 || ri < 0) return false;
    final mask = matrix ?? Pref.avoidCrossIspIpv6Matrix;
    return ((mask >> (li * 3 + ri)) & 1) != 0;
  }

  static Future<int> _lookupFirstIpv6Prefix(String host) async {
    final literal = InternetAddress.tryParse(host);
    if (literal != null) {
      return _globalUnicastPrefix16(literal);
    }
    try {
      final addrs = await InternetAddress.lookup(
        host,
        type: InternetAddressType.any,
      ).timeout(const Duration(milliseconds: 1200));
      for (final addr in addrs) {
        final p = _globalUnicastPrefix16(addr);
        if (p != 0) return p;
      }
      return 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<CrossIspPickResult?> pickCandidate(
    Iterable<String> playUrls, {
    required List<CDNService> cdnPriority,
    required int startCdnIndex,
    bool isAudio = false,
  }) async {
    if (!Pref.avoidCrossIspIpv6Enable || !isWithinActiveWindow()) {
      return null;
    }
    final localPrefix = await getLocalPrefix();
    if (localPrefix <= 0) return null;

    final mode = Pref.avoidCrossIspIpv6Mode;
    final matrix = Pref.avoidCrossIspIpv6Matrix;
    if (mode == modeMatrix && ispIndexOf(localPrefix) < 0) {
      return null;
    }

    final hostPrefixCache = <String, int>{};
    int? firstBlockedPrefix;
    var blockedCount = 0;

    for (var i = startCdnIndex; i < cdnPriority.length; i++) {
      final cdn = cdnPriority[i];
      final candidates = VideoUtils.getCdnCandidateUrls(
        playUrls,
        defaultCDNService: cdn,
        isAudio: isAudio,
      );
      for (final url in candidates) {
        final host = Uri.tryParse(url)?.host;
        if (host == null || host.isEmpty) {
          return null;
        }
        final remotePrefix =
            hostPrefixCache[host] ??= await _lookupFirstIpv6Prefix(host);
        if (!shouldBlock(localPrefix, remotePrefix, mode: mode, matrix: matrix)) {
          if (blockedCount == 0) {
            return null;
          }
          return (
            url: url,
            cdnIndex: i,
            cdn: cdn,
            host: host,
            blockedPrefix: firstBlockedPrefix!,
            blockedCount: blockedCount,
            switchedCdn: i != startCdnIndex,
          );
        }
        blockedCount++;
        firstBlockedPrefix ??= remotePrefix;
      }
    }

    // 全部候选均命中拦截时，兜底保留原顺位 CDN
    return null;
  }
}
