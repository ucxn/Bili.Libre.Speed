import 'dart:io' show Platform;

import 'package:PiliBro/build_config.dart';
import 'package:PiliBro/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliBro/pages/setting/models/audio_settings.dart';
import 'package:PiliBro/pages/setting/models/play_settings.dart';
import 'package:PiliBro/pages/setting/pages/orientation_quick_guide.dart';
import 'package:PiliBro/pages/setting/widgets/select_dialog.dart';
import 'package:PiliBro/pages/video/controller.dart';
import 'package:PiliBro/plugin/pl_player/models/hwdec_type.dart';
import 'package:PiliBro/utils/device_presets.dart';
import 'package:PiliBro/utils/platform_utils.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:PiliBro/utils/update.dart';
import 'package:bro_rotate/bro_rotate.dart';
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
  String? _reapplyLabel;
  String? _forceDirLabel;
  String? _autoFsLabel;

  Future<void> _openReapplyOrientation() async {
    final result = await Get.to<String>(
      () => const _ReapplyOrientationPresetPage(),
    );
    if (result != null && mounted) {
      setState(() => _reapplyLabel = result);
    }
  }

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
      SettingBoxKey.brotherEnterTargetMask:
          dir == BrotherDirectionAction.portrait ||
                  dir == BrotherDirectionAction.portraitUp ||
                  dir == BrotherDirectionAction.portraitDown
              ? BrotherTriggerTargetMask.landscapeVideoLandscape
              : BrotherTriggerTargetMask.allLandscape,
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
      if (OrientationPolicy.supportsProposedRotation) (1, '节省性能方案（原生系统回调高性能）'),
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
        SettingBoxKey.brotherExitSignalMask:
            BrotherOrientationSignalMask.proposedSystem,
        SettingBoxKey.brotherExitSignalRequired: 1,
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
                    : await GStorage.setting.put(
                        SettingBoxKey.hardwareDecoding,
                        HwDecType.androidDefault,
                      );
                setState(() {});
              },
            ),
          if (PlatformUtils.isMobile) ...[
            Divider(
              height: 12,
              thickness: 0.5,
              indent: 16,
              endIndent: 16,
              color: Theme.of(
                context,
              ).colorScheme.outlineVariant.withValues(alpha: 0.4),
            ),
            ListTile(
              leading: const Icon(Icons.settings_backup_restore_outlined),
              title: const Text('0. 重新应用旋转配置'),
              subtitle: Text(
                _reapplyLabel == null
                    ? '恢复出厂设备旋转预设或清空槽位 4'
                    : '本次已写入：$_reapplyLabel',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _openReapplyOrientation,
            ),
            ListTile(
              leading: const Icon(Icons.screen_lock_rotation_outlined),
              title: const Text('1: 强制屏幕方向'),
              subtitle: Text(
                _forceDirLabel == null
                    ? '写入哥哥科技模式槽位 4（不回显当前状态）'
                    : '本次已写入：$_forceDirLabel',
              ),
              onTap: _pickForceDirection,
            ),
            ListTile(
              leading: const Icon(Icons.screen_rotation_outlined),
              title: const Text('2: 根据重力旋转自动全屏'),
              subtitle: Text(
                _autoFsLabel == null
                    ? '先设「强制屏幕方向」再按需开启；写入槽位 4'
                    : '本次已写入：$_autoFsLabel',
              ),
              onTap: _pickAutoFullscreen,
            ),
            Divider(
              height: 12,
              thickness: 0.5,
              indent: 16,
              endIndent: 16,
              color: Theme.of(
                context,
              ).colorScheme.outlineVariant.withValues(alpha: 0.4),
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

class _ReapplyOrientationPresetPage extends StatefulWidget {
  const _ReapplyOrientationPresetPage();

  @override
  State<_ReapplyOrientationPresetPage> createState() =>
      _ReapplyOrientationPresetPageState();
}

class _ReapplyOrientationPresetPageState
    extends State<_ReapplyOrientationPresetPage> {
  static const int _targetSlot = 3;
  bool _busy = false;

  Future<void> _applyPreset(
    String label,
    Future<void> Function() action,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      SmartDialog.showToast('已将$label写入槽位 4 并生效');
      if (mounted) Get.back(result: '$label（槽位 4）');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearAllToDefaults() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final errorColor = Theme.of(ctx).colorScheme.error;
        return AlertDialog(
          title: const Text('清空旋转的所有预设'),
          content: const Text(
            '不会覆盖您当前正在使用的其他槽位，也不会复制当前配置到槽位 4。\n\n'
            '确认后将直接删除槽位 4 下的全部旋转配置键并切换过去，恢复为纯代码缺省值（非手机、平板等任何设备预设）。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: errorColor),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('确认清空'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await OrientationPolicy.resetPresetSlotToDefaults(_targetSlot);
      SmartDialog.showToast('已清空槽位 4 为纯缺省值并切换过去');
      if (mounted) Get.back(result: '纯缺省值（槽位 4）');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    return SimpleScaffold(
      appBar: AppBar(title: const Text('重新应用旋转配置')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          MediaQuery.viewPaddingOf(context).bottom + 36,
        ),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '这是符合绝大多数人习惯的旋转配置，但是在这种配置下，会根据重力感应自动决定是否横竖屏。您可以在这里恢复出厂的旋转设置。',
                  style: textTheme.bodyMedium?.copyWith(height: 1.5),
                ),
                const SizedBox(height: 8),
                Text(
                  '提示：以下操作均写入预设槽位 4 并自动切换过去。',
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            margin: EdgeInsets.zero,
            elevation: 0,
            color: colorScheme.surfaceContainerLowest,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  enabled: !_busy,
                  leading: const Icon(Icons.smartphone_outlined),
                  title: const Text('应用手机预设'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _applyPreset(
                    '手机预设',
                    () => DevicePresets.applyPhone(slot: _targetSlot),
                  ),
                ),
                Divider(
                  height: 1,
                  thickness: 0.5,
                  indent: 16,
                  endIndent: 16,
                  color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                ),
                ListTile(
                  enabled: !_busy,
                  leading: const Icon(Icons.tablet_outlined),
                  title: const Text('应用平板预设'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _applyPreset(
                    '平板预设',
                    () => DevicePresets.applyTablet(slot: _targetSlot),
                  ),
                ),
                Divider(
                  height: 1,
                  thickness: 0.5,
                  indent: 16,
                  endIndent: 16,
                  color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                ),
                ListTile(
                  enabled: !_busy,
                  leading: const Icon(Icons.devices_outlined),
                  title: const Text('应用折叠屏预设'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _applyPreset(
                    '折叠屏预设',
                    () => DevicePresets.applyFoldable(slot: _targetSlot),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              '危险操作区',
              style: textTheme.titleSmall?.copyWith(
                color: colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: colorScheme.error.withValues(alpha: 0.55),
              ),
            ),
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '清空旋转的所有预设',
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '不复制当前配置，直接删除槽位 4 下的全部旋转配置键并切换过去，恢复为纯缺省值（非任何设备预设）。',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colorScheme.error,
                    side: BorderSide(
                      color: colorScheme.error.withValues(alpha: 0.65),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: _busy ? null : _clearAllToDefaults,
                  child: const Text('清空预设'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  colorScheme.primaryContainer,
                  colorScheme.tertiaryContainer,
                ],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: colorScheme.primary.withValues(alpha: 0.55),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: colorScheme.primary.withValues(alpha: 0.2),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _busy
                    ? null
                    : () => OrientationQuickGuideCapsule.show(
                        context,
                        refresh: () {
                          SmartDialog.showToast('已将向导定制配置写入槽位 4 并生效');
                          if (mounted) Get.back(result: '向导定制（槽位 4）');
                        },
                      ),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: colorScheme.primary,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.auto_fix_high_rounded,
                              color: colorScheme.onPrimary,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '看不懂？几个简单问题直接帮您一劳永逸调顺手！',
                              style: textTheme.titleMedium?.copyWith(
                                color: colorScheme.onPrimaryContainer,
                                fontWeight: FontWeight.w700,
                                height: 1.35,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: colorScheme.primary,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.arrow_forward_rounded,
                              color: colorScheme.onPrimary,
                              size: 18,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '最多 10 个问题，从小白到 Power User 皆可定制自己独一无二的 PiliBro ~',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onPrimaryContainer.withValues(
                            alpha: 0.85,),
                          height: 1.45,),),
                    ],),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }}