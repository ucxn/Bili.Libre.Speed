import 'dart:async' show Timer;
import 'dart:convert' show jsonDecode, jsonEncode;
import 'package:PiliBro/grpc/bilibili/app/listener/v1.pbenum.dart'
    show PlaylistSource;
import 'package:PiliBro/http/fav.dart';
import 'package:PiliBro/http/loading_state.dart';
import 'package:PiliBro/models/common/fav_order_type.dart';
import 'package:PiliBro/models_new/fav/fav_folder/list.dart';
import 'package:PiliBro/pages/audio/mini_player.dart' show PlaybackBar;
import 'package:PiliBro/pages/audio/view.dart';
import 'package:PiliBro/pages/audio/web_item.dart';
import 'package:PiliBro/utils/accounts.dart';
import 'package:PiliBro/utils/audio_first_mode.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 「一键听歌」：在「我的」页面用预先选好的收藏夹直接进入听音频模式。
abstract final class OneKeyListen {
  static int? get mediaId =>
      GStorage.setting.get(SettingBoxKey.oneKeyListenMediaId) as int?;

  static ({int oid, int cid})? rememberedTrack(int folderId) {
    final raw =
        GStorage.setting.get(SettingBoxKey.oneKeyListenFolderTrack) as String?;
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map;
      final pair = map['$folderId'];
      if (pair is List && pair.length >= 2) {
        return (oid: (pair[0] as num).toInt(), cid: (pair[1] as num).toInt());
      }
    } catch (_) {}
    return null;
  }

  /// 仅在收藏夹听歌切集时写一次，不记秒数、播放期间零开销。
  static void rememberTrack(int folderId, int oid, int cid) {
    Map<String, dynamic> map = {};
    final raw =
        GStorage.setting.get(SettingBoxKey.oneKeyListenFolderTrack) as String?;
    if (raw != null && raw.isNotEmpty) {
      try {
        map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      } catch (_) {}
    }
    map['$folderId'] = [oid, cid];
    GStorage.setting.put(SettingBoxKey.oneKeyListenFolderTrack, jsonEncode(map));
  }

  /// 点击：播放已选收藏夹（记住每个收藏夹上次切到的那一首；没设置过就先选一次）。
  static Future<void> play() async {
    final first = !GStorage.setting.containsKey(
      SettingBoxKey.restorePlaybackBarOnLaunch,
    );
    void enableFirstIfNeeded() {
      if (!first) return;
      AudioFirstMode.enabled.value = true;
      GStorage.setting.putAll({
        SettingBoxKey.enableAudioFirst: true,
        SettingBoxKey.restorePlaybackBarOnLaunch: true,
      });
    }
    void showGuideIfNeeded() {
      if (!first) return;
      showDialog<void>(
        context: Get.context!,
        barrierDismissible: false,
        builder: (_) => const _FirstListenGuide(),
      );
    }
    final folderId = mediaId ?? await selectFolder();
    if (folderId == null) return;
    final track = rememberedTrack(folderId);
    if (track != null) {
      enableFirstIfNeeded();
      AudioPage.toAudioPage(
        itemType: 1,
        oid: track.oid,
        subId: [track.cid],
        id: folderId,
        extraId: 2,
        from: PlaylistSource.USER_FAVOURITE,
      );
      showGuideIfNeeded();
      return;
    }
    enableFirstIfNeeded();
    if (await _launch(folderId)) {
      showGuideIfNeeded();
    }
  }

  /// 长按：只改选中的收藏夹，不立即播放。
  static Future<int?> selectFolder() async {
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast('请先登录');
      return null;
    }
    final res = await FavHttp.allFavFolders(Accounts.main.mid);
    if (res case Success(:final response)) {
      final list = response.list;
      if (list == null || list.isEmpty) {
        SmartDialog.showToast('没有可用的收藏夹');
        return null;
      }
      final current = mediaId;
      final folder = await showDialog<FavFolderInfo>(
        context: Get.context!,
        builder: (context) => AlertDialog(
          clipBehavior: Clip.hardEdge,
          title: const Text('选择一键听歌的收藏夹'),
          contentPadding: const EdgeInsets.only(top: 5, bottom: 18),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final item in list)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        item.id == current
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                        size: 20,
                      ),
                      title: Text(
                        '${item.title}  (${item.mediaCount})',
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.of(context).pop(item),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      if (folder == null) return null;
      await GStorage.setting.putAll({
        SettingBoxKey.oneKeyListenMediaId: folder.id,
        SettingBoxKey.oneKeyListenFavTitle: folder.title,
      });
      PlaybackBar.clearLastAudio();
      SmartDialog.showToast('已设置：${folder.title}');
      return folder.id;
    } else {
      res.toast();
      return null;
    }
  }

  static Future<bool> _launch(int mediaId) async {
    final res = await FavHttp.userFavFolderDetail(
      mediaId: mediaId,
      pn: 1,
      ps: 20,
    );
    if (res case Success(:final response)) {
      final playlist = favPlaylist(response.medias!);
      if (playlist.isEmpty) {
        SmartDialog.showToast('该收藏夹第一页没有可听的视频');
        return false;
      }
      final first = playlist.first.item;
      // 后面的页由听视频页接着读
      AudioPage.toAudioPage(
        itemType: 1,
        oid: first.oid.toInt(),
        subId: [first.subId.first.toInt()],
        id: mediaId,
        extraId: 2,
        from: PlaylistSource.USER_FAVOURITE,
        playlist: playlist,
        favPn: response.hasMore! ? 2 : null,
        favOrder: FavOrderType.mtime,
      );
      return true;
    } else {
      res.toast();
      return false;
    }
  }
}

class _FirstListenGuide extends StatefulWidget {
  const _FirstListenGuide();

  @override
  State<_FirstListenGuide> createState() => _FirstListenGuideState();
}

class _FirstListenGuideState extends State<_FirstListenGuide> {
  int _sec = 8;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_sec <= 1) {
        t.cancel();
        setState(() => _sec = 0);
      } else {
        setState(() => _sec--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      child: Dialog.fullscreen(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: cs.primaryContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.headphones_rounded,
                            size: 30,
                            color: cs.onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          '你好，欢迎爱听歌的朋友！',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: cs.onSurface,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          '我们已经为您开启了音视频快速切换功能～',
                          style: TextStyle(
                            fontSize: 16,
                            height: 1.6,
                            color: cs.onSurface,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '以后一旦你想听歌，只需要在首页的右上角按钮处就可以切换。',
                          style: TextStyle(
                            fontSize: 16,
                            height: 1.6,
                            color: cs.onSurface,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '（位于搜索框和消息图标之间）',
                          style: TextStyle(
                            fontSize: 14,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 28),
                        Container(
                          padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: cs.outlineVariant),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Container(
                                      height: 40,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                      ),
                                      decoration: BoxDecoration(
                                        color: cs.surfaceContainerHigh,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.search,
                                            size: 20,
                                            color: cs.onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            '哥哥科技',
                                            style: TextStyle(
                                              fontSize: 14,
                                              color: cs.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: cs.primaryContainer,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: cs.primary,
                                        width: 2,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.headphones,
                                      size: 20,
                                      color: cs.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.notifications_none,
                                    size: 22,
                                    color: cs.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 10),
                                  CircleAvatar(
                                    radius: 15,
                                    backgroundColor: cs.secondaryContainer,
                                    child: Icon(
                                      Icons.person,
                                      size: 18,
                                      color: cs.onSecondaryContainer,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Align(
                                alignment: const Alignment(0.32, 0),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: cs.primary,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    '▲ 音视频快速切换按钮',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: cs.onPrimary,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceAround,
                                children: [
                                  for (final t in const [
                                    '直播',
                                    '推荐',
                                    '热门',
                                    '分区',
                                    '番剧',
                                    '影视',
                                  ])
                                    Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          t,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: t == '推荐'
                                                ? FontWeight.bold
                                                : FontWeight.normal,
                                            color: t == '推荐'
                                                ? cs.primary
                                                : cs.onSurfaceVariant,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Container(
                                          width: 18,
                                          height: 2.5,
                                          decoration: BoxDecoration(
                                            color: t == '推荐'
                                                ? cs.primary
                                                : Colors.transparent,
                                            borderRadius: BorderRadius.circular(
                                              2,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: _sec > 0
                        ? null
                        : () {
                            AudioFirstMode.audio.value = false;
                            GStorage.setting.put(
                              SettingBoxKey.preferAudioEntry,
                              false,
                            );
                            Navigator.of(context).pop();
                          },
                    child: Text(_sec > 0 ? '知道了 (${_sec}s)' : '知道了'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}