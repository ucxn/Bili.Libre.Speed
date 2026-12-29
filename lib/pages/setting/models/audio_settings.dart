import 'dart:io' show Platform;

import 'package:PiliBro/common/widgets/custom_icon.dart';
import 'package:PiliBro/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliBro/models/common/audio_normalization.dart';
import 'package:PiliBro/pages/setting/models/model.dart';
import 'package:PiliBro/pages/setting/models/play_settings.dart'
    show audioNormalization, showMaxVolumeDialog, showPlayerVolumeDialog;
import 'package:PiliBro/pages/setting/models/video_settings.dart'
    show showAudioOutputDialog;
import 'package:PiliBro/pages/setting/widgets/select_dialog.dart';
import 'package:PiliBro/services/service_locator.dart';
import 'package:PiliBro/utils/android/android_helper.dart';
import 'package:PiliBro/utils/audio_first_mode.dart';
import 'package:PiliBro/utils/desktop/window_controller.dart';
import 'package:PiliBro/utils/ios/pip_helper.dart';
import 'package:PiliBro/utils/platform_utils.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// The 音视频快捷切换 · 音频与后台 submenu: the listen-to-video mode switch,
/// the bottom playback bar (also the outer switch of that menu entry),
/// background playback and audio output. Audio CDN and audio quality stay with
/// the CDN and quality settings they belong to.
List<SettingsModel> get audioSettings => [
  NormalModel(
    onTap: (context, setState) => Get.toNamed('/gestureSettings'),
    leading: const Icon(Icons.swipe_outlined),
    title: '手势、播放器区域',
    subtitle: '上下、左右滑动的分区与动作：亮度、音量、倍速、进度、全屏',
  ),
  SwitchModel(
    title: '音视频快捷切换（听视频模式）',
    subtitle: '首页右上角可一键切换默认进入音频或视频；关闭后不构建该入口',
    leading: const Icon(Icons.headphones_outlined),
    setKey: SettingBoxKey.enableAudioFirst,
    defaultVal: Pref.enableAudioFirst,
    needReboot: true,
    onChanged: AudioFirstMode.onEnabledChanged,
  ),
  NormalModel(
    title: '返回时自动进入应用内小窗',
    subtitle: '视频播放中按返回，视频缩成可拖动、可缩放的悬浮小窗，点小窗无缝回到视频页；暂停时照常退出。双指捏合或滚轮调大小，双击切换三档大小',
    leading: const Icon(Icons.picture_in_picture_alt_outlined),
    getTrailing: (_) => Obx(() {
      _miniPipSync.value;
      return ExcludeFocus(
        child: Transform.scale(
          scale: 0.8,
          alignment: .centerRight,
          child: IgnorePointer(
            child: Switch(
              value: Pref.enableInAppPip,
              onChanged: (_) {},
            ),
          ),
        ),
      );
    }),
    onTap: (_, _) async {
      final next = !Pref.enableInAppPip;
      await GStorage.setting.put(SettingBoxKey.enableInAppPip, next);
      if (next && Pref.videoMiniPlayerMode >= 2) {
        await GStorage.setting.put(SettingBoxKey.showVideoMiniPlayer, 1);
      }
      _miniPipSync.value++;
    },
  ),
  SwitchModel(
    title: '音频播放条',
    subtitle: '离开听视频页后，在首页底栏上方显示一条：点主体回到听视频页，带暂停、切换为视频观看和关闭。关闭后不构建',
    leading: const Icon(Icons.call_to_action_outlined),
    setKey: SettingBoxKey.showAudioMiniPlayer,
    defaultVal: Pref.showAudioMiniPlayer,
    needReboot: true,
  ),
  NormalModel(
    title: '视频播放条',
    leading: const Icon(Icons.smart_display_outlined),
    getSubtitle: () {
      _miniPipSync.value;
      return '当前：${_videoMiniPlayerLabels[Pref.videoMiniPlayerMode]}';
    },
    onTap: _showVideoMiniPlayerDialog,
  ),
  SwitchModel(
    title: '启动时恢复底部播放条',
    subtitle: '重新打开软件时，按上次离开时的顺序在底栏恢复视频或音频播放条',
    leading: const Icon(Icons.restore_rounded),
    setKey: SettingBoxKey.restorePlaybackBarOnLaunch,
    defaultVal: Pref.restorePlaybackBarOnLaunch,
  ),
  if (PlatformUtils.isMobile)
    NormalModel(
      title: '后台播放与声音',
      subtitle: '后台音频服务；视频、听视频各自的后台与锁屏播放；与其他 App 的声音怎么相处；拔耳机',
      leading: const Icon(Icons.motion_photos_pause_outlined),
      onTap: (context, setState) => Get.toNamed('/backgroundSettings'),
    ),
  if ((Platform.isAndroid && PiliAndroidHelper.isPipAvailable) ||
      (Platform.isIOS && IOSPipHelper.isAvailable))
    SwitchModel(
      title: '后台画中画',
      subtitle: '进入后台时以小窗形式（PiP）播放',
      leading: const Icon(Icons.picture_in_picture_outlined),
      setKey: SettingBoxKey.autoPiP,
      defaultVal: Pref.autoPiP,
      onChanged: Platform.isAndroid
          ? (val) {
              if (val && !videoPlayerServiceHandler!.enableBackgroundPlay) {
                SmartDialog.showToast('建议开启后台音频服务');
              }
            }
          : null,
    ),
  // PiP on iOS only shows the video frames, without danmaku.
  if (Platform.isAndroid)
    SwitchModel(
      title: '画中画不加载弹幕',
      subtitle: '当弹幕开关开启时，小窗屏蔽弹幕以获得较好的体验',
      leading: const Icon(CustomIcons.dm_off),
      setKey: SettingBoxKey.pipNoDanmaku,
      defaultVal: Pref.pipNoDanmaku,
    ),
  if (PlatformUtils.isDesktop) ...[
    SwitchModel(
      title: '最小化时暂停/还原时播放',
      leading: const Icon(Icons.pause_circle_outline),
      setKey: SettingBoxKey.pauseOnMinimize,
      defaultVal: Pref.pauseOnMinimize,
      onChanged: (value) => WindowController.instance.pauseOnMinimize = value,
    ),
    NormalModel(
      title: '最小化时自动开启画中画',
      getSubtitle: () =>
          '播放视频时最小化窗口自动转为桌面画中画，当前：「${_minimizePipLabels[Pref.minimizePipMode.clamp(0, 2)]}」',
      leading: const Icon(Icons.picture_in_picture_alt_outlined),
      onTap: _showMinimizePipDialog,
    ),
  ],
  if (Platform.isWindows)
    SwitchModel(
      title: 'Windows 系统媒体控制（SMTC）',
      subtitle: '接入系统媒体浮窗与键盘全局媒体键；关闭后启动不初始化，重启生效',
      leading: const Icon(Icons.featured_play_list_outlined),
      setKey: SettingBoxKey.enableWindowsSmtc,
      defaultVal: Pref.enableWindowsSmtc,
      needReboot: true,
    ),
  if (PlatformUtils.isMobile)
    NormalModel(
      title: '播放器音量',
      leading: const Icon(Icons.volume_up),
      getSubtitle: () => '当前:「${Pref.playerVolume.round()}%」',
      onTap: showPlayerVolumeDialog,
    )
  else
    NormalModel(
      title: '最高音量',
      leading: const Icon(Icons.volume_up),
      getSubtitle: () => '当前:「${(Pref.maxVolume * 100).round()}%」',
      onTap: showMaxVolumeDialog,
    ),
  NormalModel(
    title: '音量均衡',
    leading: const Icon(Icons.multitrack_audio),
    getSubtitle: () {
      final audioNormalization = AudioNormalization.getTitleFromConfig(
        Pref.audioNormalization,
      );
      String fallback = Pref.fallbackNormalization;
      if (fallback == '0') {
        fallback = '';
      } else {
        fallback =
            '，无参数时:「${AudioNormalization.getTitleFromConfig(fallback)}」';
      }
      return '当前:「$audioNormalization」$fallback';
    },
    onTap: audioNormalization,
  ),
  if (kDebugMode || Platform.isAndroid)
    NormalModel(
      title: '音频输出设备',
      leading: const Icon(Icons.speaker_outlined),
      getSubtitle: () => '当前：${Pref.audioOutput}',
      onTap: showAudioOutputDialog,
    ),
];

class AudioSettingsPage extends StatelessWidget {
  const AudioSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = audioSettings;
    return SimpleScaffold(
      appBar: AppBar(title: const Text('特色播放~ 哥哥的播放器工具箱')),
      body: Obx(() {
        _miniPipSync.value;
        return ListView.builder(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
          ),
          itemCount: settings.length,
          itemBuilder: (context, index) => settings[index].widget,
        );
      }),
    );
  }
}

final _miniPipSync = 0.obs;

const _videoMiniPlayerLabels = [
  '关闭',
  '书签（退出释放）',
  '小窗（返回暂停，保缓存）',
  '小窗（保持原态，保缓存）',
];

Future<void> _showVideoMiniPlayerDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final oldMode = Pref.videoMiniPlayerMode;
  final value = await showDialog<int>(
    context: context,
    builder: (context) => SelectDialog<int>(
      title: '视频播放条',
      value: oldMode,
      values: const [
        (0, '关闭'),
        (1, '书签（退出释放）'),
        (2, '小窗（返回暂停，保缓存）'),
        (3, '小窗（保持原态，保缓存）'),
      ],
    ),
  );
  if (value == null || value == oldMode) return;
  await GStorage.setting.put(SettingBoxKey.showVideoMiniPlayer, value);
  if (value >= 2 && Pref.enableInAppPip) {
    await GStorage.setting.put(SettingBoxKey.enableInAppPip, false);
  }
  if ((oldMode == 0) != (value == 0)) {
    SmartDialog.showToast('重启生效');
  }
  _miniPipSync.value++;
  setState();
}

const _minimizePipLabels = [
  '关闭',
  '始终置顶',
  '普通悬浮',
];

Future<void> _showMinimizePipDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final value = await showDialog<int>(
    context: context,
    builder: (context) => SelectDialog<int>(
      title: '最小化时自动开启画中画',
      value: Pref.minimizePipMode,
      values: const [
        (0, '关闭'),
        (1, '始终置顶'),
        (2, '普通悬浮'),
      ],
    ),
  );
  if (value == null) return;
  await GStorage.setting.put(SettingBoxKey.minimizePipMode, value);
  WindowController.instance.minimizePipMode = value;
  setState();
}