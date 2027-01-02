import 'dart:io';
import 'dart:math' show sqrt;

import 'package:PiliBro/common/widgets/gesture/horizontal_drag_gesture_recognizer.dart'
    show deviceTouchSlop;
import 'package:PiliBro/common/widgets/pair.dart';
import 'package:PiliBro/http/constants.dart';
import 'package:PiliBro/models/common/bar_hide_type.dart';
import 'package:PiliBro/models/common/dynamic/dynamic_badge_mode.dart';
import 'package:PiliBro/models/common/dynamic/dynamics_type.dart';
import 'package:PiliBro/models/common/dynamic/up_panel_position.dart';
import 'package:PiliBro/models/common/focus_reaction.dart';
import 'package:PiliBro/models/common/follow_order_type.dart';
import 'package:PiliBro/models/common/member/tab_type.dart';
import 'package:PiliBro/models/common/mine_button_type.dart';
import 'package:PiliBro/models/common/mine_tab_type.dart';
import 'package:PiliBro/models/common/msg/msg_unread_type.dart';
import 'package:PiliBro/models/common/nav_bar_config.dart';
import 'package:PiliBro/models/common/rcmd_filter_scope.dart';
import 'package:PiliBro/models/common/reply/reply_sort_type.dart';
import 'package:PiliBro/models/common/sponsor_block/segment_type.dart';
import 'package:PiliBro/models/common/sponsor_block/skip_type.dart';
import 'package:PiliBro/models/common/super_chat_type.dart';
import 'package:PiliBro/models/common/super_resolution_type.dart';
import 'package:PiliBro/models/common/theme/theme_type.dart';
import 'package:PiliBro/models/common/time_display_mode.dart';
import 'package:PiliBro/models/common/video/base_quality.dart';
import 'package:PiliBro/models/common/video/cdn_type.dart';
import 'package:PiliBro/models/common/video/subtitle_pref_type.dart';
import 'package:PiliBro/models/common/video/video_decode_type.dart';
import 'package:PiliBro/models/user/danmaku_rule.dart';
import 'package:PiliBro/models/user/info.dart';
import 'package:PiliBro/pages/setting/pages/fullscreen_sc.dart'
    show kFullScreenSCWidth;
import 'package:PiliBro/plugin/pl_player/models/auto_fullscreen_mode.dart';
import 'package:PiliBro/plugin/pl_player/models/bottom_progress_behavior.dart';
import 'package:PiliBro/plugin/pl_player/models/hwdec_type.dart';
import 'package:PiliBro/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliBro/utils/device_utils.dart';
import 'package:PiliBro/utils/extension/iterable_ext.dart';
import 'package:PiliBro/utils/login_utils.dart';
import 'package:PiliBro/utils/platform_utils.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:PiliBro/utils/utils.dart';
import 'package:bro_rotate/bro_rotate.dart';
import 'package:crypto/crypto.dart';
import 'package:flex_seed_scheme/flex_seed_scheme.dart' show FlexSchemeVariant;
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

abstract final class Pref {
  static bool get enableAudioFirst =>
      _setting.get(SettingBoxKey.enableAudioFirst, defaultValue: false);

  static bool get preferAudioEntry =>
      _setting.get(SettingBoxKey.preferAudioEntry, defaultValue: true);

  static final Box _setting = GStorage.setting;
  static final Box _video = GStorage.video;
  static final Box _localCache = GStorage.localCache;

  static UserInfoData? get userInfoCache =>
      GStorage.userInfo.get('userInfoCache');

  static List<double> get dynamicDetailRatio => List<double>.from(
    _setting.get(
      SettingBoxKey.dynamicDetailRatio,
      defaultValue: const [60.0, 40.0],
    ),
  );

  static Set<int> get blackMids => Set<int>.from(
    (_localCache.get(LocalCacheKey.blackMids) as Iterable?) ?? const <int>{},
  );

  static set blackMids(Set<int> blackMidsSet) =>
      _localCache.put(LocalCacheKey.blackMids, blackMidsSet);

  static RuleFilter get danmakuFilterRule => _localCache.get(
    LocalCacheKey.danmakuFilterRules,
    defaultValue: RuleFilter.empty(),
  );

  static void setBlackMid(int mid) {}

  static void removeBlackMid(int mid) {}

  static MemberTabType get memberTab =>
      MemberTabType.values[_setting.get(
        SettingBoxKey.memberTab,
        defaultValue: 0,
      )];

  static int get _themeTypeInt => _setting.get(
    SettingBoxKey.themeMode,
    defaultValue: ThemeType.system.index,
  );

  static ThemeType get themeType => ThemeType.values[_themeTypeInt];

  static ThemeMode get themeMode => switch (_themeTypeInt) {
    0 => ThemeMode.light,
    1 => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  static List<double> get springDescription => List<double>.from(
    _setting.get(SettingBoxKey.springDescription) ??
        // duration: 0.3, bounce: 0.0
        const [1.0, 438.64908449286037, 41.88790204786391],
  );
  //   [0.5, 100.0, 2.2 * math.sqrt(50)], // [mass, stiffness, damping]

  static List<double> get speedList => List<double>.from(
    _video.get(
      VideoBoxKey.speedsList,
      defaultValue: const [
        0.5,
        0.75,
        1.0,
        1.5,
        2.0,
        2.5,
        3.0,
        3.5,
        4.0,
        4.5,
        5.0,
        6.0,
        7.0,
        8.0,
        10.0,
        12.0,
      ],
    ),
  );

  static List<Pair<SegmentType, SkipType>> get blockSettings {
    final list = _setting.get(SettingBoxKey.blockSettings) as List?;
    if (list == null || list.length > SegmentType.values.length) {
      return SegmentType.values
          .map(
            (i) => Pair<SegmentType, SkipType>(
              first: i,
              second: switch (i) {
                .sponsor || .intro => .skipOnce,
                .filler => .showOnly,
                _ => .skipManually,
              },
            ),
          )
          .toList();
    }
    return SegmentType.values
        .map(
          (item) => Pair<SegmentType, SkipType>(
            first: item,
            second: item.index < list.length
                ? .values[list[item.index]]
                : .skipOnce,
          ),
        )
        .toList();
  }

  static List<Color> get blockColor {
    final list = _setting.get(SettingBoxKey.blockColor) as List?;
    if (list == null || list.length != SegmentType.values.length) {
      return SegmentType.values.map((i) => i.color).toList();
    }
    return SegmentType.values.map(
      (item) {
        final String e = list[item.index];
        final color = e.isNotEmpty ? int.tryParse('FF$e', radix: 16) : null;
        return color != null ? Color(color) : item.color;
      },
    ).toList();
  }

  static bool get feedBackEnable =>
      _setting.get(SettingBoxKey.feedBackEnable, defaultValue: false);

  static int get picQuality =>
      _setting.get(SettingBoxKey.defaultPicQa, defaultValue: 10);

  static DynamicBadgeMode get dynamicBadgeType =>
      DynamicBadgeMode.values[_setting.get(
        SettingBoxKey.dynamicBadgeMode,
        defaultValue: DynamicBadgeMode.point.index,
      )];

  static DynamicBadgeMode get msgBadgeMode =>
      DynamicBadgeMode.values[_setting.get(
        SettingBoxKey.msgBadgeMode,
        defaultValue: DynamicBadgeMode.number.index,
      )];

  static Set<MsgUnReadType> get msgUnReadType =>
      (_setting.get(SettingBoxKey.msgUnReadType) as List?)
          ?.map((index) => MsgUnReadType.values[index])
          .toSet() ??
      MsgUnReadType.values.where((item) => item != MsgUnReadType.like).toSet();

  static NavigationBarType get defaultHomePage =>
      NavigationBarType.values[defaultHomePageIndex];

  static int get defaultHomePageIndex => _setting.get(
    SettingBoxKey.defaultHomePage,
    defaultValue: NavigationBarType.home.index,
  );

  static int get previewQ =>
      _setting.get(SettingBoxKey.previewQuality, defaultValue: 100);

  static double get smallCardWidth =>
      _setting.get(SettingBoxKey.smallCardWidth, defaultValue: 240.0);

  static double get recommendCardWidth =>
      _setting.get(SettingBoxKey.recommendCardWidth, defaultValue: 240.0);

  /// 卡片之间的缝隙
  static double get cardSpace =>
      _setting.get(SettingBoxKey.cardSpace, defaultValue: 8.0);

  /// 页面左右边距
  static double get safeSpace =>
      _setting.get(SettingBoxKey.safeSpace, defaultValue: 12.0);

  static UpPanelPosition get upPanelPosition =>
      UpPanelPosition.values[_setting.get(
        SettingBoxKey.upPanelPosition,
        defaultValue: UpPanelPosition.leftFixed.index,
      )];

  static FullScreenMode get fullScreenMode {
    int? index = _setting.get(SettingBoxKey.fullScreenMode);
    if (index == null) {
      final FullScreenMode mode = horizontalScreen && DeviceUtils.isTablet
          ? .none
          : .auto;
      _setting.put(SettingBoxKey.fullScreenMode, mode.index);
      return mode;
    }
    return FullScreenMode.values[index];
  }

  static OrientationPolicyMode get orientationPolicyMode =>
      OrientationPolicyMode.values[_setting.get(
        SettingBoxKey.orientationPolicyMode,
        defaultValue: OrientationPolicyMode.simple.index,
      )];

  static bool get controlsLockOrientation =>
      _setting.get(SettingBoxKey.controlsLockOrientation, defaultValue: true);

  static AppInitialOrientation get appInitialOrientation =>
      AppInitialOrientation.values[_setting.get(
        SettingBoxKey.appInitialOrientation,
        defaultValue: AppInitialOrientation.system.index,
      )];

  static AppRotationMode get appRotationMode =>
      AppRotationMode.values[_setting.get(
        SettingBoxKey.appRotationMode,
        defaultValue: AppRotationMode.followSystem.index,
      )];

  static FullScreenRotationSource get fullScreenRotationSource =>
      FullScreenRotationSource.values[_setting.get(
        SettingBoxKey.fullScreenRotationSource,
        defaultValue: FullScreenRotationSource.followWindowed.index,
      )];

  static FullScreenAllowedOrientation get fullScreenAllowedOrientation =>
      FullScreenAllowedOrientation.values[_setting.get(
        SettingBoxKey.fullScreenAllowedOrientation,
        defaultValue: FullScreenAllowedOrientation.all.index,
      )];

  // 0 关，1 按时段，2 跟随系统深色，3 按时段切换预设，4 按深浅切换预设
  static int get bedMode =>
      _setting.get(SettingBoxKey.bedMode, defaultValue: 0);

  static int get bedStart =>
      _setting.get(SettingBoxKey.bedStart, defaultValue: 1410);

  static int get bedEnd =>
      _setting.get(SettingBoxKey.bedEnd, defaultValue: 540);

  static int get bedDaySlot =>
      _setting.get(SettingBoxKey.bedDaySlot, defaultValue: 0);

  static int get bedNightSlot =>
      _setting.get(SettingBoxKey.bedNightSlot, defaultValue: 1);

  // 0 关；1/2/3 画面旋转 90°/180°/270°；5/6/7 方向映射 90°/180°/270°
  static int get orientationOverlay =>
      _setting.get(SettingBoxKey.orientationOverlay, defaultValue: 0);

  static bool get gravityFollowSystemLock =>
      _setting.get(SettingBoxKey.gravityFollowSystemLock, defaultValue: true);

  static OrientationFullscreenTrigger get orientationFullscreenTrigger =>
      OrientationFullscreenTrigger.values[_setting.get(
        SettingBoxKey.orientationFullscreenTrigger,
        defaultValue: OrientationFullscreenTrigger.off.index,
      )];

  static OrientationTriggerSource get orientationTriggerSource =>
      OrientationTriggerSource.values[_setting.get(
        SettingBoxKey.orientationTriggerSource,
        defaultValue: OrientationTriggerSource.system.index,
      )];

  static ExitOrientationMode get exitOrientationMode =>
      ExitOrientationMode.values[_setting.get(
        SettingBoxKey.exitOrientationMode,
        defaultValue: ExitOrientationMode.restoreApp.index,
      )];

  static int get finalDirectionMask =>
      _setting.get(SettingBoxKey.finalDirectionMask, defaultValue: 0);

  static AppInitialOrientation get advancedAppInitialOrientation =>
      AppInitialOrientation.values[_setting.get(
        SettingBoxKey.advancedAppInitialOrientation,
        defaultValue: AppInitialOrientation.system.index,
      )];

  static AppRotationMode get advancedAppRotationMode =>
      AppRotationMode.values[_setting.get(
        SettingBoxKey.advancedAppRotationMode,
        defaultValue: AppRotationMode.lockInitial.index,
      )];

  static WindowedPlayerRotationMode get advancedWindowedPlayerRotationMode =>
      WindowedPlayerRotationMode.values[_setting.get(
        SettingBoxKey.advancedWindowedPlayerRotationMode,
        defaultValue: WindowedPlayerRotationMode.inheritApp.index,
      )];

  static bool get advancedLandscapeEnter =>
      _setting.get(SettingBoxKey.advancedLandscapeEnter, defaultValue: true);

  static bool get advancedPortraitExit =>
      _setting.get(SettingBoxKey.advancedPortraitExit, defaultValue: true);

  static OrientationTriggerSource get advancedEnterTriggerSource =>
      OrientationTriggerSource.values[_setting.get(
        SettingBoxKey.advancedEnterTriggerSource,
        defaultValue: OrientationTriggerSource.appGravity.index,
      )];

  static OrientationTriggerSource get advancedExitTriggerSource =>
      OrientationTriggerSource.values[_setting.get(
        SettingBoxKey.advancedExitTriggerSource,
        defaultValue: OrientationTriggerSource.appGravity.index,
      )];

  static OrientationTriggerContent get advancedTriggerContent =>
      OrientationTriggerContent.values[_setting.get(
        SettingBoxKey.advancedTriggerContent,
        defaultValue: OrientationTriggerContent.landscapeVideo.index,
      )];

  static EntryOrientationPolicy get advancedManualEntryOrientation =>
      EntryOrientationPolicy.values[_setting.get(
        SettingBoxKey.advancedManualEntryOrientation,
        defaultValue: EntryOrientationPolicy.video.index,
      )];

  static EntryOrientationPolicy get advancedAutoEntryOrientation =>
      EntryOrientationPolicy.values[_setting.get(
        SettingBoxKey.advancedAutoEntryOrientation,
        defaultValue: EntryOrientationPolicy.video.index,
      )];

  static EntryOrientationPolicy get advancedOrientationEntryOrientation =>
      EntryOrientationPolicy.values[_setting.get(
        SettingBoxKey.advancedOrientationEntryOrientation,
        defaultValue: EntryOrientationPolicy.triggerDirection.index,
      )];

  static FullScreenRotationSource get advancedFullScreenRotationSource =>
      FullScreenRotationSource.values[_setting.get(
        SettingBoxKey.advancedFullScreenRotationSource,
        defaultValue: FullScreenRotationSource.alwaysAuto.index,
      )];

  static FullScreenAllowedOrientation get advancedFullScreenAllowedOrientation =>
      FullScreenAllowedOrientation.values[_setting.get(
        SettingBoxKey.advancedFullScreenAllowedOrientation,
        defaultValue: FullScreenAllowedOrientation.entryAxis.index,
      )];

  static bool get advancedGravityFollowSystemLock => _setting.get(
    SettingBoxKey.advancedGravityFollowSystemLock,
    defaultValue: true,
  );

  static int get advancedAngleDegrees =>
      _setting.get(SettingBoxKey.advancedAngleDegrees, defaultValue: 30);

  static int get advancedAutoExitCauses => _setting.get(
    SettingBoxKey.advancedAutoExitCauses,
    defaultValue: FullscreenEntryCauseMask.all,
  );

  static int get advancedManualExitConfirmations => _setting.get(
    SettingBoxKey.advancedManualExitConfirmations,
    defaultValue: 0,
  );

  static ExitOrientationMode get advancedExitOrientationMode =>
      ExitOrientationMode.values[_setting.get(
        SettingBoxKey.advancedExitOrientationMode,
        defaultValue: ExitOrientationMode.restoreApp.index,
      )];

  static BrotherPhaseConfig get brotherAppPhase {
    final raw = _setting.get(SettingBoxKey.brotherAppPhase);
    return raw == null
        ? BrotherPhaseConfig.defaultApp
        : BrotherPhaseConfig.fromStorage(raw);
  }

  static BrotherPhaseConfig get brotherWindowedPhase {
    final raw = _setting.get(SettingBoxKey.brotherWindowedPhase);
    return raw == null
        ? BrotherPhaseConfig.defaultWindowed
        : BrotherPhaseConfig.fromStorage(raw);
  }

  static BrotherPhaseConfig get brotherFullscreenPhase {
    final raw = _setting.get(SettingBoxKey.brotherFullscreenPhase);
    return raw == null
        ? BrotherPhaseConfig.defaultFullscreen
        : BrotherPhaseConfig.fromStorage(raw);
  }

  static int get brotherFullscreenEnterOverrideMask => _setting.get(
    SettingBoxKey.brotherFullscreenEnterOverrideMask,
    defaultValue: 0,
  );

  static BrotherDirectionAction get brotherFullscreenManualEnter =>
      BrotherDirectionAction.values[_setting.get(
        SettingBoxKey.brotherFullscreenManualEnter,
        defaultValue: BrotherDirectionAction.video.index,
      )];

  static BrotherDirectionAction get brotherFullscreenPlaybackEnter =>
      BrotherDirectionAction.values[_setting.get(
        SettingBoxKey.brotherFullscreenPlaybackEnter,
        defaultValue: BrotherDirectionAction.video.index,
      )];

  static BrotherDirectionAction get brotherFullscreenOrientationEnter =>
      BrotherDirectionAction.values[_setting.get(
        SettingBoxKey.brotherFullscreenOrientationEnter,
        defaultValue: BrotherDirectionAction.triggerDirection.index,
      )];

  static int get brotherWindowedResumeOverrideMask => _setting.get(
    SettingBoxKey.brotherWindowedResumeOverrideMask,
    defaultValue: 0,
  );

  static BrotherDirectionAction get brotherWindowedManualResume =>
      BrotherDirectionAction.values[_setting.get(
        SettingBoxKey.brotherWindowedManualResume,
        defaultValue: BrotherDirectionAction.keepCurrent.index,
      )];

  static BrotherDirectionAction get brotherWindowedPlaybackResume =>
      BrotherDirectionAction.values[_setting.get(
        SettingBoxKey.brotherWindowedPlaybackResume,
        defaultValue: BrotherDirectionAction.keepCurrent.index,
      )];

  static BrotherDirectionAction get brotherWindowedOrientationResume =>
      BrotherDirectionAction.values[_setting.get(
        SettingBoxKey.brotherWindowedOrientationResume,
        defaultValue: BrotherDirectionAction.triggerDirection.index,
      )];

  static bool get brotherLandscapeEnter =>
      _setting.get(SettingBoxKey.brotherLandscapeEnter, defaultValue: true);

  static bool get brotherPortraitExit =>
      _setting.get(SettingBoxKey.brotherPortraitExit, defaultValue: true);

  static int get brotherEnterSignalMask => _setting.get(
    SettingBoxKey.brotherEnterSignalMask,
    defaultValue: BrotherOrientationSignalMask.proposedSystem,
  );

  static int get brotherEnterSignalRequired => _setting.get(
    SettingBoxKey.brotherEnterSignalRequired,
    defaultValue: 1,
  );

  static int get brotherExitSignalMask => _setting.get(
    SettingBoxKey.brotherExitSignalMask,
    defaultValue: BrotherOrientationSignalMask.proposedSystem,
  );

  static int get brotherExitSignalRequired => _setting.get(
    SettingBoxKey.brotherExitSignalRequired,
    defaultValue: 1,
  );

  static int get brotherManualExitSignalMask => _setting.get(
    SettingBoxKey.brotherManualExitSignalMask,
    defaultValue: BrotherOrientationSignalMask.window,
  );

  static int get brotherManualExitSignalRequired => _setting.get(
    SettingBoxKey.brotherManualExitSignalRequired,
    defaultValue: 0,
  );

  static int get brotherEnterTargetMask => _setting.get(
    SettingBoxKey.brotherEnterTargetMask,
    defaultValue: BrotherTriggerTargetMask.allLandscape,
  );

  static int get brotherExitTargetMask => _setting.get(
    SettingBoxKey.brotherExitTargetMask,
    defaultValue: BrotherTriggerTargetMask.allPortrait,
  );

  static int get brotherAutoExitCauses => _setting.get(
    SettingBoxKey.brotherAutoExitCauses,
    defaultValue:
        FullscreenEntryCauseMask.manual | FullscreenEntryCauseMask.orientation,
  );

  static int get brotherManualExitConfirmations => _setting.get(
    SettingBoxKey.brotherManualExitConfirmations,
    defaultValue: 0,
  );

  static BtmProgressBehavior get btmProgressBehavior =>
      BtmProgressBehavior.values[_setting.get(
        SettingBoxKey.btmProgressBehavior,
        defaultValue: BtmProgressBehavior.alwaysShow.index,
      )];

  static bool get fixedBottomProgress =>
      _setting.get(SettingBoxKey.fixedBottomProgress, defaultValue: true);

  static bool get fixedBottomProgressFs =>
      _setting.get(SettingBoxKey.fixedBottomProgressFs, defaultValue: false);

  static double get progressBarSideSpace =>
      _setting.get(SettingBoxKey.progressBarSideSpace, defaultValue: 20.0);

  static double get bottomControlSideSpace =>
      _setting.get(SettingBoxKey.bottomControlSideSpace, defaultValue: 10.0);

  static SubtitlePrefType get subtitlePreference =>
      SubtitlePrefType.values[_setting.get(
        SettingBoxKey.subtitlePreference,
        defaultValue: SubtitlePrefType.auto.index,
      )];

  static int get subtitleFollowerThreshold => _setting.get(
    SettingBoxKey.subtitleFollowerThreshold,
    defaultValue: 1000,
  );

  static bool get useRelativeSlide =>
      _setting.get(SettingBoxKey.useRelativeSlide, defaultValue: false);

  static int get sliderDuration =>
      _setting.get(SettingBoxKey.sliderDuration, defaultValue: 90);

  static int get defaultVideoQa => _setting.get(
    SettingBoxKey.defaultVideoQa,
    defaultValue: VideoQuality.super8k.code,
  );

  static int get defaultVideoQaCellular => _setting.get(
    SettingBoxKey.defaultVideoQaCellular,
    defaultValue: VideoQuality.high1080.code,
  );

  static int get defaultAudioQa => _setting.get(
    SettingBoxKey.defaultAudioQa,
    defaultValue: AudioQuality.hiRes.code,
  );

  static int get defaultAudioQaCellular => _setting.get(
    SettingBoxKey.defaultAudioQaCellular,
    defaultValue: AudioQuality.k192.code,
  );

  static List<VideoDecodeFormatType> get preferCodecs {
    final codecs = _setting.get(SettingBoxKey.preferCodecs);
    if (codecs is List) {
      return codecs.map((i) => VideoDecodeFormatType.values.byName(i)).toList();
    }
    return PlatformUtils.isMobile
        ? const <VideoDecodeFormatType>[.AVC, .HEVC]
        : const <VideoDecodeFormatType>[.AVC, .AV1];
  }

  static List<VideoDecodeFormatType> get preferCodecsCellular {
    final codecs = _setting.get(SettingBoxKey.preferCodecsCellular);
    if (codecs is List) {
      return codecs.map((i) => VideoDecodeFormatType.values.byName(i)).toList();
    }
    return const <VideoDecodeFormatType>[.HEVC, .AV1];
  }

  static bool get wiredNetworkPolicy =>
      _setting.get(SettingBoxKey.wiredNetworkPolicy, defaultValue: false);

  static int get wiredMinLinkSpeed =>
      _setting.get(SettingBoxKey.wiredMinLinkSpeed, defaultValue: 1000);

  static bool get wiredNonstandardLinkSpeed => _setting.get(
    SettingBoxKey.wiredNonstandardLinkSpeed,
    defaultValue: false,
  );

  static bool get wifiNetworkPolicy =>
      _setting.get(SettingBoxKey.wifiNetworkPolicy, defaultValue: false);

  static int get wifiNetworkPolicyMode =>
      _setting.get(SettingBoxKey.wifiNetworkPolicyMode, defaultValue: 0);

  static int get wifiRssiThreshold =>
      _setting.get(SettingBoxKey.wifiRssiThreshold, defaultValue: -70);

  static int get wifiMinLinkSpeed =>
      _setting.get(SettingBoxKey.wifiMinLinkSpeed, defaultValue: 100);

  static bool get desktopHighBitrateHevc => _setting.get(
    SettingBoxKey.desktopHighBitrateHevc,
    defaultValue: false,
  );

  static int get desktopHighBitrateHevcQuality => _setting.get(
    SettingBoxKey.desktopHighBitrateHevcQuality,
    defaultValue: VideoQuality.high1080plus.code,
  );

  // Bilibili DASH bandwidth is kept in its raw bit/s unit.
  static int get desktopHighBitrateHevcThresholdBps => _setting.get(
    SettingBoxKey.desktopHighBitrateHevcThresholdBps,
    defaultValue: 114514000,
  );

  static List<Map<String, dynamic>> get networkPeakPeriods =>
      (_setting.get(SettingBoxKey.networkPeakPeriods) as List?)
          ?.whereType<Map>()
          .map(Map<String, dynamic>.from)
          .toList() ??
      const [];

  static List<VideoDecodeFormatType> get networkPeakCodecs {
    final codecs = _setting.get(SettingBoxKey.networkPeakCodecs);
    if (codecs is List) {
      return codecs
          .whereType<String>()
          .map(VideoDecodeFormatType.values.byName)
          .toList();
    }
    return const [];
  }

  static int get cellularQualityMode =>
      _setting.get(SettingBoxKey.cellularQualityMode, defaultValue: 0);

  static String get cellularQualityMatch =>
      _setting.get(SettingBoxKey.cellularQualityMatch, defaultValue: '');

  static int get cellularQualityJudgeMode =>
      _setting.get(SettingBoxKey.cellularQualityJudgeMode, defaultValue: 3);

  static int get cellularDownstreamThresholdKbps => _setting.get(
    SettingBoxKey.cellularDownstreamThresholdKbps,
    defaultValue: 100000,
  );

  static int get cellularDbmThreshold =>
      _setting.get(SettingBoxKey.cellularDbmThreshold, defaultValue: -105);

  static int get cellularSignalLevelThreshold => _setting.get(
    SettingBoxKey.cellularSignalLevelThreshold,
    defaultValue: 3,
  );

  static int get webviewUaType =>
      _setting.get(SettingBoxKey.webviewUaType, defaultValue: 1);

  static String get webviewUaCustom =>
      _setting.get(SettingBoxKey.webviewUaCustom, defaultValue: '');

  static String get hardwareDecoding => _setting.get(
    SettingBoxKey.hardwareDecoding,
    defaultValue: HwDecType.kHwdec,
  );

  static String get videoSync =>
      _setting.get(SettingBoxKey.videoSync, defaultValue: 'display-resample-vdrop');

  // 与 mpv 自动插入的 scaletempo2 的 max-speed 默认值一致；等于它时不传 af，
  // 完全走 mpv 原生路径。设置时等于 8 会删掉这个键，这里比较的是同一个字面量。
  static const double muteAboveSpeedDefault = 8.0;

  static double get muteAboveSpeed =>
      (_setting.get(SettingBoxKey.muteAboveSpeed) as num?)?.toDouble() ??
      muteAboveSpeedDefault;

  static bool get lightTempo =>
      _setting.get(SettingBoxKey.lightTempo, defaultValue: false);

  static String? get tempoFilter {
    if (lightTempo) return 'scaletempo';
    final speed = muteAboveSpeed;
    return speed == muteAboveSpeedDefault
        ? null
        : 'scaletempo2=max-speed=$speed';
  }

  static String get hwdecWatchWords =>
      _setting.get(SettingBoxKey.hwdecWatchWords, defaultValue: 'no -copy');

  static bool get hwdecWatchWhitelist =>
      _setting.get(SettingBoxKey.hwdecWatchWhitelist, defaultValue: false);

  static int get hwdecWatchSeconds =>
      _setting.get(SettingBoxKey.hwdecWatchSeconds, defaultValue: 1719);

  // 安卓硬解：倍速到这里起，把「帧率 × 倍速」作为 operating-rate 告诉解码器；0 关闭
  static double get operatingRateFromSpeed =>
      (_setting.get(SettingBoxKey.operatingRateFromSpeed, defaultValue: 0)
              as num)
          .toDouble();

  static bool get decoderFramedrop =>
      _setting.get(SettingBoxKey.decoderFramedrop, defaultValue: false);

  static bool get hrSeek =>
      _setting.get(SettingBoxKey.hrSeek, defaultValue: false);

  static int get hrSeekFallbackMode =>
      _setting.get(SettingBoxKey.hrSeekFallbackMode, defaultValue: 1);

  static int get hrSeekFallbackSpanMs =>
      _setting.get(SettingBoxKey.hrSeekFallbackSpanMs, defaultValue: 5500);

  static String get autosync => _setting.get(
    SettingBoxKey.autosync,
    defaultValue: Platform.isAndroid ? '30' : '0',
  );

  static CDNService get defaultCDNService {
    if (_setting.get(SettingBoxKey.CDNService) case final String cdnName) {
      return CDNService.values.byName(cdnName);
    }
    return CDNService.backupUrl;
  }

  static List<CDNService>? _cdnServices;
  static List<CDNService>? _cdnServicesCellular;

  static List<CDNService> get defaultCDNServices =>
      _cdnServices ??= _readCDNServices(SettingBoxKey.CDNServices);

  static List<CDNService> get defaultCDNServicesCellular =>
      _cdnServicesCellular ??= _readCDNServices(
        SettingBoxKey.CDNServicesCellular,
      );

  static void setCDNServices(bool cellular, List<CDNService> services) {
    final frozen = List<CDNService>.unmodifiable(services);
    if (cellular) {
      _cdnServicesCellular = frozen;
    } else {
      _cdnServices = frozen;
    }
  }

  static List<CDNService> _readCDNServices(String key) {
    if (_setting.get(key) case final List stored) {
      final result = <CDNService>[];
      for (final name in stored.whereType<String>()) {
        for (final cdn in CDNService.values) {
          if (cdn.name == name && !result.contains(cdn)) {
            result.add(cdn);
            break;
          }
        }
      }
      if (result.isNotEmpty) return List<CDNService>.unmodifiable(result);
    }
    final legacy = defaultCDNService;
    return List<CDNService>.unmodifiable([
      legacy,
      for (final cdn in const [
        CDNService.backupUrl,
        CDNService.baseUrl,
        CDNService.ali,
        CDNService.cos,
        CDNService.hw,
      ])
        if (cdn != legacy) cdn,
    ]);
  }

  static String get banWordForRecommend =>
      _setting.get(SettingBoxKey.banWordForRecommend, defaultValue: '');

  static String get banWordForReply =>
      _setting.get(SettingBoxKey.banWordForReply, defaultValue: '');

  static String get banWordForZone =>
      _setting.get(SettingBoxKey.banWordForZone, defaultValue: '');

  // 见 RcmdSource；默认只勾 Web、权重都是 1：App 推荐会在登录设备里留下一条
  // App 记录，不替用户做这个决定
  static int get rcmdSources =>
      _setting.get(SettingBoxKey.rcmdSources, defaultValue: 0x01010101);

  static bool get rcmdPersonalized =>
      _setting.get(SettingBoxKey.rcmdPersonalized, defaultValue: true);

  static bool get rcmdAnonymous =>
      _setting.get(SettingBoxKey.rcmdAnonymous, defaultValue: false);

  static bool get replyLegacyIdentity =>
      _setting.get(SettingBoxKey.replyLegacyIdentity, defaultValue: true);

  static bool get rcmdBlockLive =>
      _setting.get(SettingBoxKey.rcmdBlockLive, defaultValue: true);

  static bool get rcmdReportClick =>
      _setting.get(SettingBoxKey.rcmdReportClick, defaultValue: false);

  static bool get rcmdInterestDone =>
      _setting.get(SettingBoxKey.rcmdInterestDone, defaultValue: false);

  static int get webRcmdPs =>
      _setting.get(SettingBoxKey.webRcmdPs, defaultValue: 20);

  static int get webRcmdFreshType =>
      _setting.get(SettingBoxKey.webRcmdFreshType, defaultValue: 4);

  static String get systemProxyHost =>
      _setting.get(SettingBoxKey.systemProxyHost, defaultValue: '');

  static String get systemProxyPort =>
      _setting.get(SettingBoxKey.systemProxyPort, defaultValue: '');

  static DynamicsTabType get defaultDynamicType =>
      DynamicsTabType.values[defaultDynamicTypeIndex];

  static int get defaultDynamicTypeIndex => _setting.get(
    SettingBoxKey.defaultDynamicType,
    defaultValue: DynamicsTabType.all.index,
  );

  static bool get showDynInteraction =>
      _setting.get(SettingBoxKey.showDynInteraction, defaultValue: true);

  static bool get dynCompactVideoCard => _setting.get(
    SettingBoxKey.dynCompactVideoCard,
    defaultValue: true,
  );

  static double get blockLimit =>
      _setting.get(SettingBoxKey.blockLimit, defaultValue: 0.0);

  static double get refreshDisplacement => _setting.get(
    SettingBoxKey.refreshDisplacement,
    defaultValue: PlatformUtils.isMobile ? 20.0 : 40.0,
  );

  static String get blockUserID {
    String? blockUserID = _setting.get(SettingBoxKey.blockUserID);
    if (blockUserID == null || blockUserID.isEmpty) {
      blockUserID = Digest(
        List.generate(16, (_) => Utils.random.nextInt(256)),
      ).toString();
      _setting.put(SettingBoxKey.blockUserID, blockUserID);
    }
    return blockUserID;
  }

  static bool get blockToast =>
      _setting.get(SettingBoxKey.blockToast, defaultValue: true);

  static String get blockServer => _setting.get(
    SettingBoxKey.blockServer,
    defaultValue: HttpString.sponsorBlockBaseUrl,
  );

  static bool get blockTrack =>
      _setting.get(SettingBoxKey.blockTrack, defaultValue: !kDebugMode);

  static bool get blockDisableHttp2 =>
      _setting.get(SettingBoxKey.blockDisableHttp2, defaultValue: true);

  static bool get checkDynamic =>
      _setting.get(SettingBoxKey.checkDynamic, defaultValue: true);

  static bool get silver2coin =>
      _setting.get(SettingBoxKey.silver2coin, defaultValue: false);

  static bool get mangaCheckin =>
      _setting.get(SettingBoxKey.mangaCheckin, defaultValue: true);

  static int get dynamicPeriod =>
      _setting.get(SettingBoxKey.dynamicPeriod, defaultValue: 360000);

  static FlexSchemeVariant get schemeVariant =>
      FlexSchemeVariant.values[_setting.get(
        SettingBoxKey.schemeVariant,
        defaultValue: FlexSchemeVariant.material3Legacy.index,
      )];

  static double get danmakuFontScaleFS => _setting.get(
    SettingBoxKey.danmakuFontScaleFS,
    defaultValue: PlatformUtils.isMobile ? 1.2 : 1.7,
  );

  static bool get danmakuMassiveMode =>
      _setting.get(SettingBoxKey.danmakuMassiveMode, defaultValue: false);

  static bool get danmakuFixedV =>
      _setting.get(SettingBoxKey.danmakuFixedV, defaultValue: false);

  static bool get danmakuStatic2Scroll =>
      _setting.get(SettingBoxKey.danmakuStatic2Scroll, defaultValue: false);

  static double get subtitleFontScale =>
      _setting.get(SettingBoxKey.subtitleFontScale, defaultValue: 1.0);

  static double get subtitleFontScaleFS =>
      _setting.get(SettingBoxKey.subtitleFontScaleFS, defaultValue: 1.5);

  static bool get showViewPoints =>
      _setting.get(SettingBoxKey.showViewPoints, defaultValue: true);

  static bool get showRelatedVideo =>
      _setting.get(SettingBoxKey.showRelatedVideo, defaultValue: true);

  static bool get showVideoReply =>
      _setting.get(SettingBoxKey.showVideoReply, defaultValue: true);

  static bool get showBangumiReply =>
      _setting.get(SettingBoxKey.showBangumiReply, defaultValue: true);

  static bool get alwaysExpandIntroPanel =>
      _setting.get(SettingBoxKey.alwaysExpandIntroPanel, defaultValue: true);

  static bool get expandIntroPanelH =>
      _setting.get(SettingBoxKey.expandIntroPanelH, defaultValue: true);

  static bool get horizontalSeasonPanel => _setting.get(
    SettingBoxKey.horizontalSeasonPanel,
    defaultValue: horizontalScreen,
  );

  static bool get horizontalMemberPage => _setting.get(
    SettingBoxKey.horizontalMemberPage,
    defaultValue: horizontalScreen,
  );

  static int? get replyLengthLimit {
    int length = _setting.get(SettingBoxKey.replyLengthLimit, defaultValue: 6);
    if (length < 1) {
      return null;
    }
    return length;
  }

  static int get defaultPicQa =>
      _setting.get(SettingBoxKey.defaultPicQa, defaultValue: 10);

  static double get danmakuLineHeight =>
      _setting.get(SettingBoxKey.danmakuLineHeight, defaultValue: 1.6);

  static bool get showArgueMsg =>
      _setting.get(SettingBoxKey.showArgueMsg, defaultValue: true);

  static bool get reverseFromFirst =>
      _setting.get(SettingBoxKey.reverseFromFirst, defaultValue: true);

  static int get subtitlePaddingH =>
      _setting.get(SettingBoxKey.subtitlePaddingH, defaultValue: 24);

  static int get subtitlePaddingB =>
      _setting.get(SettingBoxKey.subtitlePaddingB, defaultValue: 24);

  static double get subtitleBgOpacity =>
      _setting.get(SettingBoxKey.subtitleBgOpacity, defaultValue: 0.67);

  static double get subtitleStrokeWidth =>
      _setting.get(SettingBoxKey.subtitleStrokeWidth, defaultValue: 2.0);

  static int get subtitleFontWeight =>
      _setting.get(SettingBoxKey.subtitleFontWeight, defaultValue: 5);

  static bool get badCertificateCallback =>
      _setting.get(SettingBoxKey.badCertificateCallback, defaultValue: false);

  static bool get continuePlayingPart =>
      _setting.get(SettingBoxKey.continuePlayingPart, defaultValue: true);

  static bool get cdnSpeedTest =>
      _setting.get(SettingBoxKey.cdnSpeedTest, defaultValue: true);

  static double get autoUpdateFreq =>
      _setting.get(SettingBoxKey.autoUpdateFreq, defaultValue: 1.0) as double;

  static bool get horizontalPreview =>
      _setting.get(SettingBoxKey.horizontalPreview, defaultValue: false);

  static bool get openInBrowser =>
      _setting.get(SettingBoxKey.openInBrowser, defaultValue: false);

  static bool get savedRcmdTip =>
      _setting.get(SettingBoxKey.savedRcmdTip, defaultValue: true);

  static bool get showVipDanmaku =>
      _setting.get(SettingBoxKey.showVipDanmaku, defaultValue: true);

  static bool get mergeDanmaku =>
      _setting.get(SettingBoxKey.mergeDanmaku, defaultValue: false);

  static int get mergeDanmakuWindowSeconds =>
      _setting.get(SettingBoxKey.mergeDanmakuWindowSeconds, defaultValue: 20);

  static int get mergeDanmakuMaxDistance =>
      _setting.get(SettingBoxKey.mergeDanmakuMaxDistance, defaultValue: 5);

  static int get mergeDanmakuMaxCosine =>
      _setting.get(SettingBoxKey.mergeDanmakuMaxCosine, defaultValue: 45);

  static int get mergeDanmakuRepresentativePercent => _setting.get(
    SettingBoxKey.mergeDanmakuRepresentativePercent,
    defaultValue: 20,
  );

  static bool get mergeDanmakuUsePinyin =>
      _setting.get(SettingBoxKey.mergeDanmakuUsePinyin, defaultValue: true);

  static bool get mergeDanmakuCrossMode =>
      _setting.get(SettingBoxKey.mergeDanmakuCrossMode, defaultValue: false);

  static bool get mergeDanmakuSkipSubtitle =>
      _setting.get(SettingBoxKey.mergeDanmakuSkipSubtitle, defaultValue: true);

  static bool get mergeDanmakuSkipAdvanced =>
      _setting.get(SettingBoxKey.mergeDanmakuSkipAdvanced, defaultValue: true);

  static bool get mergeDanmakuSkipBottom =>
      _setting.get(SettingBoxKey.mergeDanmakuSkipBottom, defaultValue: false);

  static int get mergeDanmakuMarkPosition =>
      _setting.get(SettingBoxKey.mergeDanmakuMarkPosition, defaultValue: 2);

  static int get mergeDanmakuMarkThreshold =>
      _setting.get(SettingBoxKey.mergeDanmakuMarkThreshold, defaultValue: 1);

  static bool get danmakuEnlarge =>
      _setting.get(SettingBoxKey.danmakuEnlarge, defaultValue: true);

  static int get danmakuEnlargeThreshold =>
      _setting.get(SettingBoxKey.danmakuEnlargeThreshold, defaultValue: 7);

  static int get danmakuEnlargeLogBase =>
      _setting.get(SettingBoxKey.danmakuEnlargeLogBase, defaultValue: 7);

  static bool get showHotRcmd =>
      _setting.get(SettingBoxKey.showHotRcmd, defaultValue: true);

  static String get audioNormalization =>
      _setting.get(SettingBoxKey.audioNormalization, defaultValue: '0');

  static String get fallbackNormalization =>
      _setting.get(SettingBoxKey.fallbackNormalization, defaultValue: '0');

  static SuperResolutionType get superResolutionType {
    SuperResolutionType? superResolutionType;
    final index = _setting.get(SettingBoxKey.superResolutionType);
    if (index != null) {
      superResolutionType = SuperResolutionType.values.elementAtOrNull(index);
    }
    return superResolutionType ?? SuperResolutionType.disable;
  }

  static bool get preInitPlayer =>
      _setting.get(SettingBoxKey.preInitPlayer, defaultValue: false);

  static bool get mainTabBarView =>
      _setting.get(SettingBoxKey.mainTabBarView, defaultValue: true);

  static bool get searchSuggestion =>
      _setting.get(SettingBoxKey.searchSuggestion, defaultValue: true);

  static bool get showDecorate =>
      _setting.get(SettingBoxKey.showDecorate, defaultValue: true);

  static bool get showMedal =>
      _setting.get(SettingBoxKey.showMedal, defaultValue: true);

  static bool get enableLivePhoto =>
      _setting.get(SettingBoxKey.enableLivePhoto, defaultValue: true);

  static bool get showSeekPreview =>
      _setting.get(SettingBoxKey.showSeekPreview, defaultValue: true);

  static bool get showDmChart =>
      _setting.get(SettingBoxKey.showDmChart, defaultValue: true);

  static bool get showCodecLandscape =>
      _setting.get(SettingBoxKey.showCodecLandscape, defaultValue: true);

  static bool get enableCommAntifraud =>
      _setting.get(SettingBoxKey.enableCommAntifraud, defaultValue: true);

  static bool get biliSendCommAntifraud =>
      Platform.isAndroid &&
      _setting.get(SettingBoxKey.biliSendCommAntifraud, defaultValue: false);

  static bool get enableCreateDynAntifraud =>
      _setting.get(SettingBoxKey.enableCreateDynAntifraud, defaultValue: true);

  static bool get coinWithLike =>
      _setting.get(SettingBoxKey.coinWithLike, defaultValue: false);

  static bool get isPureBlackTheme =>
      _setting.get(SettingBoxKey.isPureBlackTheme, defaultValue: false);

  static bool get antiGoodsDyn =>
      _setting.get(SettingBoxKey.antiGoodsDyn, defaultValue: false);

  static bool get antiGoodsReply =>
      _setting.get(SettingBoxKey.antiGoodsReply, defaultValue: false);

  static bool get expandDynLivePanel =>
      _setting.get(SettingBoxKey.expandDynLivePanel, defaultValue: false);

  static bool get slideDismissReplyPage => _setting.get(
    SettingBoxKey.slideDismissReplyPage,
    defaultValue: Platform.isIOS,
  );

  static bool get showFSActionItem =>
      _setting.get(SettingBoxKey.showFSActionItem, defaultValue: true);

  static bool get enableShrinkVideoSize =>
      _setting.get(SettingBoxKey.enableShrinkVideoSize, defaultValue: true);

  static bool get showDynActionBar =>
      _setting.get(SettingBoxKey.showDynActionBar, defaultValue: true);

  static bool get darkVideoPage =>
      _setting.get(SettingBoxKey.darkVideoPage, defaultValue: false);

  // 三列：左亮度（桌面音量）、中全屏、右音量
  static int get slideVertical => _setting.get(
    SettingBoxKey.slideVertical,
    defaultValue: PlatformUtils.isDesktop ? 0x28B : 0x287,
  );

  static bool get enableScrollVolume =>
      _setting.get(SettingBoxKey.enableScrollVolume, defaultValue: true);

  static bool get showBottomVolume => _setting.get(
    SettingBoxKey.showBottomVolume,
    defaultValue: PlatformUtils.isDesktop,
  );

  static bool get showHomeRefreshBtn => _setting.get(
    SettingBoxKey.showHomeRefreshBtn,
    defaultValue: PlatformUtils.isDesktop,
  );

  // 四个象限都是进度，分界线在一半
  static int get slideHorizontal =>
      _setting.get(SettingBoxKey.slideHorizontal, defaultValue: 0x155);

  static int get retryCount =>
      _setting.get(SettingBoxKey.retryCount, defaultValue: 2);

  static int get retryDelay =>
      _setting.get(SettingBoxKey.retryDelay, defaultValue: 500);

  static int get liveQuality => _setting.get(
    SettingBoxKey.liveQuality,
    defaultValue: LiveQuality.origin.code,
  );

  static int get liveQualityCellular => _setting.get(
    SettingBoxKey.liveQualityCellular,
    defaultValue: LiveQuality.smooth.code,
  );

  static FontWeight get appFontWeight {
    final int? val = _setting.get(SettingBoxKey.appFontWeight);
    return val == null ? .normal : .values[val];
  }

  static bool get enableDragSubtitle =>
      _setting.get(SettingBoxKey.enableDragSubtitle, defaultValue: false);

  static int get fastForBackwardDuration =>
      _setting.get(SettingBoxKey.fastForBackwardDuration, defaultValue: 10);

  static bool get recordSearchHistory =>
      _setting.get(SettingBoxKey.recordSearchHistory, defaultValue: true);

  static String get webdavUri =>
      _setting.get(SettingBoxKey.webdavUri, defaultValue: '');

  static String get webdavUsername =>
      _setting.get(SettingBoxKey.webdavUsername, defaultValue: '');

  static String get webdavPassword =>
      _setting.get(SettingBoxKey.webdavPassword, defaultValue: '');

  static String get webdavDirectory =>
      _setting.get(SettingBoxKey.webdavDirectory, defaultValue: '/');

  static bool get showPgcTimeline =>
      _setting.get(SettingBoxKey.showPgcTimeline, defaultValue: true);

  static num get maxCacheSize =>
      _setting.get(SettingBoxKey.maxCacheSize) ?? 1 << 29;

  static bool get optTabletNav =>
      _setting.get(SettingBoxKey.optTabletNav, defaultValue: true);

  static bool get horizontalScreen {
    bool? horizontalScreen = _setting.get(SettingBoxKey.horizontalScreen);
    if (horizontalScreen == null) {
      final isTablet = DeviceUtils.isTablet;
      _setting.put(SettingBoxKey.horizontalScreen, isTablet);
      return isTablet;
    }
    return horizontalScreen;
  }

  static String get banWordForDyn =>
      _setting.get(SettingBoxKey.banWordForDyn, defaultValue: '');

  static bool get enableLog =>
      _setting.get(SettingBoxKey.enableLog, defaultValue: true);

  static bool get disableAudioCDN =>
      _setting.get(SettingBoxKey.disableAudioCDN, defaultValue: false);

  static int get minDurationForRcmd =>
      _setting.get(SettingBoxKey.minDurationForRcmd, defaultValue: 0);

  static int get minPlayForRcmd =>
      _setting.get(SettingBoxKey.minPlayForRcmd, defaultValue: 0);

  static int get minLikeRatioForRecommend =>
      _setting.get(SettingBoxKey.minLikeRatioForRecommend, defaultValue: 0);

  static bool get exemptFilterForFollowed =>
      _setting.get(SettingBoxKey.exemptFilterForFollowed, defaultValue: true);

  static RcmdFilterScope get rcmdFilterScope =>
      RcmdFilterScope.values[_setting.get(
        SettingBoxKey.rcmdFilterScope,
        defaultValue: RcmdFilterScope.all.index,
      )];

  static bool get enableBackgroundPlay =>
      _setting.get(SettingBoxKey.enableBackgroundPlay, defaultValue: true);

  static bool get disableLikeMsg =>
      _setting.get(SettingBoxKey.disableLikeMsg, defaultValue: false);

  static bool get enableWordRe =>
      _setting.get(SettingBoxKey.enableWordRe, defaultValue: true);

  static bool get autoExitFullscreen =>
      _setting.get(SettingBoxKey.enableAutoExit, defaultValue: true);

  static bool get autoPlayEnable =>
      _setting.get(SettingBoxKey.autoPlayEnable, defaultValue: false);

  static bool get replyNoAutoPlay =>
      _setting.get(SettingBoxKey.replyNoAutoPlay, defaultValue: true);

  static bool get enableInAppPip => _setting.get(
    SettingBoxKey.enableInAppPip,
    defaultValue: PlatformUtils.isDesktop,);

  static bool get pipNoDanmaku =>
      _setting.get(SettingBoxKey.pipNoDanmaku, defaultValue: true);

  /// 从左到右的分栏：I 简介、V 视频、R 评论、S 简介和评论合并
  static String get videoColumns =>
      _setting.get(SettingBoxKey.videoColumns, defaultValue: 'IVR');

  /// 三栏时简介占两侧总宽的比例，剩下的给评论；默认黄金分割
  static double get videoIntroRatio =>
      _setting.get(SettingBoxKey.videoIntroRatio, defaultValue: 0.382);

  static bool get videoSideTint =>
      _setting.get(SettingBoxKey.videoSideTint, defaultValue: true);

  static bool get enableVerticalExpand =>
      _setting.get(SettingBoxKey.enableVerticalExpand, defaultValue: false);

  static double get defaultTextScale =>
      _setting.get(SettingBoxKey.defaultTextScale, defaultValue: 1.0);

  static double get uiScale =>
      _setting.get(SettingBoxKey.uiScale, defaultValue: 1.0);

  static bool get dynamicsWaterfallFlow => _setting.get(
    SettingBoxKey.dynamicsWaterfallFlow,
    defaultValue: horizontalScreen,
  );

  static bool get hideTopBar => _setting.get(
    SettingBoxKey.hideTopBar,
    defaultValue: PlatformUtils.isMobile,
  );

  static bool get hideBottomBar => _setting.get(
    SettingBoxKey.hideBottomBar,
    defaultValue: PlatformUtils.isMobile,
  );

  static BarHideType get barHideType =>
      BarHideType.values[_setting.get(
        SettingBoxKey.barHideType,
        defaultValue: BarHideType.sync.index,
      )];

  /// 低两位为 [TimeDisplayMode] 的显示方式，第三位为漢口特別市时间
  static int get timeDisplay => _setting.get(
    SettingBoxKey.timeDisplayMode,
    defaultValue: TimeDisplayMode.readable.index,
  );

  /// 首页/竖向卡片时间显示方式（默认相对时间）
  static TimeDisplayMode get cardTimeDisplay => TimeDisplayMode.values[
    _setting.get(
      SettingBoxKey.cardTimeDisplayMode,
      defaultValue: TimeDisplayMode.relative.index,
    )
  ];

  static bool get enableSearchWord =>
      _setting.get(SettingBoxKey.enableSearchWord, defaultValue: true);

  static bool get useSideBar =>
      _setting.get(SettingBoxKey.useSideBar, defaultValue: false);

  static bool get hideSideBarLabel =>
      _setting.get(SettingBoxKey.hideSideBarLabel, defaultValue: false);

  static bool get dynamicsShowAllFollowedUp => _setting.get(
    SettingBoxKey.dynamicsShowAllFollowedUp,
    defaultValue: false,
  );

  static bool get enableShowDanmaku =>
      _setting.get(SettingBoxKey.enableShowDanmaku, defaultValue: true);

  static bool get enableShowLiveDanmaku =>
      _setting.get(SettingBoxKey.enableShowLiveDanmaku, defaultValue: true);

  static bool get enableQuickFav =>
      _setting.get(SettingBoxKey.enableQuickFav, defaultValue: false);

  static bool get p1080 =>
      _setting.get(SettingBoxKey.p1080, defaultValue: true);

  static int get customColor =>
      _setting.get(SettingBoxKey.customColor, defaultValue: 0);

  static bool get dynamicColor =>
      !Platform.isIOS &&
      _setting.get(SettingBoxKey.dynamicColor, defaultValue: true);

  static bool get enableSystemProxy =>
      _setting.get(SettingBoxKey.enableSystemProxy, defaultValue: false);

  static bool get enableHttp2 =>
      _setting.get(
        SettingBoxKey.enableHttp2,
        defaultValue: !(Platform.isAndroid || Platform.isLinux),
      );

  static ReplySortType get replySortType =>
      ReplySortType.values[_setting.get(
        SettingBoxKey.replySortType,
        defaultValue: ReplySortType.hot.index,
      )];

  static ReplySortType get reply2SortType =>
      ReplySortType.values[_setting.get(
        SettingBoxKey.reply2SortType,
        defaultValue: ReplySortType.time.index,
      )];

  static DynamicBadgeMode get dynamicBadgeMode =>
      DynamicBadgeMode.values[_setting.get(
        SettingBoxKey.dynamicBadgeMode,
        defaultValue: DynamicBadgeMode.point.index,
      )];

  static bool get enableMYBar =>
      _setting.get(SettingBoxKey.enableMYBar, defaultValue: true);

  static Transition get pageTransition =>
      Transition.values[_setting.get(
        SettingBoxKey.pageTransition,
        defaultValue: Transition.native.index,
      )];

  static bool get enableQuickDouble =>
      _setting.get(SettingBoxKey.enableQuickDouble, defaultValue: false);

  /// 位 0：向上，位 1：向下，3 为双向
  static int get fullScreenEnterDirection =>
      _setting.get(SettingBoxKey.fullScreenEnterDirection, defaultValue: 1);

  static int get fullScreenExitDirection =>
      _setting.get(SettingBoxKey.fullScreenExitDirection, defaultValue: 2);

  static bool get autoPiP =>
      _setting.get(SettingBoxKey.autoPiP, defaultValue: false);

  static bool get enableSponsorBlock =>
      _setting.get(SettingBoxKey.enableSponsorBlock, defaultValue: true);

  static bool get enableHA =>
      _setting.get(SettingBoxKey.enableHA, defaultValue: true);

  static bool get androidDirectSurface =>
      _setting.get(SettingBoxKey.androidDirectSurface, defaultValue: false);

  static bool get androidMatchFrameRate =>
      _setting.get(SettingBoxKey.androidMatchFrameRate, defaultValue: false);

  static bool get winDirectYuv =>
      _setting.get(SettingBoxKey.winDirectYuv, defaultValue: false);

  static bool get winDirectSubs =>
      _setting.get(SettingBoxKey.winDirectSubs, defaultValue: false);

  static bool get winDirectOutput =>
      _setting.get(SettingBoxKey.winDirectOutput, defaultValue: true);

  /// mpv GPU 着色器档位：0=标准（默认），1=快速（硬件双线性无抖动），2=极限单趟（gpu-dumb-mode）
  static int get gpuShaderMode => _setting.get(
    SettingBoxKey.gpuShaderMode,
    defaultValue: Platform.isWindows ? 1 : 0,
  );

  /// 高倍速主动跳帧阈值（倍速）；0 表示关闭
  static double get highSpeedSkipFrameSpeed => _setting.get(
    SettingBoxKey.highSpeedSkipFrameSpeed,
    defaultValue: 0.0,
  );

  /// 高倍速跳帧策略（mpv --vd-lavc-skipframe）：nonref / bidir / nonkey
  static String get highSpeedSkipFrameMode => _setting.get(
    SettingBoxKey.highSpeedSkipFrameMode,
    defaultValue: 'nonref',
  );

  static bool get showAudioMiniPlayer =>
      _setting.get(SettingBoxKey.showAudioMiniPlayer, defaultValue: true);
  /// 视频播放条模式：0=关闭，1=书签（退出释放），2=小窗（返回暂停，保缓存），3=小窗（保持原态，保缓存）
  /// 兼容旧版布尔值：false -> 0，true -> 1
  static int get videoMiniPlayerMode => switch (_setting.get(
    SettingBoxKey.showVideoMiniPlayer,
    defaultValue: 1,
  )) {
    final int v => v.clamp(0, 3),
    true => 1,
    _ => 0,
  };

  static bool get showVideoMiniPlayer => videoMiniPlayerMode > 0;

  static Set<int> get danmakuBlockType => Set<int>.from(
    _setting.get(SettingBoxKey.danmakuBlockType, defaultValue: const <int>{}),
  );

  static int get danmakuWeight =>
      _setting.get(SettingBoxKey.danmakuWeight, defaultValue: 0);

  static double get danmakuShowArea =>
      _setting.get(SettingBoxKey.danmakuShowArea, defaultValue: 0.5);

  static double get danmakuOpacity =>
      _setting.get(SettingBoxKey.danmakuOpacity, defaultValue: 1.0);

  static double get danmakuFontScale => _setting.get(
    SettingBoxKey.danmakuFontScale,
    defaultValue: PlatformUtils.isMobile ? 1.0 : 1.4,
  );

  static double get danmakuDuration =>
      _setting.get(SettingBoxKey.danmakuDuration, defaultValue: 7.0);

  static double get danmakuStaticDuration =>
      _setting.get(SettingBoxKey.danmakuStaticDuration, defaultValue: 4.0);

  static double get danmakuStrokeWidth => _setting.get(
    SettingBoxKey.danmakuStrokeWidth,
    defaultValue: PlatformUtils.isMobile ? 1.5 : 2.5,
  );

  static int get danmakuFontWeight => _setting.get(
    SettingBoxKey.danmakuFontWeight,
    defaultValue: PlatformUtils.isMobile ? 5 : 6,
  );

  static int get danmakuMaxFps =>
      _setting.get(SettingBoxKey.danmakuMaxFps, defaultValue: 0);

  static bool get enableLongShowControl =>
      _setting.get(SettingBoxKey.enableLongShowControl, defaultValue: false);

  static double get bufferSize =>
      _setting.get(SettingBoxKey.bufferSize, defaultValue: 504.0);

  static double get bufferSec =>
      _setting.get(SettingBoxKey.bufferSec, defaultValue: 1008.0);

  static double get bufferHysteresisSec =>
      _setting.get(SettingBoxKey.bufferHysteresisSec, defaultValue: 54.0);

  // 真蜂窝专用：即使蜂窝被质量策略判为“等效宽带”，仍使用这里的
  // 缓冲参数，以免高质量蜂窝因为大缓存额外消耗流量。
  static double get bufferSizeCellular =>
      _setting.get(SettingBoxKey.bufferSizeCellular, defaultValue: 4.0);

  static double get bufferSecCellular =>
      _setting.get(SettingBoxKey.bufferSecCellular, defaultValue: 16.0);

  static bool get bufferWeakSync =>
      _setting.get(SettingBoxKey.bufferWeakSync, defaultValue: false);

  static double get bufferSizeWeak => bufferWeakSync
      ? bufferSize
      : _setting.get(SettingBoxKey.bufferSizeWeak, defaultValue: 211.0);

  static double get bufferSecWeak => bufferWeakSync
      ? bufferSec
      : _setting.get(SettingBoxKey.bufferSecWeak, defaultValue: 985.0);

  /// 直播流前向缓冲区大小（MB），0 表示跟随 [bufferSize] 的两倍
  static double get liveBufferSize =>
      _setting.get(SettingBoxKey.liveBufferSize, defaultValue: 0.0);

  /// 直播流缓冲时长上限（s），0 表示不限制
  static double get liveBufferSec =>
      _setting.get(SettingBoxKey.liveBufferSec, defaultValue: 0.0);

  // bufferProfile: 0=宽带，1=非蜂窝弱网，2=真蜂窝。
  // 缓冲时长固定为墙钟秒，不随播放倍速变化。
  static Map<String, String> initBuffer([int bufferProfile = 0]) {
    final (sizeMiB, secs) = switch (bufferProfile) {
      2 => (bufferSizeCellular, bufferSecCellular),
      1 => (bufferSizeWeak, bufferSecWeak),
      _ => (bufferSize, bufferSec),
    };
    final bufSiz = (sizeMiB * 0x100000).round().toString();
    final half = secs * 0.5;
    final hyst = bufferHysteresisSec;
    return {
      'cache': 'yes',
      'cache-secs': '$secs',
      'demuxer-hysteresis-secs': '${hyst < half ? hyst : half}',
      'demuxer-max-bytes': bufSiz,
      'demuxer-max-back-bytes': bufSiz,
    };
  }

  static Map<String, String> initLiveBuffer([int bufferProfile = 0]) {
    final sizeMiB = switch (bufferProfile) {
      2 => bufferSizeCellular,
      1 => bufferSizeWeak,
      _ => bufferSize,
    };
    final liveBufMb = liveBufferSize;
    final buffer = {
      'cache': 'yes',
      'demuxer-max-bytes': ((liveBufMb > 0 ? liveBufMb : sizeMiB * 2) * 0x100000)
          .round()
          .toString(),
      'demuxer-max-back-bytes': '0',
    };
    final sec = Pref.liveBufferSec;
    if (sec > 0) {
      buffer['cache-secs'] = sec.toStringAsFixed(3);
      buffer['demuxer-hysteresis-secs'] = '0';
    }
    return buffer;
  }

  static String get audioOutput => _setting.get(
    SettingBoxKey.audioOutput,
    defaultValue: 'opensles,aaudio,audiotrack',
  );

  static bool get enableAi =>
      _setting.get(SettingBoxKey.enableAi, defaultValue: true);

  static bool get enableOnlineTotal =>
      _setting.get(SettingBoxKey.enableOnlineTotal, defaultValue: true);

  // 旧版只有开关（enableAutoEnter），没设过新键时按它推出来
  static AutoFullscreenMode get autoFullscreenMode =>
      AutoFullscreenMode.values[_setting.get(
        SettingBoxKey.autoFullscreenMode,
        defaultValue:
            _setting.get(SettingBoxKey.enableAutoEnter, defaultValue: false)
            ? AutoFullscreenMode.always.index
            : AutoFullscreenMode.off.index,
      )];

  static AutoFullscreenMode get relatedAutoFullscreenMode =>
      AutoFullscreenMode.values[_setting.get(
        SettingBoxKey.relatedAutoFullscreenMode,
        defaultValue: AutoFullscreenMode.off.index,
      )];

  static bool get relatedBackRestore =>
      _setting.get(SettingBoxKey.relatedBackRestore, defaultValue: true);

  static bool get enableAutoLongPressSpeed =>
      _setting.get(SettingBoxKey.enableAutoLongPressSpeed, defaultValue: true);

  static double get longPressSpeedFactor =>
      _setting.get(SettingBoxKey.longPressSpeedFactor, defaultValue: 2.0);

  static bool get enableLongPressSlideSpeed => _setting.get(
    SettingBoxKey.enableLongPressSlideSpeed,
    defaultValue: true,
  );

  static bool get longPressSlideKeep =>
      _setting.get(SettingBoxKey.longPressSlideKeep, defaultValue: false);

  // 倍速面板：半屏、全屏、电脑各占 4 位，位 0 常规、位 1 矩阵、位 2 滑杆、位 3 滑杆在上。
  // 矩阵与滑杆都勾时，勾常规合成一个面板，不勾为两个面板；位 3 取自勾选先后，后勾的在下。
  // 默认半屏只有矩阵（2），全屏两个面板滑杆在上（14），电脑一个面板矩阵在上（7）
  static int get speedPanelLayout =>
      _setting.get(SettingBoxKey.speedPanelLayout, defaultValue: 2018);

  // 设置页还没算过时按倍速列表现算：竖屏向下取整、横屏向上取整的近正方形
  static int get speedGridCols =>
      _setting.get(SettingBoxKey.speedGridCols) ??
      sqrt(speedList.length).toInt();

  static int get speedGridColsLandscape =>
      _setting.get(SettingBoxKey.speedGridColsLandscape) ??
      sqrt(speedList.length - 1).toInt() + 1;

  static bool get speedGridManual =>
      _setting.get(SettingBoxKey.speedGridManual, defaultValue: false);

  // 矩阵宽度和行高，设置页算好；默认倍速列表两个方向都不到 6 列，宽 280
  static double get speedGridWidth =>
      _setting.get(SettingBoxKey.speedGridWidth, defaultValue: 280.0);

  static double get speedGridWidthLandscape =>
      _setting.get(SettingBoxKey.speedGridWidthLandscape, defaultValue: 280.0);

  static double get speedGridRowHeight =>
      _setting.get(SettingBoxKey.speedGridRowHeight, defaultValue: 36.0);

  static double get speedGridRowHeightLandscape => _setting.get(
    SettingBoxKey.speedGridRowHeightLandscape,
    defaultValue: 36.0,
  );

  // 以下倍速均为百分位整数
  static int get speedSliderMin =>
      _setting.get(SettingBoxKey.speedSliderMin, defaultValue: 100);

  static int get speedSliderMax =>
      _setting.get(SettingBoxKey.speedSliderMax, defaultValue: 400);

  static int get speedSliderStep =>
      _setting.get(SettingBoxKey.speedSliderStep, defaultValue: 10);

  static int get speedSliderDivisions =>
      _setting.get(SettingBoxKey.speedSliderDivisions, defaultValue: 30);

  // 滑杆模式面板宽度，设置页按范围算好
  static double get speedSliderWidth =>
      _setting.get(SettingBoxKey.speedSliderWidth, defaultValue: 280.0);

  static int get speedStep =>
      _setting.get(SettingBoxKey.speedStep, defaultValue: 10);

  // 倍速手势挡位：H 横滑、V 竖滑；硬挡 0 表示不设，软挡加长单位是逻辑像素
  static int get speedSlideHardH =>
      _setting.get(SettingBoxKey.speedSlideHardH, defaultValue: 0);

  static List<int> get speedSlideSoftH => List<int>.from(
    _setting.get(SettingBoxKey.speedSlideSoftH, defaultValue: const <int>[]),
  );

  static int get speedSlideHoldH =>
      _setting.get(SettingBoxKey.speedSlideHoldH, defaultValue: 40);

  static int get speedSlideHardV =>
      _setting.get(SettingBoxKey.speedSlideHardV, defaultValue: 100);

  static List<int> get speedSlideSoftV => List<int>.from(
    _setting.get(SettingBoxKey.speedSlideSoftV, defaultValue: const <int>[]),
  );

  static int get speedSlideHoldV =>
      _setting.get(SettingBoxKey.speedSlideHoldV, defaultValue: 40);

  static bool get wheelSpeed =>
      _setting.get(SettingBoxKey.wheelSpeed, defaultValue: false);

  static bool get arrowKeySpeed =>
      _setting.get(SettingBoxKey.arrowKeySpeed, defaultValue: false);

  static double get playSpeedDefault =>
      _video.get(VideoBoxKey.playSpeedDefault, defaultValue: 1.0);

  static double get longPressSpeedDefault =>
      _video.get(VideoBoxKey.longPressSpeedDefault, defaultValue: 3.0);

  static bool get defaultShowComment =>
      _setting.get(SettingBoxKey.defaultShowComment, defaultValue: false);

  static bool get replyStreamInfo =>
      _setting.get(SettingBoxKey.replyStreamInfo, defaultValue: false);

  static bool get enableTrending =>
      _setting.get(SettingBoxKey.enableHotKey, defaultValue: true);

  static bool get enableSearchRcmd =>
      _setting.get(SettingBoxKey.enableSearchRcmd, defaultValue: true);

  static bool get enableSaveLastData =>
      _setting.get(SettingBoxKey.enableSaveLastData, defaultValue: true);

  static double get defaultToastOp =>
      _setting.get(SettingBoxKey.defaultToastOp, defaultValue: 1.0);

  static PlayRepeat get playRepeat =>
      PlayRepeat.values[_video.get(
        VideoBoxKey.playRepeat,
        defaultValue: PlayRepeat.pause.index,
      )];

  static int get cacheVideoFit =>
      _video.get(VideoBoxKey.cacheVideoFit, defaultValue: 1);

  static bool get continuePlayInBackground =>
      _setting.get(SettingBoxKey.continuePlayInBackground, defaultValue: false);

  // 后台播放与声音：都在事件发生时现读，改了立即生效
  static bool get lockPlayVideo =>
      _setting.get(SettingBoxKey.lockPlayVideo, defaultValue: true);

  static bool get listenContinueOnExit =>
      _setting.get(SettingBoxKey.listenContinueOnExit, defaultValue: true);

  static bool get audioBackgroundPlay =>
      _setting.get(SettingBoxKey.audioBackgroundPlay, defaultValue: true);

  static bool get audioLockPlay =>
      _setting.get(SettingBoxKey.audioLockPlay, defaultValue: true);

  static bool get audioContinueOnLeave =>
      _setting.get(SettingBoxKey.audioContinueOnLeave, defaultValue: true);

  static bool get focusTakeover =>
      _setting.get(SettingBoxKey.focusTakeover, defaultValue: true);

  static FocusReaction get focusOnDuck => FocusReaction.values[_setting.get(
    SettingBoxKey.focusOnDuck,
    defaultValue: FocusReaction.duck.index,
  )];

  static FocusReaction get focusOnLoss => FocusReaction.values[_setting.get(
    SettingBoxKey.focusOnLoss,
    defaultValue: FocusReaction.pause.index,
  )];

  static int get duckPercent =>
      _setting.get(SettingBoxKey.duckPercent, defaultValue: 50);

  static bool get pauseOnNoisy =>
      _setting.get(SettingBoxKey.pauseOnNoisy, defaultValue: true);

  static bool get directExitOnBack =>
      _setting.get(SettingBoxKey.directExitOnBack, defaultValue: false);

  static bool get historyPause =>
      _localCache.get(LocalCacheKey.historyPause, defaultValue: false);

  static int? get quickFavId => _setting.get(SettingBoxKey.quickFavId);

  static bool get tempPlayerConf =>
      _setting.get(SettingBoxKey.tempPlayerConf, defaultValue: true);

  static Color? get reduceLuxColor {
    final int? color = _setting.get(SettingBoxKey.reduceLuxColor);
    if (color != null && color != 0xFFFFFFFF) {
      return Color(color);
    }
    return null;
  }

  static bool get showFsScreenshotBtn =>
      _setting.get(SettingBoxKey.showFsScreenshotBtn, defaultValue: true);

  static bool get showFsLockBtn =>
      _setting.get(SettingBoxKey.showFsLockBtn, defaultValue: true);

  // 播放器顶栏按钮，屏幕窄时用户自己关掉不用的
  static bool get headerBtnHome =>
      _setting.get(SettingBoxKey.headerBtnHome, defaultValue: true);
  static bool get headerBtnMiniWindow =>
      _setting.get(SettingBoxKey.headerBtnMiniWindow, defaultValue: true);
  static bool get headerBtnListen =>
      _setting.get(SettingBoxKey.headerBtnListen, defaultValue: true);
  static bool get headerBtnCast =>
      _setting.get(SettingBoxKey.headerBtnCast, defaultValue: true);
  static bool get headerBtnDownload =>
      _setting.get(SettingBoxKey.headerBtnDownload, defaultValue: false);
  static bool get headerBtnSponsor =>
      _setting.get(SettingBoxKey.headerBtnSponsor, defaultValue: true);
  static bool get headerBtnDmSettings =>
      _setting.get(SettingBoxKey.headerBtnDmSettings, defaultValue: true);
  static bool get headerBtnPip =>
      _setting.get(SettingBoxKey.headerBtnPip, defaultValue: true);

  static bool get silentDownImg =>
      _setting.get(SettingBoxKey.silentDownImg, defaultValue: false);

  static String get buvid {
    String? value = _setting.get(SettingBoxKey.buvid);
    if (value != null) return value;

    value = _localCache.get(SettingBoxKey.buvid);
    if (value != null) {
      _setting.put(SettingBoxKey.buvid, value);
      _localCache.delete(SettingBoxKey.buvid);
    } else {
      value = LoginUtils.generateBuvid();
      LoginUtils.freshBuvid = true;
      GStorage.setting.put(SettingBoxKey.buvid, value);
    }

    return value;
  }

  static bool get showMemberShop =>
      _setting.get(SettingBoxKey.showMemberShop, defaultValue: true);

  static SuperChatType get superChatType =>
      SuperChatType.values[_setting.get(
        SettingBoxKey.superChatType,
        defaultValue: SuperChatType.valid.index,
      )];

  static double get fullScreenSCWidth => _setting.get(
    SettingBoxKey.fullScreenSCWidth,
    defaultValue: kFullScreenSCWidth,
  );

  static bool get enableFullScreenSC =>
      _setting.get(SettingBoxKey.enableFullScreenSC, defaultValue: true);

  static double get fullScreenSCOpacity =>
      _setting.get(SettingBoxKey.fullScreenSCOpacity, defaultValue: 1.0);

  static double get fullScreenSCScale =>
      _setting.get(SettingBoxKey.fullScreenSCScale, defaultValue: 1.0);

  static int get exitBehavior =>
      _setting.get(SettingBoxKey.exitBehavior, defaultValue: 0);

  static Size get windowSize {
    final List<double>? size = (_setting.get(SettingBoxKey.windowSize) as List?)
        ?.fromCast<double>();
    return size == null ? const Size(1180.0, 720.0) : Size(size[0], size[1]);
  }

  static List<double>? get windowPosition =>
      (_setting.get(SettingBoxKey.windowPosition) as List?)?.fromCast<double>();

  static bool get isWindowMaximized =>
      _setting.get(SettingBoxKey.isWindowMaximized, defaultValue: false);

  static bool get keyboardControl =>
      _setting.get(SettingBoxKey.keyboardControl, defaultValue: true);

  static bool get playerConfirmFullscreen =>
      _setting.get(SettingBoxKey.playerConfirmFullscreen, defaultValue: false);

  static bool get pauseOnMinimize =>
      _setting.get(SettingBoxKey.pauseOnMinimize, defaultValue: false);

  /// 桌面端最小化时自动开启画中画：0 关闭 / 1 始终置顶 / 2 普通悬浮
  static int get minimizePipMode =>
      _setting.get(SettingBoxKey.minimizePipMode, defaultValue: 0);

  static bool get enableWindowsSmtc =>
      _setting.get(SettingBoxKey.enableWindowsSmtc, defaultValue: true);

  static bool get showWindowTitleBar =>
      _setting.get(SettingBoxKey.showWindowTitleBar, defaultValue: true);


  /// 一键三连方案：0 默认(Web) / 1 改进(App) / 2 回退(Web失败自动切App)
  static int get tripleMode =>
      _setting.get(SettingBoxKey.tripleMode, defaultValue: 2);

  static SkipType get pgcSkipType =>
      SkipType.values[_setting.get(SettingBoxKey.pgcSkipType) ??
          SkipType.skipOnce.index];

  static PlayRepeat get audioPlayMode =>
      PlayRepeat.values[_setting.get(SettingBoxKey.audioPlayMode) ??
          PlayRepeat.listOrder.index];

  static bool get enablePlayAll =>
      _setting.get(SettingBoxKey.enablePlayAll, defaultValue: true);

  static bool get enableTapDm =>
      _setting.get(SettingBoxKey.enableTapDm, defaultValue: true);

  static bool get showTrayIcon =>
      _setting.get(SettingBoxKey.showTrayIcon, defaultValue: true);

  static bool get setSystemBrightness =>
      _setting.get(SettingBoxKey.setSystemBrightness, defaultValue: false);

  static String? get downloadPath => _setting.get(SettingBoxKey.downloadPath);

  static String? get imageSavePath => _setting.get(SettingBoxKey.imageSavePath);

  static String? get liveCdnUrl => _setting.get(SettingBoxKey.liveCdnUrl);

  static bool get showBatteryLevel => _setting.get(
    SettingBoxKey.showBatteryLevel,
    defaultValue: PlatformUtils.isMobile,
  );

  static FollowOrderType get followOrderType =>
      FollowOrderType.values[_setting.get(
        SettingBoxKey.followOrderType,
        defaultValue: FollowOrderType.def.index,
      )];

  static bool get enableImgMenu =>
      _setting.get(SettingBoxKey.enableImgMenu, defaultValue: false);

  static bool get showDynDispute =>
      _setting.get(SettingBoxKey.showDynDispute, defaultValue: true);

  static double get touchSlopH => _setting.get(
    SettingBoxKey.touchSlopH,
    defaultValue: deviceTouchSlop + 6.0,
  );

  static bool get saveReply =>
      _setting.get(SettingBoxKey.saveReply, defaultValue: true);

  static bool get floatingNavBar =>
      _setting.get(SettingBoxKey.floatingNavBar, defaultValue: false);

  static bool get removeSafeAreaPortrait =>
      _setting.get(SettingBoxKey.removeSafeAreaPortrait, defaultValue: false);

  static bool get removeSafeAreaLandscape =>
      _setting.get(SettingBoxKey.removeSafeAreaLandscape, defaultValue: false);

  static int get angleDegrees =>
      _setting.get(SettingBoxKey.angleDegrees, defaultValue: 30);

  static double get playerVolume => // mobile
      _setting.get(SettingBoxKey.playerVolume, defaultValue: 100.0);

  static double get maxVolume => // desktop
      _setting.get(SettingBoxKey.maxVolume, defaultValue: 1.0);

  static double get desktopVolume => // desktop
      _setting.get(SettingBoxKey.desktopVolume, defaultValue: 1.0);

  // 只在 vivo 上读；默认按上游的判断，Android 16 起才开
  static bool get vivoFixedVolume => _setting.get(
    SettingBoxKey.vivoFixedVolume,
    defaultValue: DeviceUtils.sdkInt > 35,
  );

  static int get audioLogKeepCycles =>
      _setting.get(SettingBoxKey.audioLogKeepCycles, defaultValue: 3);

  static bool get restorePlaybackBarOnLaunch =>
      _setting.get(SettingBoxKey.restorePlaybackBarOnLaunch, defaultValue: false);

  static List? get liveStream => _setting.get(SettingBoxKey.liveStream);

  static bool get enableDocProvider =>
      _setting.get(SettingBoxKey.enableDocProvider, defaultValue: false);

  static bool get enableEmoteTooltip =>
      _setting.get(SettingBoxKey.enableEmoteTooltip, defaultValue: false);

  static Set<MineTabType> get mineTabs =>
      (_setting.get(SettingBoxKey.mineTabs) as List?)
          ?.map<MineTabType>((index) => .values[index])
          .toSet() ??
      MineTabType.kDefault;

  static List<MineButtonType> get mineButtons =>
      (_setting.get(SettingBoxKey.mineButtons) as List?)
          ?.map<MineButtonType>((index) => .values[index])
          .toList() ??
      MineButtonType.kDefault;

  static bool get hideSettingGateway =>
      _setting.get(SettingBoxKey.hideSettingGateway, defaultValue: true);

  static bool get blockAtOnlyReply =>
      _setting.get(SettingBoxKey.blockAtOnlyReply, defaultValue: false);

  static int? get blockReplyAtCount =>
      _setting.get(SettingBoxKey.blockReplyAtCount);

  static bool get filterIntro =>
      _setting.get(SettingBoxKey.filterIntro, defaultValue: false);

  static int get foldDepth =>
      _setting.get(SettingBoxKey.foldDepth, defaultValue: 0);

  static bool get autoReplyTree =>
      _setting.get(SettingBoxKey.autoReplyTree, defaultValue: false);

  static int get autoReplyTreeMin =>
      _setting.get(SettingBoxKey.autoReplyTreeMin, defaultValue: 10);

  static int get autoReplyTreeMax =>
      _setting.get(SettingBoxKey.autoReplyTreeMax, defaultValue: 40);

  static bool get avoidCrossIspIpv6Enable =>
      _setting.get(SettingBoxKey.avoidCrossIspIpv6Enable, defaultValue: true);

  static int get avoidCrossIspIpv6Mode =>
      _setting.get(SettingBoxKey.avoidCrossIspIpv6Mode, defaultValue: 0);

  static int get avoidCrossIspIpv6Matrix =>
      _setting.get(SettingBoxKey.avoidCrossIspIpv6Matrix, defaultValue: 0xE2);

  static int get avoidCrossIspIpv6Start =>
      _setting.get(SettingBoxKey.avoidCrossIspIpv6Start, defaultValue: 1020);

  static int get avoidCrossIspIpv6End =>
      _setting.get(SettingBoxKey.avoidCrossIspIpv6End, defaultValue: 1380);

  static bool get avoidCrossIspIpv6Strict =>
      _setting.get(SettingBoxKey.avoidCrossIspIpv6Strict, defaultValue: false);

  static int get avoidCrossIspIpv6ToastMode =>
      _setting.get(SettingBoxKey.avoidCrossIspIpv6ToastMode, defaultValue: 1);

  static int get avoidCrossIspIpv6ProbeSchedule => _setting.get(
    SettingBoxKey.avoidCrossIspIpv6ProbeSchedule,
    defaultValue: 2,
  );

  static bool get nodeGuardBlockPcdnDomain =>
      _setting.get(SettingBoxKey.nodeGuardBlockPcdnDomain, defaultValue: true);

  static bool get nodeGuardBlockNonStdPort =>
      _setting.get(SettingBoxKey.nodeGuardBlockNonStdPort, defaultValue: true);

  static bool get nodeGuardBlockIpHost =>
      _setting.get(SettingBoxKey.nodeGuardBlockIpHost, defaultValue: true);

  static bool get nodeGuardBlockMinorIsp =>
      _setting.get(SettingBoxKey.nodeGuardBlockMinorIsp, defaultValue: false);

  static bool get nodeGuardStaticFollowTime => _setting.get(
    SettingBoxKey.nodeGuardStaticFollowTime,
    defaultValue: false,
  );

  static int get nodeGuardProbeSchedule =>
      _setting.get(SettingBoxKey.nodeGuardProbeSchedule, defaultValue: 2);

  static bool get nodeGuardProbeUseRedirect => _setting.get(
    SettingBoxKey.nodeGuardProbeUseRedirect,
    defaultValue: true,
  );

  static bool get nodeGuardProbeTimeoutBlock => _setting.get(
    SettingBoxKey.nodeGuardProbeTimeoutBlock,
    defaultValue: true,
  );

  static bool get nodeGuardDirectHostCache => _setting.get(
    SettingBoxKey.nodeGuardDirectHostCache,
    defaultValue: false,
  );

  static bool get nodeGuardCacheAudit => _setting.get(
    SettingBoxKey.nodeGuardCacheAudit,
    defaultValue: false,
  );

  static int get nodeGuardToastMode => _setting.get(
    SettingBoxKey.nodeGuardToastMode,
    defaultValue: 2,
  );

  static bool get dolbyForcePassthrough => _setting.get(
    SettingBoxKey.dolbyForcePassthrough,
    defaultValue: true,
  );

  static bool get dolbyExternalGuide => _setting.get(
    SettingBoxKey.dolbyExternalGuide,
    defaultValue: true,
  );

  static bool get shareFooterPromo => _setting.get(
    SettingBoxKey.shareFooterPromo,
    defaultValue: true,
  );
}