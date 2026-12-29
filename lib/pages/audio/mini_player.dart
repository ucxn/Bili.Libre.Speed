import 'dart:convert';
import 'dart:io' show File;

import 'package:PiliBro/common/widgets/image/network_img_layer.dart';
import 'package:PiliBro/grpc/bilibili/app/listener/v1.pbenum.dart'
    show PlaylistSource;
import 'package:PiliBro/models/common/video/video_type.dart';
import 'package:PiliBro/pages/audio/controller.dart';
import 'package:PiliBro/pages/audio/session.dart';
import 'package:PiliBro/pages/audio/view.dart';
import 'package:PiliBro/pages/video/controller.dart';
import 'package:PiliBro/plugin/pl_player/models/play_status.dart';
import 'package:PiliBro/services/audio_log_service.dart';
import 'package:PiliBro/services/pip_overlay_service.dart';
import 'package:PiliBro/services/playback_stats_service.dart';
import 'package:PiliBro/utils/desktop/win_video_host.dart';
import 'package:PiliBro/utils/page_utils.dart';
import 'package:PiliBro/utils/path_utils.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path/path.dart' as path;

typedef LastVideo = ({
  VideoType videoType,
  int aid,
  String bvid,
  int cid,
  int? epId,
  int? seasonId,
  String? title,
  String? cover,
  String? upName,
  String? upFace,
  int? progressMs,
});

typedef LastAudio = ({
  int tsMs,
  int oid,
  int cid,
  int itemType,
  int posMs,
  String? title,
  String? cover,
  String? upName,
  String? upFace,
  int? favId,
});

/// The bottom playback bar, independent of AudioFirstMode. [audioEnabled] and
/// [videoEnabled] are read once per launch: when [videoEnabled] is false the
/// video page does not record [lastVideo]; when both are false MainLayout gets
/// no miniPlayer child.
abstract final class PlaybackBar {
  static final bool audioEnabled = Pref.showAudioMiniPlayer;
  static final bool videoEnabled = Pref.showVideoMiniPlayer;

  /// The audio item left/paused most recently (pure data, decoupled from live player).
  static final lastAudio = Rxn<LastAudio>();

  /// The video page left most recently, shown when no audio session exists.
  static final lastVideo = Rxn<LastVideo>();

  static bool _videoDirty = false;
  static int _videoStageTs = 0;
  static int get videoStageTs => _videoStageTs;

  /// Pure in-memory staging when leaving a video page: zero encode, zero disk I/O.
  static void stageLastVideo(LastVideo video) {
    lastVideo.value = video;
    _videoStageTs = DateTime.now().millisecondsSinceEpoch;
    _videoDirty = true;
  }

  /// Clear video bar. Pass [immediate] on manual close to remove persisted state right away.
  static void clearLastVideo({bool immediate = false}) {
    if (immediate) {
      lastVideo.value = null;
      _videoDirty = false;
      if (Pref.restorePlaybackBarOnLaunch) {
        GStorage.setting.delete(SettingBoxKey.lastVideoState);}
      return;
    }
    if (lastVideo.value != null) {
      lastVideo.value = null;
      _videoDirty = true;
    }
  }

  /// Called only on app backgrounding (mobile) or app exit (desktop).
  static void flushPendingVideo() {
    if (!_videoDirty || !Pref.restorePlaybackBarOnLaunch) return;
    _videoDirty = false;
    final video = lastVideo.value;
    if (video == null) {
      GStorage.setting.delete(SettingBoxKey.lastVideoState);
      return;
    }
    GStorage.setting.put(
      SettingBoxKey.lastVideoState,
      jsonEncode([
        _videoStageTs,
        video.videoType.index,
        video.aid,
        video.bvid,
        video.cid,
        video.epId,
        video.seasonId,
        video.title,
        video.cover,
        video.upName,
        video.upFace,
        video.progressMs,
      ]),
    );
  }

  /// Manual close or folder switch: clear in-memory bar and remove persisted state.
  static void clearLastAudio() {
    lastAudio.value = null;
    if (Pref.restorePlaybackBarOnLaunch) {
      GStorage.setting.delete(SettingBoxKey.lastAudioState);}}

  static void saveLastAudio(LastAudio audio, {bool log = true}) {
    if (audioEnabled) {
      lastAudio.value = audio;
    }
    if (Pref.restorePlaybackBarOnLaunch) {GStorage.setting.put(
        SettingBoxKey.lastAudioState,
        jsonEncode([
          audio.tsMs,
          audio.oid,
          audio.cid,
          audio.itemType,
          audio.posMs,
          audio.title,
          audio.cover,
          audio.upName,
          audio.upFace,
          audio.favId,
        ]),
      );
    }if (log) AudioLogService.record(audio);
  }

  static LastAudio? loadSavedAudio() {
    final raw = GStorage.setting.get(SettingBoxKey.lastAudioState) as String?;
    if (raw == null || raw.isEmpty) return null;
    try {
      final list = jsonDecode(raw) as List;
      if (list.length < 10) return null;
      return (
        tsMs: (list[0] as num).toInt(),
        oid: (list[1] as num).toInt(),
        cid: (list[2] as num).toInt(),
        itemType: (list[3] as num).toInt(),
        posMs: (list[4] as num).toInt(),
        title: list[5] as String?,
        cover: list[6] as String?,
        upName: list[7] as String?,
        upFace: list[8] as String?,
        favId: (list[9] as num?)?.toInt(),
      );
    } catch (_) {
      return null;
    }
  }

  static (int, LastVideo)? _loadSavedVideo() {
    final raw = GStorage.setting.get(SettingBoxKey.lastVideoState) as String?;
    if (raw == null || raw.isEmpty) return null;
    try {
      final list = jsonDecode(raw) as List;
      if (list.length < 12) return null;
      final vtIdx = (list[1] as num).toInt();
      if (vtIdx < 0 || vtIdx >= VideoType.values.length) return null;
      return (
        (list[0] as num).toInt(),
        (
          videoType: VideoType.values[vtIdx],
          aid: (list[2] as num).toInt(),
          bvid: list[3] as String,
          cid: (list[4] as num).toInt(),
          epId: (list[5] as num?)?.toInt(),
          seasonId: (list[6] as num?)?.toInt(),
          title: list[7] as String?,
          cover: list[8] as String?,
          upName: list[9] as String?,
          upFace: list[10] as String?,
          progressMs: (list[11] as num?)?.toInt(),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  static void restoreOnLaunch() {
    if (!Pref.restorePlaybackBarOnLaunch) return;
    final a = audioEnabled ? loadSavedAudio() : null;
    final v = videoEnabled ? _loadSavedVideo() : null;
    if (a != null && (v == null || a.tsMs > v.$1)) {
      lastAudio.value = a;
    } else if (v != null) {
      _videoStageTs = v.$1;
      lastVideo.value = v.$2;
    }
  }

  static Future<void>? openAudio(LastAudio audio) {
    return AudioPage.toAudioPage(
      id: audio.favId,
      oid: audio.oid,
      subId: [audio.cid],
      itemType: audio.itemType,
      from: audio.favId != null
          ? PlaylistSource.USER_FAVOURITE
          : PlaylistSource.UP_ARCHIVE,
      extraId: audio.favId != null ? 2 : null,
      start: audio.posMs > 0 ? Duration(milliseconds: audio.posMs) : null,
    );
  }
}

/// Floating capsule laid out by MainLayout above the bottom navigation.
/// Audio mode: the retained audio-only Player. Video mode: the last video
/// page left. The body returns to that mode; the note key switches to the
/// other one for this item only (the home default is left alone).
class PlaybackMiniBar extends StatelessWidget {
  const PlaybackMiniBar({super.key, required this.bottomInset});

  /// System inset to keep clear when no bottom navigation sits below.
  final double bottomInset;

  @override
  Widget build(BuildContext context) => Obx(() {
    final controller = AudioPlaybackSession.current.value;
    if (controller != null) {
      if (!PlaybackBar.audioEnabled ||
          AudioPlaybackSession.visiblePages.value > 0) {
        return const SizedBox.shrink();
      }
      return _audio(context, controller);
    }
    final liveVideo = PipOverlayService.liveBarCtr.value;
    if (liveVideo != null) {
      return _LiveVideoBar(
        ctr: liveVideo,
        meta: PipOverlayService.liveBarMeta,
        bottomInset: bottomInset,
      );
    }
    final savedAudio =
        PlaybackBar.audioEnabled && AudioPlaybackSession.visiblePages.value == 0
        ? PlaybackBar.lastAudio.value
        : null;
    final video = PlaybackBar.lastVideo.value;
    if (savedAudio != null &&
        (video == null || savedAudio.tsMs >= PlaybackBar.videoStageTs)) {
      return _savedAudio(context, savedAudio);
    }
    if (video != null) return _video(context, video);
    return const SizedBox.shrink();
  });

  Widget _audio(BuildContext context, AudioController controller) {
    final playing = controller.isPlayingRx.value;
    final local = controller.localItem.value;
    final item = controller.audioItem.value;
    final avatar = item?.owner.avatar;
    final Widget cover = local != null
        ? ClipOval(
            child: Image.file(
              File(path.join(local.entryDirPath, PathUtils.coverName)),
              width: 44,
              height: 44,
              cacheWidth: 132,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const Icon(Icons.headphones_outlined),
            ),
          )
        : NetworkImgLayer(
            src: item?.arc.cover,
            width: 44,
            height: 44,
            type: .avatar,
          );
    return _bar(
      context,
      cover: cover,
      title: local?.showTitle ?? item?.arc.title ?? '正在播放音频',
      artist: local?.ownerName ?? item?.owner.name,
      avatar: avatar,
      onTap: AudioPlaybackSession.reopen,
      actions: [
        IconButton(
          tooltip: playing ? '暂停' : '播放',
          icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
          onPressed: controller.playOrPause,
        ),
        if (controller.isUgc && !controller.isOffline)
          IconButton(
            tooltip: '切换为视频观看',
            icon: const Icon(Icons.queue_music_rounded),
            onPressed: () {
              final aid = controller.oid.toInt();
              final cid = controller.subId.first.toInt();
              final progress =
                  controller.player?.state.position.inMilliseconds;
              AudioPlaybackSession.stop();
              PageUtils.toVideoPage(
                aid: aid,
                cid: cid,
                progress: progress,
                forceVideo: true,
              );
            },
          ),
        IconButton(
          tooltip: '关闭音频播放',
          icon: const Icon(Icons.close_rounded),
          onPressed: () {
            AudioPlaybackSession.stop();
            PlaybackBar.clearLastAudio();
          },
        ),
      ],
    );
  }

  Widget _savedAudio(BuildContext context, LastAudio audio) => _bar(
    context,
    cover: NetworkImgLayer(
      src: audio.cover,
      width: 44,
      height: 44,
      type: .avatar,
    ),
    title: audio.title ?? '上次收听的音频',
    artist: audio.upName,
    avatar: audio.upFace,
    onTap: () => PlaybackBar.openAudio(audio),
    actions: [
      IconButton(
        tooltip: '继续播放',
        icon: const Icon(Icons.play_arrow_rounded),
        onPressed: () => PlaybackBar.openAudio(audio),
      ),
      if (audio.itemType == 1)
        IconButton(
          tooltip: '切换为视频观看',
          icon: const Icon(Icons.queue_music_rounded),
          onPressed: () {
            PlaybackBar.lastAudio.value = null;
            PageUtils.toVideoPage(
              aid: audio.oid,
              cid: audio.cid,
              progress: audio.posMs,
              forceVideo: true,
            );
          },
        ),
      const IconButton(
        tooltip: '关闭',
        icon: Icon(Icons.close_rounded),
        onPressed: PlaybackBar.clearLastAudio,
      ),
    ],
  );

  Widget _video(BuildContext context, LastVideo video) => _bar(
    context,
    cover: NetworkImgLayer(src: video.cover, width: 64, height: 40),
    title: video.title ?? video.bvid,
    artist: video.upName,
    avatar: video.upFace,
    onTap: () => PageUtils.toVideoPage(
      videoType: video.videoType,
      aid: video.aid,
      bvid: video.bvid,
      cid: video.cid,
      epId: video.epId,
      seasonId: video.seasonId,
      cover: video.cover,
      title: video.title,
      progress: video.progressMs,
      forceVideo: true,
    ),
    actions: [
      IconButton(
        tooltip: '切换为音频收听',
        icon: const Icon(Icons.queue_music_rounded),
        onPressed: () {
          PlaybackBar.clearLastVideo();
          // The listener API behind the audio page serves UGC only; PGC is
          // heard in the video page with just its audio stream opened.
          if (video.videoType != VideoType.ugc) {
            PageUtils.toVideoPage(
              videoType: video.videoType,
              aid: video.aid,
              bvid: video.bvid,
              cid: video.cid,
              epId: video.epId,
              seasonId: video.seasonId,
              cover: video.cover,
              title: video.title,
              progress: video.progressMs,
              forceVideo: true,
              extraArguments: const {'audioOnly': true},
            );
            return;
          }
          AudioPage.toAudioPage(
            oid: video.aid,
            subId: [video.cid],
            itemType: 1,
            from: PlaylistSource.UP_ARCHIVE,
            bvid: video.bvid,
            start: video.progressMs == null
                ? null
                : Duration(milliseconds: video.progressMs!),
          );
        },
      ),
      IconButton(
        tooltip: '关闭',
        icon: const Icon(Icons.close_rounded),
        onPressed: () => PlaybackBar.clearLastVideo(immediate: true),
      ),
    ],
  );

  Widget _bar(
    BuildContext context, {
    required Widget cover,
    required String title,
    required String? artist,
    required String? avatar,
    required VoidCallback onTap,
    required List<Widget> actions,
  }) => _buildPlaybackBarCapsule(
    context,
    bottomInset: bottomInset,
    cover: cover,
    title: title,
    artist: artist,
    avatar: avatar,
    onTap: onTap,
    actions: actions,
  );
}

Widget _buildPlaybackBarCapsule(
  BuildContext context, {
  required double bottomInset,
  required Widget cover,
  required String title,
  required String? artist,
  required String? avatar,
  required VoidCallback onTap,
  required List<Widget> actions,
}) {
  final colorScheme = ColorScheme.of(context);
  return Padding(
    padding: EdgeInsets.fromLTRB(12, 0, 12, 8 + bottomInset),
    child: Material(
      color: colorScheme.surfaceContainerHigh,
      elevation: 3,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 10, right: 10),
                child: cover,
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    if (artist != null && artist.isNotEmpty)
                      Row(
                        spacing: 6,
                        children: [
                          if (avatar != null && avatar.isNotEmpty)
                            NetworkImgLayer(
                              src: avatar,
                              width: 16,
                              height: 16,
                              type: .avatar,
                            ),
                          Flexible(
                            child: Text(
                              artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: colorScheme.outline,
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              ...actions,
              const SizedBox(width: 6),
            ],
          ),
        ),
      ),
    ),
  );
}

class _LiveVideoBar extends StatefulWidget {
  const _LiveVideoBar({
    required this.ctr,
    required this.meta,
    required this.bottomInset,
  });

  final VideoDetailController ctr;
  final LastVideo? meta;
  final double bottomInset;

  @override
  State<_LiveVideoBar> createState() => _LiveVideoBarState();
}

class _LiveVideoBarState extends State<_LiveVideoBar> {
  late final _player = widget.ctr.plPlayerController;
  late PlayerStatus _status = _player.playerStatus;

  @override
  void initState() {
    super.initState();
    _player.addStatusLister(_onStatus);
  }

  @override
  void dispose() {
    _player.removeStatusLister(_onStatus);
    super.dispose();
  }

  void _onStatus(PlayerStatus status) {
    if (mounted) setState(() => _status = status);
  }

  void _togglePlay() {
    if (_status.isPlaying) {
      PlaybackStatsService.markUserPause();
      _player.pause();
    } else {
      _player.play();
    }
  }

  void _switchToAudio() {
    final ctr = widget.ctr;
    final meta = widget.meta;
    final progressMs = _player.positionInMilliseconds;
    PipOverlayService.close();
    PlaybackBar.clearLastVideo();
    if (ctr.videoType != VideoType.ugc) {
      PageUtils.toVideoPage(
        videoType: ctr.videoType,
        aid: ctr.aid,
        bvid: ctr.bvid,
        cid: ctr.cid.value,
        epId: ctr.epId,
        seasonId: ctr.seasonId,
        cover: meta?.cover ?? ctr.cover.value,
        title: meta?.title,
        progress: progressMs,
        forceVideo: true,
        extraArguments: const {'audioOnly': true},
      );
      return;
    }
    AudioPage.toAudioPage(
      oid: ctr.aid,
      subId: [ctr.cid.value],
      itemType: 1,
      from: PlaylistSource.UP_ARCHIVE,
      bvid: ctr.bvid,
      start: progressMs > 0 ? Duration(milliseconds: progressMs) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = _player.videoPlayerController?.state;
    final rawW = state?.width ?? 0;
    final rawH = state?.height ?? 0;
    final aspect = rawW > 0 && rawH > 0
        ? rawW / rawH
        : (widget.ctr.isVertical.value ? 9 / 16 : 16 / 9);
    final thumbW = (52 * aspect).clamp(30.0, 92.0);

    final Widget videoSurface;
    if (_player.winNativeVideo) {
      videoSurface = const ClipRRect(
        borderRadius: BorderRadius.all(Radius.circular(6)),
        child: WinNativeVideoHole(disableRasterCache: true),
      );
    } else {
      final controller = _player.videoController;
      final inner = controller == null
          ? const SizedBox.shrink()
          : FittedBox(
              child: SimpleVideo(
                controller: controller,
                fill: Colors.black,
              ),
            );
      videoSurface = _player.mediacodecEmbed
          ? inner
          : ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(6)),
              child: inner,
            );
    }

    final meta = widget.meta;
    return _buildPlaybackBarCapsule(
      context,
      bottomInset: widget.bottomInset,
      cover: SizedBox(width: thumbW, height: 52, child: videoSurface),
      title: meta?.title ?? widget.ctr.bvid,
      artist: meta?.upName,
      avatar: meta?.upFace,
      onTap: PipOverlayService.restore,
      actions: [
        IconButton(
          tooltip: _status.isPlaying ? '暂停' : '播放',
          icon: Icon(
            _status.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
          ),
          onPressed: _togglePlay,
        ),
        IconButton(
          tooltip: '切换为音频收听',
          icon: const Icon(Icons.queue_music_rounded),
          onPressed: _switchToAudio,
        ),
        IconButton(
          tooltip: '关闭',
          icon: const Icon(Icons.close_rounded),
          onPressed: () {
            PipOverlayService.close();
            PlaybackBar.clearLastVideo(immediate: true);
          },
        ),
      ],
    );
  }
}