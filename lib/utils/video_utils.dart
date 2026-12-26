import 'package:PiliBro/models/common/video/base_quality.dart';
import 'package:PiliBro/models/common/video/cdn_type.dart';
import 'package:PiliBro/models/common/video/video_decode_type.dart';
import 'package:PiliBro/models/video/play/url.dart'
    show AudioItem, VideoItem, FormatItem;
import 'package:PiliBro/models_new/live/live_room_play_info/codec.dart';
import 'package:PiliBro/utils/connectivity_utils.dart';
import 'package:PiliBro/utils/extension/iterable_ext.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;

abstract final class VideoUtils {
  static List<CDNService> get cdnServices => Pref.defaultCDNServices;
  static List<CDNService> get cdnServicesCellular =>
      Pref.defaultCDNServicesCellular;
  static List<CDNService> get effectiveCdnServices =>
      ConnectivityUtils.current?.useCellularPreferences == true
      ? cdnServicesCellular
      : cdnServices;
  static CDNService get cdnService => effectiveCdnServices.first;
  static String? liveCdnUrl = Pref.liveCdnUrl;
  static bool disableAudioCDN = Pref.disableAudioCDN;

  static const _proxyTf = 'proxy-tf-all-ws.bilivideo.com';

  static final _mirrorRegex = RegExp(
    r'^https?://(?:upos-\w+-(?!302)\w+|(?:upos|proxy)-tf-[^/]+)\.(?:bilivideo|akamaized)\.(?:com|net)/upgcxcode',
  );

  static final _mCdnTfRegex = RegExp(
    r'^https?://(?:(?:(?:\d{1,3}\.){3}\d{1,3}|[^/]+\.mcdn\.bilivideo\.(?:com|cn|net))(?:\:\d{1,5})?/v\d/resource)',
  );

  static String getCdnUrl(
    Iterable<String> urls, {
    CDNService? defaultCDNService,
    bool isAudio = false,
  }) {
    defaultCDNService ??= cdnService;

    if (defaultCDNService == CDNService.baseUrl) {
      return urls.first;
    }

    if (isAudio && disableAudioCDN) defaultCDNService = CDNService.backupUrl;

    if (defaultCDNService == CDNService.akamai) {
      // Akamai URLs have their own signature (e.g. hdnts). Replacing another
      // CDN's host preserves the wrong signature and results in HTTP 403.
      // Keep the API-provided URL intact, including its encoded query string.
      return urls.firstWhere(
        (url) => Uri.tryParse(url)?.host == CDNService.akamai.host,
        orElse: () => urls.first,
      );
    }

    String? mcdnTf;
    String? mcdnUpgcxcode;

    String last = '';
    for (final url in urls) {
      last = url;
      if (_mirrorRegex.hasMatch(url)) {
        if (hasOsMcdn(url)) {
          // upos-sz-mirrorcoso1.bilivideo.com os=mcdn
          mcdnUpgcxcode = url;
          continue;
        } else {
          if (defaultCDNService == CDNService.backupUrl) {
            return url;
          }
          final host = defaultCDNService.host;
          return host == null ? url : _replaceHost(url, host);
        }
      }

      if (_mCdnTfRegex.hasMatch(url)) {
        mcdnTf = url;
        continue;
      }

      // upos-\w*-302.* & bcache & mcdn host but upgcxcode path
      final schemeEnd = url.indexOf('://');
      final slash = schemeEnd < 0 ? -1 : url.indexOf('/', schemeEnd + 3);
      if (slash > 0 && url.startsWith('/upgcxcode/', slash)) {
        mcdnUpgcxcode ??= url;
        continue;
      }

      // may be deprecated
      if (url.contains('szbdyd.com')) {
        final uri = Uri.parse(url);
        final hostname =
            uri.queryParameters['xy_usource'] ?? defaultCDNService.host;
        return uri
            .replace(scheme: 'https', host: hostname, port: 443)
            .toString();
      }

      if (kDebugMode) {
        debugPrint('unknown cdn type: $url');
      }
    }

    if (mcdnUpgcxcode case final url?) {
      return isAudio && disableAudioCDN
          ? url
          : _replaceHost(
              url,
              defaultCDNService.host ?? CDNService.ali.host!,
              true,
            );
    }
    return mcdnTf == null
        ? last
        : Uri(
            scheme: 'https',
            host: _proxyTf,
            queryParameters: {'url': mcdnTf},
          ).toString();
  }

  static bool hasOsMcdn(String url) {
    final q = url.indexOf('?');
    if (q < 0) return false;
    var i = url.indexOf('os=mcdn', q + 1);
    while (i > q) {
      final prev = url.codeUnitAt(i - 1);
      if (prev == 63 || prev == 38) {
        final end = i + 7;
        if (end == url.length) return true;
        final next = url.codeUnitAt(end);
        if (next == 38 || next == 35) return true;
      }
      i = url.indexOf('os=mcdn', i + 7);
    }
    return false;
  }

  static bool isMirrorCandidate(String url) =>
      _mirrorRegex.hasMatch(url) && !hasOsMcdn(url);

  static String _replaceHost(String url, String host, [bool https = false]) {
    final start = url.indexOf('://') + 3;
    final slash = url.indexOf('/', start);
    final end = slash < 0 ? url.length : slash;
    final at = url.indexOf('@', start);
    final hostStart = at > -1 && at < end ? at + 1 : start;
    if (https) {
      return 'https://${url.substring(start, hostStart)}$host${url.substring(end)}';
    }
    final int hostEnd;
    if (hostStart < end && url.codeUnitAt(hostStart) == 91) {
      final close = url.indexOf(']', hostStart + 1);
      hostEnd = close > hostStart && close < end ? close + 1 : end;
    } else {
      final colon = url.indexOf(':', hostStart);
      hostEnd = colon > hostStart && colon < end ? colon : end;
    }
    return '${url.substring(0, hostStart)}$host${url.substring(hostEnd)}';
  }

  static String getLiveCdnUrl(CodecItem e, {int index = 0}) {
    final urlInfo = e.urlInfo.getOrFirst(index);
    return (liveCdnUrl ?? urlInfo.host) + e.baseUrl + urlInfo.extra;
  }

  static VideoDecodeFormatType selectCodec(
    Iterable<String> codecs,
    List<VideoDecodeFormatType> preferCodecs,
  ) {
    if (preferCodecs.isNotEmpty) {
      int bestIndex = preferCodecs.length;
      for (final e in codecs) {
        for (int i = 0; i < bestIndex; i++) {
          if (preferCodecs[i].codes.any(e.startsWith)) {
            bestIndex = i;
            if (bestIndex == 0) {
              return preferCodecs[0];
            }
            break;
          }
        }
      }
      if (bestIndex < preferCodecs.length) {
        return preferCodecs[bestIndex];
      }
    }
    return VideoDecodeFormatType.fromString(codecs.first);
  }

  static int _findAvailableVideoQuality(
    List<VideoItem> videoList,
    List<int>? acceptQuality,
    int preferQuality,
  ) {
    final highestVideoQa = videoList.first.id;
    if (preferQuality >= highestVideoQa) {
      return highestVideoQa;
    }

    if (acceptQuality != null && acceptQuality.isNotEmpty) {
      return acceptQuality.findTargetMedia((e) => e, preferQuality);
    }

    return videoList.findTargetMedia((e) => e.id, preferQuality).quality.code;
  }

  static (
    int targetQuality,
    FormatItem targetFormat,
    VideoDecodeFormatType targetDecode,
    VideoItem targetVideo,
  )
  findTargetVideo(
    List<VideoItem> videoList,
    int preferQuality,
    List<int>? acceptQuality,
    List<FormatItem> supportFormats,
    List<VideoDecodeFormatType> preferCodecs,
  ) {
    assert(videoList.isNotEmpty);

    final targetQuality = _findAvailableVideoQuality(
      videoList,
      acceptQuality,
      preferQuality,
    );

    final targetFormat = supportFormats.firstWhere(
      (e) => e.quality == targetQuality,
      orElse: () => supportFormats.first,
    );

    final targetDecode = VideoUtils.selectCodec(
      targetFormat.codecs!,
      preferCodecs,
    );

    VideoItem? fallback;
    VideoItem? matched;
    final codes = targetDecode.codes;
    for (final e in videoList) {
      if (e.id != targetQuality) continue;
      fallback ??= e;
      if (codes.any(e.codecs!.startsWith)) {
        matched = e;
        break;
      }
    }
    final targetVideo = matched ?? fallback!;

    return (targetVideo.id, targetFormat, targetDecode, targetVideo);
  }

  static AudioItem findTargetAudio(
    List<AudioItem> audioList,
    int preferQuality,
  ) {
    assert(audioList.isNotEmpty);

    final preferredRank = AudioQuality.fromCode(preferQuality).rank;
    return audioList.findTargetMedia(
      (audio) => AudioQuality.fromCode(audio.id).rank,
      preferredRank,
    );
  }
}