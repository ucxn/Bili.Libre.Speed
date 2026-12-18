import 'dart:io' show Platform;

import 'package:PiliBro/plugin/pl_player/models/audio_output_type.dart';
import 'package:PiliBro/plugin/pl_player/models/auto_fullscreen_mode.dart';
import 'package:PiliBro/plugin/pl_player/models/hwdec_type.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:brother_orientation/brother_orientation.dart';

abstract final class DevicePresets {
  static const _nonRotationKeys = <String>{
    SettingBoxKey.autoPlayEnable,
    SettingBoxKey.audioOutput,
    SettingBoxKey.keyboardControl,
    SettingBoxKey.autoFullscreenMode,
    SettingBoxKey.hardwareDecoding,
  };

  static Future<void> applyPhone({bool applyNow = true, int? slot}) async {
    if (slot == null) {
      await GStorage.setting.deleteAll(const [
      SettingBoxKey.advancedAppInitialOrientation,
      SettingBoxKey.advancedAppRotationMode,
      SettingBoxKey.advancedWindowedPlayerRotationMode,
      SettingBoxKey.advancedLandscapeEnter,
      SettingBoxKey.advancedPortraitExit,
      SettingBoxKey.advancedEnterTriggerSource,
      SettingBoxKey.advancedExitTriggerSource,
      SettingBoxKey.advancedTriggerContent,
      SettingBoxKey.advancedManualEntryOrientation,
      SettingBoxKey.advancedAutoEntryOrientation,
      SettingBoxKey.advancedOrientationEntryOrientation,
      SettingBoxKey.advancedFullScreenRotationSource,
      SettingBoxKey.advancedFullScreenAllowedOrientation,
      SettingBoxKey.advancedGravityFollowSystemLock,
      SettingBoxKey.advancedAngleDegrees,
      SettingBoxKey.advancedAutoExitCauses,
      SettingBoxKey.advancedManualExitConfirmations,
      SettingBoxKey.advancedExitOrientationMode,
      SettingBoxKey.brotherAppPhase,
      SettingBoxKey.brotherWindowedPhase,
      SettingBoxKey.brotherFullscreenPhase,
      SettingBoxKey.brotherFullscreenEnterOverrideMask,
      SettingBoxKey.brotherFullscreenManualEnter,
      SettingBoxKey.brotherFullscreenPlaybackEnter,
      SettingBoxKey.brotherFullscreenOrientationEnter,
      SettingBoxKey.brotherWindowedResumeOverrideMask,
      SettingBoxKey.brotherWindowedManualResume,
      SettingBoxKey.brotherWindowedPlaybackResume,
      SettingBoxKey.brotherWindowedOrientationResume,
      SettingBoxKey.brotherLandscapeEnter,
      SettingBoxKey.brotherPortraitExit,
      SettingBoxKey.brotherEnterSignalMask,
      SettingBoxKey.brotherEnterSignalRequired,
      SettingBoxKey.brotherExitSignalMask,
      SettingBoxKey.brotherExitSignalRequired,
      SettingBoxKey.brotherManualExitSignalMask,
      SettingBoxKey.brotherManualExitSignalRequired,
      SettingBoxKey.brotherEnterTargetMask,
      SettingBoxKey.brotherExitTargetMask,
      SettingBoxKey.brotherAutoExitCauses,
      SettingBoxKey.brotherManualExitConfirmations,
      ]);
    }
    // 首次安装引导跑在策略初始化之前，这里本来就是低频冷路径，直接读配置真值最稳，
    // 免得刚装机就被还没初始化的静态默认值坑进低版本预设。
    await _apply(
    {
      if (OrientationPref.android14Plus) ...{
        SettingBoxKey.orientationPolicyMode:
            OrientationPolicyMode.brotherTech.index,
        SettingBoxKey.autoPlayEnable: true,
        SettingBoxKey.audioOutput: AudioOutput.defaultValue,
      } else ...{
        SettingBoxKey.orientationPolicyMode:
            OrientationPolicyMode.advanced.index,
        SettingBoxKey.advancedAppInitialOrientation:
            AppInitialOrientation.portraitUp.index,
        if (Platform.isIOS) ...{
          SettingBoxKey.advancedGravityFollowSystemLock: false,
          SettingBoxKey.advancedFullScreenRotationSource:
              FullScreenRotationSource.appGravity.index,
        },
      },
      SettingBoxKey.horizontalScreen: false,
      SettingBoxKey.keyboardControl: true,
      SettingBoxKey.autoFullscreenMode: AutoFullscreenMode.off.index,
      SettingBoxKey.appInitialOrientation: AppInitialOrientation.portraitUp.index,
      SettingBoxKey.appRotationMode: AppRotationMode.lockInitial.index,
      SettingBoxKey.windowedPlayerRotationMode:
          WindowedPlayerRotationMode.followSystem.index,
      SettingBoxKey.fullScreenMode: FullScreenMode.auto.index,
      SettingBoxKey.fullScreenRotationSource:
          FullScreenRotationSource.followWindowed.index,
      SettingBoxKey.fullScreenAllowedOrientation:
          FullScreenAllowedOrientation.all.index,
      SettingBoxKey.gravityFollowSystemLock: false,
      SettingBoxKey.orientationFullscreenTrigger:
          OrientationFullscreenTrigger.both.index,
      SettingBoxKey.orientationTriggerSource:
          OrientationTriggerSource.system.index,
      SettingBoxKey.angleDegrees: 45,
      SettingBoxKey.exitOrientationMode: ExitOrientationMode.restoreApp.index,
      SettingBoxKey.finalDirectionMask: 0,


    },
    applyNow: applyNow,
    slot: slot,
    );
  }

  static Future<void> applyTablet({bool applyNow = true, int? slot}) => _apply(
    {
      SettingBoxKey.orientationPolicyMode: OrientationPolicyMode.advanced.index,
      SettingBoxKey.horizontalScreen: true,
      SettingBoxKey.keyboardControl: true,
      SettingBoxKey.autoFullscreenMode: AutoFullscreenMode.off.index,
      SettingBoxKey.appInitialOrientation: AppInitialOrientation.system.index,
      SettingBoxKey.appRotationMode: AppRotationMode.alwaysAuto.index,
      SettingBoxKey.fullScreenMode: FullScreenMode.none.index,
      SettingBoxKey.fullScreenRotationSource:
          FullScreenRotationSource.appGravity.index,
      SettingBoxKey.fullScreenAllowedOrientation:
          FullScreenAllowedOrientation.all.index,
      SettingBoxKey.gravityFollowSystemLock: true,
      SettingBoxKey.orientationFullscreenTrigger:
          OrientationFullscreenTrigger.off.index,
      SettingBoxKey.orientationTriggerSource:
          OrientationTriggerSource.system.index,
      SettingBoxKey.angleDegrees: 30,
      SettingBoxKey.exitOrientationMode: ExitOrientationMode.lockPlayer.index,
      SettingBoxKey.finalDirectionMask: 0,
      SettingBoxKey.advancedAppInitialOrientation:
          AppInitialOrientation.system.index,
      SettingBoxKey.advancedAppRotationMode:
          AppRotationMode.followSystem.index,
      SettingBoxKey.advancedWindowedPlayerRotationMode:
          WindowedPlayerRotationMode.followSystem.index,
      SettingBoxKey.advancedLandscapeEnter: false,
      SettingBoxKey.advancedPortraitExit: false,
      SettingBoxKey.advancedTriggerContent: OrientationTriggerContent.all.index,
      SettingBoxKey.advancedGravityFollowSystemLock: true,
      SettingBoxKey.advancedEnterTriggerSource:
          OrientationTriggerSource.appGravity.index,
      SettingBoxKey.advancedExitTriggerSource:
          OrientationTriggerSource.appGravity.index,
      SettingBoxKey.advancedManualEntryOrientation:
          EntryOrientationPolicy.keepCurrent.index,
      SettingBoxKey.advancedAutoEntryOrientation:
          EntryOrientationPolicy.keepCurrent.index,
      SettingBoxKey.advancedFullScreenRotationSource:
          FullScreenRotationSource.followSystem.index,
      SettingBoxKey.advancedFullScreenAllowedOrientation:
          FullScreenAllowedOrientation.all.index,
      SettingBoxKey.advancedExitOrientationMode:
          ExitOrientationMode.restoreApp.index,
      if (Platform.isAndroid)
        SettingBoxKey.hardwareDecoding: HwDecType.embedWithFallback,
    },
    applyNow: applyNow,
    slot: slot,
  );

  static Future<void> applyFoldable({bool applyNow = true, int? slot}) {
    final signal = OrientationPref.android14Plus
        ? BrotherOrientationSignalMask.proposedSystem
        : BrotherOrientationSignalMask.window;
    return _apply(
      {
        SettingBoxKey.orientationPolicyMode:
            OrientationPolicyMode.brotherTech.index,
        SettingBoxKey.horizontalScreen: true,
        SettingBoxKey.keyboardControl: true,
        SettingBoxKey.autoFullscreenMode: AutoFullscreenMode.off.index,
        SettingBoxKey.finalDirectionMask: 0,
        // 简单模式副预设（折叠屏切回简单模式时原生适配内外屏，不碰重力传感器）
        SettingBoxKey.appInitialOrientation: AppInitialOrientation.system.index,
        SettingBoxKey.appRotationMode: AppRotationMode.followSystem.index,
        SettingBoxKey.windowedPlayerRotationMode:
            WindowedPlayerRotationMode.followSystem.index,
        SettingBoxKey.fullScreenMode: FullScreenMode.ratio.index,
        SettingBoxKey.fullScreenRotationSource:
            FullScreenRotationSource.followWindowed.index,
        SettingBoxKey.fullScreenAllowedOrientation:
            FullScreenAllowedOrientation.all.index,
        SettingBoxKey.gravityFollowSystemLock: true,
        SettingBoxKey.orientationFullscreenTrigger:
            OrientationFullscreenTrigger.off.index,
        SettingBoxKey.orientationTriggerSource:
            OrientationTriggerSource.system.index,
        SettingBoxKey.exitOrientationMode: ExitOrientationMode.restoreApp.index,
        // 哥哥科技主预设（默认安卓 14+，遵循系统锁 + 内外屏长宽比自适应）
        SettingBoxKey.brotherAppPhase: const BrotherPhaseConfig(
          enterAction: BrotherDirectionAction.keepCurrent,
          resumeAction: BrotherDirectionAction.keepCurrent,
          runtimeMode: BrotherRuntimeMode.followSystemAllowed,
          runtimeActivation: BrotherRuntimeActivation.immediate,
          allowedBasis: BrotherAllowedBasis.fixed,
          allowedMask: OrientationMask.all,
          gravityFollowSystemLock: true,
          angleDegrees: 55,
        ).toStorage(),
        SettingBoxKey.brotherWindowedPhase: const BrotherPhaseConfig(
          enterAction: BrotherDirectionAction.keepCurrent,
          resumeAction: BrotherDirectionAction.keepCurrent,
          runtimeMode: BrotherRuntimeMode.followSystemAllowed,
          runtimeActivation: BrotherRuntimeActivation.immediate,
          allowedBasis: BrotherAllowedBasis.fixed,
          allowedMask: OrientationMask.all,
          gravityFollowSystemLock: true,
          angleDegrees: 55,
        ).toStorage(),
        SettingBoxKey.brotherFullscreenPhase: const BrotherPhaseConfig(
          enterAction: BrotherDirectionAction.ratio,
          resumeAction: BrotherDirectionAction.keepCurrent,
          runtimeMode: BrotherRuntimeMode.followSystemAllowed,
          runtimeActivation: BrotherRuntimeActivation.afterSourceChange,
          allowedBasis: BrotherAllowedBasis.fixed,
          allowedMask: OrientationMask.all,
          gravityFollowSystemLock: true,
          angleDegrees: 55,
        ).toStorage(),
        SettingBoxKey.brotherWindowedResumeOverrideMask: 0,
        SettingBoxKey.brotherFullscreenEnterOverrideMask:
            FullscreenEntryCauseMask.orientation,
        SettingBoxKey.brotherFullscreenOrientationEnter:
            BrotherDirectionAction.triggerDirection.index,
        SettingBoxKey.brotherLandscapeEnter: false,
        SettingBoxKey.brotherPortraitExit: false,
        SettingBoxKey.brotherEnterSignalMask: signal,
        SettingBoxKey.brotherEnterSignalRequired: 1,
        SettingBoxKey.brotherExitSignalMask: signal,
        SettingBoxKey.brotherExitSignalRequired: 1,
        SettingBoxKey.brotherManualExitSignalMask:
            BrotherOrientationSignalMask.window,
        SettingBoxKey.brotherManualExitSignalRequired: 1,
        SettingBoxKey.brotherManualExitConfirmations: 1,
        SettingBoxKey.brotherEnterTargetMask:
            BrotherTriggerTargetMask.allLandscape,
        SettingBoxKey.brotherExitTargetMask:
            BrotherTriggerTargetMask.allPortrait,
        SettingBoxKey.brotherAutoExitCauses: FullscreenEntryCauseMask.all,
      },
      applyNow: applyNow,
      slot: slot,
    );
  }

  static Future<void> restoreTabletDefaults() async {
    await GStorage.setting.delete(SettingBoxKey.keyboardControl);
    await applyTablet();
  }

  static Future<void> applyTelevision() async {
    await _apply(
      {
        SettingBoxKey.orientationPolicyMode: OrientationPolicyMode.simple.index,
        SettingBoxKey.horizontalScreen: true,
        SettingBoxKey.keyboardControl: false,
        SettingBoxKey.appInitialOrientation:
            AppInitialOrientation.landscape.index,
        SettingBoxKey.appRotationMode: AppRotationMode.lockInitial.index,
        SettingBoxKey.windowedPlayerRotationMode:
            WindowedPlayerRotationMode.keepCurrent.index,
        SettingBoxKey.fullScreenMode: FullScreenMode.none.index,
        SettingBoxKey.fullScreenRotationSource:
            FullScreenRotationSource.followWindowed.index,
        SettingBoxKey.fullScreenAllowedOrientation:
            FullScreenAllowedOrientation.entryExact.index,
        SettingBoxKey.gravityFollowSystemLock: false,
        SettingBoxKey.orientationFullscreenTrigger:
            OrientationFullscreenTrigger.off.index,
        SettingBoxKey.orientationTriggerSource:
            OrientationTriggerSource.system.index,
        SettingBoxKey.exitOrientationMode: ExitOrientationMode.restoreApp.index,
        SettingBoxKey.finalDirectionMask: 0,
        SettingBoxKey.defaultShowComment: false,
        SettingBoxKey.autoFullscreenMode: AutoFullscreenMode.always.index,
        if (Platform.isAndroid)
          SettingBoxKey.hardwareDecoding: HwDecType.embedWithFallback,
      },
      applyNow: false,
    );

    await GStorage.setting.putAll({
      if (Pref.bufferSize > 96) SettingBoxKey.bufferSize: 96.0,
      if (Pref.bufferSizeWeak > 32) SettingBoxKey.bufferSizeWeak: 32.0,
      if (Pref.bufferSec > 108) SettingBoxKey.bufferSec: 108.0,
      if (Pref.bufferSecWeak > 30) SettingBoxKey.bufferSecWeak: 30.0,
    });
  }

  static Future<void> _apply(
    Map<String, Object> values, {
    required bool applyNow,
    int? slot,
  }) async {
    if (slot != null) {
      await OrientationPolicy.prepareCleanPresetSlot(slot);
      await GStorage.setting.putAll({
        for (final e in values.entries)
          if (!_nonRotationKeys.contains(e.key)) e.key: e.value,
      });
    } else {
      await GStorage.setting.putAll(values);
    }
    await OrientationPolicy.compile();
    if (applyNow) await OrientationPolicy.applyStartup();
  }
}