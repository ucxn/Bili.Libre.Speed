import 'dart:io' show Platform;

import 'package:PiliBro/common/widgets/Sister_flower.dart';
import 'package:PiliBro/common/widgets/custom_icon.dart';
import 'package:PiliBro/common/widgets/image_grid/image_grid_view.dart';
import 'package:PiliBro/models/common/audio_normalization.dart';
import 'package:PiliBro/models/common/super_chat_type.dart';
import 'package:PiliBro/models/common/super_resolution_type.dart';
import 'package:PiliBro/models/common/video/subtitle_pref_type.dart';
import 'package:PiliBro/pages/setting/models/model.dart';
import 'package:PiliBro/pages/setting/pages/fullscreen_sc.dart';
import 'package:PiliBro/pages/setting/pages/video_columns.dart';
import 'package:PiliBro/pages/setting/widgets/dual_slider_dialog.dart';
import 'package:PiliBro/pages/setting/widgets/multi_select_dialog.dart';
import 'package:PiliBro/pages/setting/widgets/select_dialog.dart';
import 'package:PiliBro/plugin/pl_player/models/auto_fullscreen_mode.dart';
import 'package:PiliBro/plugin/pl_player/models/bottom_progress_behavior.dart';
import 'package:PiliBro/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliBro/utils/extension/num_ext.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';

List<SettingsModel> get playSettings => [
  NormalModel(
    onTap: (context, setState) => Get.toNamed('/playSpeedSet'),
    leading: const Icon(Icons.speed_outlined),
    title: '倍速设置',
    subtitle: '设置视频播放速度，高熵信息生活，节约时间就是延长生命！',
  ),
  NormalModel(
    onTap: (context, setState) => Get.toNamed('/gestureSettings'),
    leading: const Icon(Icons.swipe_outlined),
    title: '手势',
    subtitle: '上下、左右滑动的分区与动作：亮度、音量、倍速、进度、全屏',
  ),
  NormalModel(
    onTap: (context, setState) => Get.toNamed('/orientationSettings'),
    leading: const Icon(Icons.screen_rotation_outlined),
    title: '方向（横竖屏）设置',
    subtitle: '应用与全屏的旋转方向 · 横屏、竖屏、转屏、反向 · 自动旋转、旋转锁定 · 重力感应、传感器',
  ),
  NormalModel(
    title: '音视频快捷切换 · 音频与后台',
    subtitle: '勾选：底部播放条；点击：听视频模式、后台播放、画中画、音频服务、音量均衡等',
    leading: const Icon(Icons.headphones_outlined),
    onTap: (_, setState) =>
        Get.toNamed('/audioSettings')?.then((_) => setState()),
    getTrailing: (theme) => StatefulBuilder(
      builder: (_, setState) => Checkbox(
        value: Pref.showAudioMiniPlayer || Pref.showVideoMiniPlayer,
        activeColor: Pref.showAudioMiniPlayer && Pref.showVideoMiniPlayer
            ? null
            : theme.colorScheme.outline,
        onChanged: (_) async {
          await GStorage.setting.putAll({
            SettingBoxKey.showAudioMiniPlayer:
                !(Pref.showAudioMiniPlayer && Pref.showVideoMiniPlayer),
            SettingBoxKey.showVideoMiniPlayer:
                !(Pref.showAudioMiniPlayer && Pref.showVideoMiniPlayer),
          });
          SmartDialog.showToast('重启生效');
          setState(() {});
        },
      ),
    ),
  ),
  NormalModel(
    title: '超分辨率',
    leading: const Icon(Icons.stay_current_landscape_outlined),
    getSubtitle: () =>
        '当前:「${Pref.superResolutionType.label}」\n默认设置对番剧生效, 其他视频默认关闭\n超分辨率需要启用硬件解码, 若启用硬件解码后仍然不生效, 尝试切换硬件解码器为 copy系',
    onTap: _showSuperResolutionDialog,
  ),
  SwitchModel(
    title: '自动播放',
    subtitle: '进入详情页自动播放',
    leading: const Icon(Icons.motion_photos_auto_outlined),
    setKey: SettingBoxKey.autoPlayEnable,
    defaultVal: Pref.autoPlayEnable,
  ),
  SwitchModel(
    title: '评论区进入不自动播放',
    subtitle: '从评论区上下文查看视频详情页时，不自动播放：治好完播强迫症',
    leading: const Icon(Icons.comment_outlined),
    setKey: SettingBoxKey.replyNoAutoPlay,
    defaultVal: Pref.replyNoAutoPlay,
  ),
  NormalModel(
    title: '顶栏按钮',
    leading: const Icon(Icons.view_week_outlined),
    getSubtitle: () =>
        '播放器顶部太挤（窄屏、曲面屏）时，勾掉用不到的。当前显示 '
        '${_headerButtons.keys.where((k) => GStorage.setting.get(k, defaultValue: k != SettingBoxKey.headerBtnDownload) as bool).length}/${_headerButtons.length} 个',
    onTap: _showHeaderButtonsDialog,
  ),
  SwitchModel(
    title: '全屏显示锁定按钮',
    leading: const Icon(Icons.lock_outline),
    setKey: SettingBoxKey.showFsLockBtn,
    defaultVal: Pref.showFsLockBtn,
  ),
  SwitchModel(
    title: '全屏显示截图按钮',
    leading: const Icon(Icons.photo_camera_outlined),
    setKey: SettingBoxKey.showFsScreenshotBtn,
    defaultVal: Pref.showFsScreenshotBtn,
  ),
  SwitchModel(
    title: '全屏显示电池电量',
    leading: const Icon(Icons.battery_3_bar),
    setKey: SettingBoxKey.showBatteryLevel,
    defaultVal: Pref.showBatteryLevel,
  ),
  SwitchModel(
    title: '双击快退/快进',
    subtitle: '左侧双击快退/右侧双击快进，关闭则双击均为暂停/播放',
    leading: const Icon(Icons.touch_app_outlined),
    setKey: SettingBoxKey.enableQuickDouble,
    defaultVal: Pref.enableQuickDouble,
  ),
  SwitchModel(
    title: '滚轮调节音量',
    leading: const Icon(Icons.mouse_outlined),
    setKey: SettingBoxKey.enableScrollVolume,
    defaultVal: Pref.enableScrollVolume,
  ),
  SwitchModel(
    title: '底部栏音量按钮',
    subtitle: '在视频播放器底部显示悬浮音量胶囊，支持点击静音、滚轮微调与悬停调节',
    leading: const Icon(Icons.volume_up_outlined),
    setKey: SettingBoxKey.showBottomVolume,
    defaultVal: Pref.showBottomVolume,
  ),
  if (Platform.isAndroid)
    SwitchModel(
      title: '调节系统亮度',
      leading: const Icon(Icons.brightness_6_outlined),
      setKey: SettingBoxKey.setSystemBrightness,
      defaultVal: Pref.setSystemBrightness,
    ),
  SwitchModel(
    title: '提前初始化播放器',
    subtitle: '相对减少手动播放加载时间',
    leading: const Icon(Icons.play_circle_outlined),
    setKey: SettingBoxKey.preInitPlayer,
    defaultVal: Pref.preInitPlayer,
  ),
  SwitchModel(
    title: '滑动跳转预览视频缩略图',
    leading: const Icon(Icons.preview_outlined),
    setKey: SettingBoxKey.showSeekPreview,
    defaultVal: Pref.showSeekPreview,
  ),
  SwitchModel(
    title: '显示高能进度条',
    subtitle: '高能进度条反映了在时域上，单位时间内弹幕发送量的变化趋势',
    leading: const Icon(Icons.show_chart),
    setKey: SettingBoxKey.showDmChart,
    defaultVal: Pref.showDmChart,
  ),
  SwitchModel(
    title: '横屏时显示解码格式',
    subtitle: '底部控制栏显示当前解码格式（264、265、AV1、DV）',
    leading: const Icon(Icons.av_timer_outlined),
    setKey: SettingBoxKey.showCodecLandscape,
    defaultVal: Pref.showCodecLandscape,
  ),
  SwitchModel(
    title: '启用双指缩小视频',
    leading: const Icon(Icons.pinch),
    setKey: SettingBoxKey.enableShrinkVideoSize,
    defaultVal: Pref.enableShrinkVideoSize,
  ),
  SwitchModel(
    title: '启用拖拽字幕调整底部边距',
    leading: const Icon(MdiIcons.dragVariant),
    setKey: SettingBoxKey.enableDragSubtitle,
    defaultVal: Pref.enableDragSubtitle,
  ),
  SwitchModel(
    title: '视频页显示相关视频',
    leading: const Icon(MdiIcons.motionPlayOutline),
    setKey: SettingBoxKey.showRelatedVideo,
    defaultVal: Pref.showRelatedVideo,
  ),
  SwitchModel(
    title: '默认展开视频简介',
    leading: const Icon(Icons.expand_more),
    setKey: SettingBoxKey.alwaysExpandIntroPanel,
    defaultVal: Pref.alwaysExpandIntroPanel,
  ),
  SwitchModel(
    title: '横屏自动展开视频简介',
    leading: const Icon(Icons.expand_more),
    setKey: SettingBoxKey.expandIntroPanelH,
    defaultVal: Pref.expandIntroPanelH,
  ),
  SwitchModel(
    title: '横屏分P|合集列表显示在Tab栏',
    leading: const Icon(Icons.format_list_numbered_rtl_sharp),
    setKey: SettingBoxKey.horizontalSeasonPanel,
    defaultVal: Pref.horizontalSeasonPanel,
  ),
  SwitchModel(
    title: '横屏播放页在侧栏打开UP主页',
    leading: const Icon(Icons.account_circle_outlined),
    setKey: SettingBoxKey.horizontalMemberPage,
    defaultVal: Pref.horizontalMemberPage,
  ),
  SwitchModel(
    title: '横屏在侧栏打开图片预览',
    leading: const Icon(Icons.photo_outlined),
    setKey: SettingBoxKey.horizontalPreview,
    defaultVal: Pref.horizontalPreview,
    onChanged: (value) => ImageGridView.horizontalPreview = value,
  ),
  SwitchModel(
    title: '显示视频警告争议信息',
    leading: const Icon(Icons.warning_amber_rounded),
    setKey: SettingBoxKey.showArgueMsg,
    defaultVal: Pref.showArgueMsg,
  ),
  SwitchModel(
    title: '显示视频分段信息',
    leading: const Icon(CustomIcons.view_headline_rotate_90),
    setKey: SettingBoxKey.showViewPoints,
    defaultVal: Pref.showViewPoints,
  ),
  SwitchModel(
    title: '显示继续播放分P提示',
    leading: const Icon(Icons.local_parking),
    setKey: SettingBoxKey.continuePlayingPart,
    defaultVal: Pref.continuePlayingPart,
  ),
  SwitchModel(
    title: '分P/合集：倒序播放从首集开始播放',
    subtitle: '开启则自动切换为倒序首集，否则保持当前集',
    leading: const Icon(MdiIcons.sort),
    setKey: SettingBoxKey.reverseFromFirst,
    defaultVal: Pref.reverseFromFirst,
  ),
  getVideoFilterSelectModel(
    title: '双击快进/快退时长',
    suffix: 's',
    key: SettingBoxKey.fastForBackwardDuration,
    values: [5, 10, 15],
    defaultValue: 10,
    isFilter: false,
  ),
  SwitchModel(
    title: '滑动快进/快退使用相对时长',
    leading: const Icon(Icons.swap_horiz_outlined),
    setKey: SettingBoxKey.useRelativeSlide,
    defaultVal: Pref.useRelativeSlide,
  ),
  getVideoFilterSelectModel(
    title: '滑动快进/快退时长',
    subtitle: '从播放器一端滑到另一端的快进/快退时长',
    suffix: Pref.useRelativeSlide ? '%' : 's',
    key: SettingBoxKey.sliderDuration,
    values: [25, 50, 90, 100],
    defaultValue: 90,
    isFilter: false,
  ),
  NormalModel(
    title: '自动启用字幕',
    leading: const Icon(Icons.closed_caption_outlined),
    getSubtitle: () => '当前选择偏好：${Pref.subtitlePreference.desc}',
    onTap: _showSubtitleDialog,
  ),
  NormalModel(
    title: 'AI 字幕粉丝数经验限值',
    leading: const Icon(Icons.people_outline),
    getSubtitle: () => Pref.subtitleFollowerThreshold == 0
        ? '当前关闭；仅用于“静音时自动启用”偏好'
        : 'UP 主粉丝少于 ${Pref.subtitleFollowerThreshold} 时，非静音也启用 AI 字幕',
    onTap: _showSubtitleFollowerThresholdDialog,
  ),
  SwitchModel(
    title: '启用键盘控制',
    leading: const Icon(Icons.keyboard_alt_outlined),
    setKey: SettingBoxKey.keyboardControl,
    defaultVal: Pref.keyboardControl,
  ),
  SwitchModel(
    title: '播放器确认键进入全屏',
    subtitle: '关闭时为播放/暂停；用于方向键或遥控器焦点操作',
    leading: const Icon(Icons.keyboard_return),
    setKey: SettingBoxKey.playerConfirmFullscreen,
    defaultVal: Pref.playerConfirmFullscreen,
  ),
  NormalModel(
    title: 'SuperChat (醒目留言) 显示类型',
    leading: const Icon(Icons.live_tv),
    getSubtitle: () => '当前:「${Pref.superChatType.label}」',
    onTap: _showSuperChatDialog,
  ),
  NormalModel(
    title: '全屏 SuperChat 设置',
    subtitle: '全屏 SuperChat (醒目留言) 大小、不透明度、缩放设置',
    leading: const Icon(Icons.open_in_full),
    onTap: (_, _) => Get.to(const FullScreenSc()),
  ),
  SwitchModel(
    title: '竖屏扩大展示（横屏分栏）',
    subtitle: '竖屏视频宽高比扩大至9:16',
    leading: const Icon(Icons.expand_outlined),
    setKey: SettingBoxKey.enableVerticalExpand,
    defaultVal: Pref.enableVerticalExpand,
    onTap: (_) => Get.to(const VideoColumnsPage()),
  ),
  PopupModel(
    title: '自动全屏',
    leading: const Icon(Icons.fullscreen_outlined),
    value: () => Pref.autoFullscreenMode,
    items: AutoFullscreenMode.values,
    onSelected: (value, setState) => GStorage.setting
        .put(SettingBoxKey.autoFullscreenMode, value.index)
        .whenComplete(setState),
  ),
  PopupModel(
    title: '推荐视频自动全屏',
    leading: const Icon(Icons.fullscreen_outlined),
    value: () => Pref.relatedAutoFullscreenMode,
    items: AutoFullscreenMode.values,
    onSelected: (value, setState) => GStorage.setting
        .put(SettingBoxKey.relatedAutoFullscreenMode, value.index)
        .whenComplete(setState),
  ),
  SwitchModel(
    title: '退回上一个推荐视频时还原播放状态',
    subtitle: '离开时在播就接着播、暂停就停着；关闭则按自动播放开关',
    leading: const Icon(Icons.undo_outlined),
    setKey: SettingBoxKey.relatedBackRestore,
    defaultVal: Pref.relatedBackRestore,
  ),
  SwitchModel(
    title: '自动退出全屏',
    subtitle: '视频结束播放时退出全屏',
    leading: const Icon(Icons.fullscreen_exit_outlined),
    setKey: SettingBoxKey.enableAutoExit,
    defaultVal: Pref.autoExitFullscreen,
  ),
  SwitchModel(
    title: '延长播放控件显示时间',
    subtitle: '开启后延长至30秒，便于屏幕阅读器滑动切换控件焦点',
    leading: const Icon(Icons.timer_outlined),
    setKey: SettingBoxKey.enableLongShowControl,
    defaultVal: Pref.enableLongShowControl,
  ),
  SwitchModel(
    title: '全屏展示点赞/投币/收藏等操作按钮',
    leading: const Icon(MdiIcons.dotsHorizontalCircleOutline),
    setKey: SettingBoxKey.showFSActionItem,
    defaultVal: Pref.showFSActionItem,
  ),
  SwitchModel(
    title: '观看人数',
    subtitle: '展示同时在看人数',
    leading: const Icon(Icons.people_outlined),
    setKey: SettingBoxKey.enableOnlineTotal,
    defaultVal: Pref.enableOnlineTotal,
  ),
  NormalModel(
    title: '底部进度条展示',
    leading: const Icon(Icons.border_bottom_outlined),
    getSubtitle: () => '当前展示方式：${Pref.btmProgressBehavior.label}',
    onTap: showProgressBehaviorDialog,
  ),
  SwitchModel(
    title: '进度条固定在底部（非全屏）',
    subtitle: '关闭后随控制栏上移',
    leading: const Icon(Icons.vertical_align_bottom),
    setKey: SettingBoxKey.fixedBottomProgress,
    defaultVal: Pref.fixedBottomProgress,
    needReboot: true,
  ),
  SwitchModel(
    title: '进度条固定在底部（全屏）',
    subtitle: '关闭后随控制栏上移',
    leading: const Icon(Icons.vertical_align_bottom),
    setKey: SettingBoxKey.fixedBottomProgressFs,
    defaultVal: Pref.fixedBottomProgressFs,
    needReboot: true,
  ),
  NormalModel(
    title: '播放器左右留白（dp）',
    leading: const Icon(Icons.space_bar_outlined),
    getSubtitle: () =>
        '进度条${Pref.progressBarSideSpace}dp 按钮${Pref.bottomControlSideSpace}dp',
    onTap: _showPlayerSpaceDialog,
  ),
  PopupModel(
    title: '播放顺序',
    leading: const Icon(Icons.repeat),
    value: () => Pref.playRepeat,
    items: PlayRepeat.values,
    onSelected: (value, setState) => GStorage.video
        .put(VideoBoxKey.playRepeat, value.index)
        .whenComplete(setState),
  ),
  SwitchModel(
    title: '播放器设置仅对当前生效',
    subtitle: '弹幕、字幕及部分设置中没有的设置除外',
    leading: const Icon(Icons.video_settings_outlined),
    setKey: SettingBoxKey.tempPlayerConf,
    defaultVal: Pref.tempPlayerConf,
  ),
];

Future<void> _showSubtitleDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<SubtitlePrefType>(
    context: context,
    builder: (context) => SelectDialog<SubtitlePrefType>(
      title: '字幕选择偏好',
      value: Pref.subtitlePreference,
      values: SubtitlePrefType.values.map((e) => (e, e.desc)).toList(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(
      SettingBoxKey.subtitlePreference,
      res.index,
    );
    setState();
  }
}

Future<void> _showSubtitleFollowerThresholdDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  var value = Pref.subtitleFollowerThreshold.toString();
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('AI 字幕粉丝数粗判阈值'),
      content: TextFormField(
        autofocus: true,
        initialValue: value,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(
          suffixText: '粉丝',
          helperText: '设置为 0 关闭',
        ),
        onChanged: (text) => value = text,
      ),
      actions: [
        TextButton(onPressed: Get.back, child: const Text('取消')),
        TextButton(
          onPressed: () async {
            final threshold = int.tryParse(value);
            if (threshold == null) {
              SmartDialog.showToast('输入域无效');
              return;
            }
            Get.back();
            await GStorage.setting.put(
              SettingBoxKey.subtitleFollowerThreshold,
              threshold,
            );
            setState();
          },
          child: const Text('确定'),
        ),
      ],
    ),
  );
}

Future<void> _showSuperChatDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<SuperChatType>(
    context: context,
    builder: (context) => SelectDialog<SuperChatType>(
      title: 'SuperChat (醒目留言) 显示类型',
      value: Pref.superChatType,
      values: SuperChatType.values.map((e) => (e, e.label)).toList(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(SettingBoxKey.superChatType, res.index);
    setState();
  }
}

Future<void> _showPlayerSpaceDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<(double, double)>(
    context: context,
    builder: (context) => DualSliderDialog(
      title: const Text('播放器左右留白'),
      value1: Pref.progressBarSideSpace,
      value2: Pref.bottomControlSideSpace,
      description1: const Text('进度条左右边距（默认20dp）'),
      description2: const Text('底部按钮左右边距（默认10dp）'),
      min: 0,
      max: 24,
      divisions: 24,
      suffix: 'dp',
      precise: 0,
      enableInput: true,
    ),
  );
  if (res != null) {
    await GStorage.setting.putAll({
      SettingBoxKey.progressBarSideSpace: res.$1,
      SettingBoxKey.bottomControlSideSpace: res.$2,
    });
    SmartDialog.showToast('重启生效');
    setState();
  }
}

Future<void> showProgressBehaviorDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<BtmProgressBehavior>(
    context: context,
    builder: (context) => SelectDialog<BtmProgressBehavior>(
      title: '底部进度条展示',
      value: Pref.btmProgressBehavior,
      values: BtmProgressBehavior.values.map((e) => (e, e.label)).toList(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(
      SettingBoxKey.btmProgressBehavior,
      res.index,
    );
    setState();
  }
}

Future<void> showPlayerVolumeDialog(
  BuildContext context,
  VoidCallback setState, {
  ValueChanged<double>? onChanged,
}) {
  return showVolumeDialog(
    context,
    title: const Text('播放器音量'),
    value: Pref.playerVolume,
    onChanged: (value) => GStorage.setting
        .put(SettingBoxKey.playerVolume, value)
        .whenComplete(() {
          setState();
          onChanged?.call(value);
        }),
  );
}

Future<void> showMaxVolumeDialog(
  BuildContext context,
  VoidCallback setState,
) {
  return showVolumeDialog(
    context,
    title: const Text('最高音量'),
    value: Pref.maxVolume * 100,
    onChanged: (rawValue) {
      final maxVolume = (rawValue * 0.01).toPrecision(2);
      GStorage.setting
          .put(SettingBoxKey.maxVolume, maxVolume)
          .whenComplete(setState);
    },
  );
}

Future<void> showVolumeDialog(
  BuildContext context, {
  required Widget title,
  required double value,
  required ValueChanged<double> onChanged,
}) async {
  final res = await showDialog<double>(
    context: context,
    builder: (context) => _VolumeDialog(title: title, value: value),
  );
  if (res != null) {
    onChanged(res);
  }
}

/// 一朵花代表 100%，花的朵数跟着数值走；数值可以手动输入，不设上限
class _VolumeDialog extends StatefulWidget {
  const _VolumeDialog({required this.title, required this.value});

  final Widget title;
  final double value;

  @override
  State<_VolumeDialog> createState() => _VolumeDialogState();
}

class _VolumeDialogState extends State<_VolumeDialog> {
  late int _percent = widget.value.round();
  late final _controller = TextEditingController(text: '$_percent');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _step(int delta) {
    final next = _percent + delta;
    if (next < 0) return;
    setState(() => _percent = next);
    _controller.text = '$next';
  }

  @override
  Widget build(BuildContext context) {
    final flowers = _percent < 100 ? 1 : (_percent + 99) ~/ 100;
    return AlertDialog(
      title: widget.title,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < flowers; i++)
                ClaudeFlower(
                  fraction: (_percent * 0.01 - i).clamp(0.0, 1.0),
                  size: 48,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                onPressed: () => _step(-1),
                icon: const Icon(Icons.remove),
              ),
              SizedBox(
                width: 112,
                child: TextField(
                  controller: _controller,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: Theme.of(context).textTheme.headlineMedium,
                  decoration: const InputDecoration(
                    suffixText: '%',
                    border: InputBorder.none,
                  ),
                  onChanged: (text) {
                    if (int.tryParse(text) case final value?) {
                      setState(() => _percent = value);
                    }
                  },
                ),
              ),
              IconButton(
                onPressed: () => _step(1),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: Navigator.of(context).pop,
          child: Text(
            '取消',
            style: TextStyle(color: Theme.of(context).colorScheme.outline),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _percent.toDouble()),
          child: const Text('确定'),
        ),
      ],
    );
  }
}

Future<void> _showSuperResolutionDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<SuperResolutionType>(
    context: context,
    builder: (context) => SelectDialog<SuperResolutionType>(
      title: '超分辨率',
      value: Pref.superResolutionType,
      values: SuperResolutionType.values.map((e) => (e, e.label)).toList(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(
      SettingBoxKey.superResolutionType,
      res.index,
    );
    setState();
  }
}

Future<void> audioNormalization(
  BuildContext context,
  VoidCallback setState, {
  bool fallback = false,
}) async {
  final key = fallback
      ? SettingBoxKey.fallbackNormalization
      : SettingBoxKey.audioNormalization;
  final res = await showDialog<String>(
    context: context,
    builder: (context) {
      String audioNormalization = fallback
          ? Pref.fallbackNormalization
          : Pref.audioNormalization;
      Set<String> values = {
        '0',
        '1',
        if (!fallback) '2',
        audioNormalization,
        '3',
      };
      return SelectDialog<String>(
        title: fallback ? '服务器无loudnorm配置时使用' : '音量均衡',
        value: audioNormalization,
        values: values
            .map(
              (e) => (
                e,
                switch (e) {
                  '0' => AudioNormalization.disable.title,
                  '1' => AudioNormalization.dynaudnorm.title,
                  '2' => AudioNormalization.loudnorm.title,
                  '3' => AudioNormalization.custom.title,
                  _ => e,
                },
              ),
            )
            .toList(),
      );
    },
  );
  if (res != null && context.mounted) {
    if (res == '3') {
      String param = '';
      await showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('自定义参数'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              const Text('等同于 --af=lavfi=[参数]，接在倍速音调补偿之后'),
              TextField(
                autofocus: true,
                onChanged: (value) => param = value,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: Get.back,
              child: Text(
                '取消',
                style: TextStyle(color: ColorScheme.of(context).outline),
              ),
            ),
            TextButton(
              onPressed: () {
                Get.back();
                GStorage.setting.put(key, param);
                if (!fallback &&
                    AudioNormalization.loudnormRegExp.hasMatch(param)) {
                  audioNormalization(context, setState, fallback: true);
                }
                setState();
              },
              child: const Text('确定'),
            ),
          ],
        ),
      );
    } else {
      GStorage.setting.put(key, res);
      if (res == '2') {
        audioNormalization(context, setState, fallback: true);
      }
      setState();
    }
  }
}

const _headerButtons = {
  SettingBoxKey.headerBtnHome: '返回主页',
  SettingBoxKey.headerBtnMiniWindow: '应用内小窗',
  SettingBoxKey.headerBtnListen: '听音频',
  SettingBoxKey.headerBtnCast: '投屏',
  SettingBoxKey.headerBtnDownload: '缓存',
  SettingBoxKey.headerBtnSponsor: '空降助手',
  SettingBoxKey.headerBtnDmSettings: '弹幕设置',
  SettingBoxKey.headerBtnPip: '画中画',
};

Future<void> _showHeaderButtonsDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<Set<String>>(
    context: context,
    builder: (context) => MultiSelectDialog<String>(
      title: '顶栏显示哪些按钮',
      initValues: _headerButtons.keys.where(
        (k) => GStorage.setting.get(k, defaultValue: k != SettingBoxKey.headerBtnDownload) as bool,
      ),
      values: _headerButtons,
    ),
  );
  if (res == null) return;
  await GStorage.setting.putAll({
    for (final k in _headerButtons.keys) k: res.contains(k),
  });
  setState();
}