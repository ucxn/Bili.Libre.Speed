import 'package:PiliBro/http/loading_state.dart';
import 'package:PiliBro/http/video.dart';
import 'package:PiliBro/models/common/video/video_type.dart';
import 'package:PiliBro/models/video/play/url.dart';

typedef _LastVideo = ({
  String bvid,
  int cid,
  int quality,
  String preferredCodec,
  VideoType videoType,
  bool tryLook,
  int? epId,
  int? seasonId,
});

class CdnLastVideoSnapshot {
  const CdnLastVideoSnapshot({
    required this.playUrl,
    required this.quality,
    required this.preferredCodec,
  });

  final PlayUrlModel playUrl;
  final int quality;
  final String? preferredCodec;

  List<VideoItem> get videos {
    final all = playUrl.dash?.video ?? const <VideoItem>[];
    if (all.isEmpty) return const <VideoItem>[];
    final exact = all.where((item) => item.id == quality).toList(growable: false);
    if (exact.isNotEmpty) return exact;
    final fallbackQuality = all.first.id;
    return all
        .where((item) => item.id == fallbackQuality)
        .toList(growable: false);
  }
}

abstract final class CdnLastVideoService {
  static _LastVideo? _latest;

  static Future<void> remember({
    required String bvid,
    required int cid,
    required int quality,
    required String preferredCodec,
    required VideoType videoType,
    required bool tryLook,
    int? epId,
    int? seasonId,
  }) {
    _latest = (
      bvid: bvid,
      cid: cid,
      quality: quality,
      preferredCodec: preferredCodec,
      videoType: videoType,
      tryLook: tryLook,
      epId: epId,
      seasonId: seasonId,
    );
    return Future<void>.value();
  }

  static Future<CdnLastVideoSnapshot?> load() async {
    final raw = _latest;
    if (raw == null) return null;

    final result = await VideoHttp.videoUrl(
      bvid: raw.bvid,
      cid: raw.cid,
      qn: raw.quality,
      epid: raw.epId,
      seasonId: raw.seasonId,
      tryLook: raw.tryLook,
      videoType: raw.videoType,
    );
    if (result case Success(:final response)) {
      final snapshot = CdnLastVideoSnapshot(
        playUrl: response,
        quality: raw.quality,
        preferredCodec: raw.preferredCodec,
      );
      return snapshot.videos.isEmpty ? null : snapshot;
    }
    return null;
  }
}
