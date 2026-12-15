import 'dart:io' show Platform;

import 'package:PiliBro/build_config.dart';
import 'package:PiliBro/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliBro/pages/setting/models/audio_settings.dart';
import 'package:PiliBro/pages/setting/models/play_settings.dart';
import 'package:PiliBro/pages/setting/widgets/select_dialog.dart';
import 'package:PiliBro/pages/video/controller.dart';
import 'package:PiliBro/plugin/pl_player/models/hwdec_type.dart';
import 'package:PiliBro/plugin/pl_player/models/orientation_mode.dart';
import 'package:PiliBro/utils/device_utils.dart';
import 'package:PiliBro/utils/orientation_policy.dart';
import 'package:PiliBro/utils/platform_utils.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:PiliBro/utils/update.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

const _forceDirOptions = <(String, BrotherDirectionAction, BrotherRuntimeMode)>[
  ('竖屏', BrotherDirectionAction.portrait, BrotherRuntimeMode.userPortrait),
  ('横屏', BrotherDirectionAction.landscape, BrotherRuntimeMode.userLandscape),
  ('正竖屏', BrotherDirectionAction.portraitUp, BrotherRuntimeMode.portrait),
  (
    '倒竖屏',
    BrotherDirectionAction.portraitDown,
    BrotherRuntimeMode.reversePortrait,
  ),
  (
    '左横屏',
    BrotherDirectionAction.landscapeLeft,
    BrotherRuntimeMode.landscape,
  ),
  (
    '右横屏',
    BrotherDirectionAction.landscapeRight,
    BrotherRuntimeMode.reverseLandscape,
  ),
  ('关闭（系统自动）', BrotherDirectionAction.keepCurrent, BrotherRuntimeMode.user),
];

class UxLabPage extends StatefulWidget {
  const UxLabPage({super.key});

  @override
  State<UxLabPage> createState() => _UxLabPageState();
}

class _UxLabPageState extends State<UxLabPage> {
  String? _forceDirLabel;
  String? _autoFsLabel;

  Future<void> _pickForceDirection() async {
    final idx = await showDialog<int>(
      context: context,
      builder: (_) => SelectDialog<int>(
        title: '强制屏幕方向',
        values: [
          for (var i = 0; i < _forceDirOptions.length; i++)
            (i, _forceDirOptions[i].$1),
        ],
      ),
    );
    if (idx == null) return;
    final (label, dir, mode) = _forceDirOptions[idx];
    final isAuto = idx == _forceDirOptions.length - 1;
    await OrientationPolicy.selectPresetSlot(3);
    await GStorage.setting.putAll({
      SettingBoxKey.orientationPolicyMode:
          OrientationPolicyMode.brotherTech.index,
      SettingBoxKey.finalDirectionMask: 0,
      SettingBoxKey.brotherAppPhase: BrotherPhaseConfig.defaultApp
          .copyWith(enterAction: dir, resumeAction: dir, runtimeMode: mode)
          .toStorage(),
      SettingBoxKey.brotherWindowedPhase: BrotherPhaseConfig.defaultWindowed
          .copyWith(enterAction: dir, resumeAction: dir, runtimeMode: mode)
          .toStorage(),
      SettingBoxKey.brotherFullscreenPhase: BrotherPhaseConfig.defaultFullscreen
          .copyWith(
            enterAction: BrotherDirectionAction.video,
            resumeAction: BrotherDirectionAction.keepCurrent,
            runtimeMode: isAuto
                ? BrotherRuntimeMode.user
                : BrotherRuntimeMode.followSystemAllowed,
          )
          .toStorage(),
      SettingBoxKey.brotherWindowedResumeOverrideMask: isAuto
          ? 0
          : FullscreenExitCauseMask.all,
      SettingBoxKey.brotherWindowedManualResume: dir.index,
      SettingBoxKey.brotherWindowedPlaybackResume: dir.index,
      SettingBoxKey.brotherWindowedOrientationResume: dir.index,
      SettingBoxKey.brotherFullscreenEnterOverrideMask:
          FullscreenEntryCauseMask.all,
      SettingBoxKey.brotherFullscreenManualEnter:
          BrotherDirectionAction.video.index,
      SettingBoxKey.brotherFullscreenPlaybackEnter:
          BrotherDirectionAction.video.index,
      SettingBoxKey.brotherFullscreenOrientationEnter:
          BrotherDirectionAction.triggerDirection.index,
      SettingBoxKey.brotherEnterTriggerContent:
          (dir == BrotherDirectionAction.portrait ||
                      dir == BrotherDirectionAction.portraitUp ||
                      dir == BrotherDirectionAction.portraitDown
                  ? OrientationTriggerContent.landscapeVideo
                  : OrientationTriggerContent.all)
              .index,
      SettingBoxKey.brotherLandscapeEnter: false,
      SettingBoxKey.brotherPortraitExit: false,
    });
    await OrientationPolicy.compile();
    await OrientationPolicy.restoreApp();
    if (mounted) setState(() => _forceDirLabel = label);
  }

  Future<void> _pickAutoFullscreen() async {
    final options = <(int, String)>[
      (0, '关闭'),
      if (Platform.isAndroid && DeviceUtils.sdkInt > 33) (1, '节省性能方案（原生系统回调高性能）'),
      (2, '兼容性方案 — 适用广，商业APP最爱'),
    ];
    final idx = await showDialog<int>(
      context: context,
      builder: (_) => SelectDialog<int>(
        title: '根据重力旋转自动全屏',
        values: options,
      ),
    );
    if (idx == null) return;
    await OrientationPolicy.selectPresetSlot(3);
    await GStorage.setting.putAll({
      SettingBoxKey.orientationPolicyMode:
          OrientationPolicyMode.brotherTech.index,
      SettingBoxKey.brotherFullscreenEnterOverrideMask:
          FullscreenEntryCauseMask.all,
      SettingBoxKey.brotherFullscreenOrientationEnter:
          BrotherDirectionAction.triggerDirection.index,
      SettingBoxKey.brotherPortraitExit: idx == 1,
      SettingBoxKey.brotherLandscapeEnter: idx != 0,
      if (idx == 1) ...{
        SettingBoxKey.brotherEnterSignalMask:
            BrotherOrientationSignalMask.proposedSystem,
        SettingBoxKey.brotherEnterSignalRequired: 1,
      } else if (idx == 2) ...{
        SettingBoxKey.brotherEnterSignalMask:
            BrotherOrientationSignalMask.appGravity,
        SettingBoxKey.brotherEnterSignalRequired: 1,
        SettingBoxKey.brotherWindowedPhase: Pref.brotherWindowedPhase
            .copyWith(gravityFollowSystemLock: false)
            .toStorage(),
      },
    });
    await OrientationPolicy.compile();
    await OrientationPolicy.restoreApp();
    if (mounted) {
      setState(
        () => _autoFsLabel = options.firstWhere((e) => e.$1 == idx).$2,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAndroid = Platform.isAndroid;
    final passthrough =
        isAndroid &&
        Pref.hardwareDecoding.contains(HwDecType.mediacodecEmbed.hwdec);
    return SimpleScaffold(
      appBar: AppBar(title: const Text('实验室（UX）')),
      body: ListView(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
        ),
        children: [
          if (isAndroid)
            SwitchListTile(
              secondary: const Icon(Icons.hdr_on_outlined),
              title: const Text('杜比强制使用直通'),
              subtitle: const Text('仅播放杜比视界时临时切到直通解码'),
              value: Pref.dolbyForcePassthrough,
              onChanged: (v) async {
                await GStorage.setting.put(
                  SettingBoxKey.dolbyForcePassthrough,
                  v,
                );
                setState(() {});
              },
            ),
          SwitchListTile(
            secondary: const Icon(Icons.open_in_new_rounded),
            title: const Text('杜比外部播放引导'),
            subtitle: const Text('播放杜比视界时在简介页顶部显示打开原版入口'),
            value: Pref.dolbyExternalGuide,
            onChanged: (v) async {
              await GStorage.setting.put(SettingBoxKey.dolbyExternalGuide, v);
              setState(() {});
            },
          ),
          if (isAndroid)
            SwitchListTile(
              secondary: const Icon(Icons.memory_outlined),
              title: const Text('使用直通解码'),
              value: passthrough,
              onChanged: (v) async {
                v
                    ? await GStorage.setting.put(
                        SettingBoxKey.hardwareDecoding,
                        HwDecType.embedWithFallback,
                      )
                    : await GStorage.setting.delete(
                        SettingBoxKey.hardwareDecoding,
                      );
                setState(() {});
              },
            ),
          if (PlatformUtils.isMobile) ...[
            ListTile(
              leading: const Icon(Icons.screen_lock_rotation_outlined),
              title: const Text('强制屏幕方向'),
              subtitle: Text(
                _forceDirLabel == null
                    ? '写入哥哥科技模式槽位 4（不回显当前状态）'
                    : '本次已写入：$_forceDirLabel',
              ),
              onTap: _pickForceDirection,
            ),
            ListTile(
              leading: const Icon(Icons.screen_rotation_outlined),
              title: const Text('根据重力旋转自动全屏'),
              subtitle: Text(
                _autoFsLabel == null
                    ? '先设「强制屏幕方向」再按需开启；写入槽位 4'
                    : '本次已写入：$_autoFsLabel',
              ),
              onTap: _pickAutoFullscreen,
            ),
          ],
          if (isAndroid)
            ListTile(
              leading: const Icon(Icons.speaker_outlined),
              title: const Text('将音频输出设置为更稳健的模式'),
              subtitle: const Text('采用经典方案，或许可以缓解部分播放卡顿或音画不同步'),
              onTap: () async {
                await GStorage.setting.put(
                  SettingBoxKey.audioOutput,
                  'opensles,aaudio,audiotrack',
                );
                SmartDialog.showToast('已设置为经典音频输出方案，新开播放后生效');
              },
            ),
          ListTile(
            leading: const Icon(Icons.headphones_outlined),
            title: const Text('后台播放与下方音乐横幅'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Get.to(() => const AudioSettingsPage()),
          ),
          ListTile(
            leading: const Icon(Icons.border_bottom_outlined),
            title: const Text('底部进度条展示'),
            subtitle: Text('当前展示方式：${Pref.btmProgressBehavior.label}'),
            onTap: () => showProgressBehaviorDialog(context, () => setState(() {})),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.share_outlined),
            title: const Text('分享链接末尾来源'),
            subtitle: const Text('关闭后去除末尾的推广'),
            value: Pref.shareFooterPromo,
            onChanged: (v) async {
              await GStorage.setting.put(SettingBoxKey.shareFooterPromo, v);
              setState(() {});
            },
          ),
          ListTile(
            leading: const Icon(Icons.download_outlined),
            title: const Text('显示缓存按钮'),
            subtitle: const Text('将简介区「再看」暂时替换为「缓存」'),
            onTap: () {
              VideoDetailController.sessionDownloadAction = true;
              SmartDialog.showToast('已经为您显示缓存按钮');
            },
          ),
          ListTile(
            leading: const Icon(Icons.system_update_alt),
            title: const Text('检查更新'),
            subtitle: const Text('包含预发布版本'),
            trailing: const Text(BuildConfig.displayVersionName),
            onTap: () => Update.checkUpdate(false, true),
          ),
        ],
      ),
    );
  }
}