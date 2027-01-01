import 'dart:io';

import 'package:PiliBro/models/common/video/base_quality.dart';
import 'package:PiliBro/models/common/video/cdn_type.dart';
import 'package:PiliBro/models/common/video/video_decode_type.dart';
import 'package:PiliBro/pages/setting/models/model.dart';
import 'package:PiliBro/pages/setting/widgets/cdn_speed_setup_dialog.dart';
import 'package:PiliBro/pages/setting/widgets/cross_isp_ipv6_dialog.dart';
import 'package:PiliBro/pages/setting/widgets/ordered_multi_select_dialog.dart';
import 'package:PiliBro/pages/setting/widgets/select_dialog.dart';
import 'package:PiliBro/plugin/pl_player/models/audio_output_type.dart';
import 'package:PiliBro/plugin/pl_player/models/hwdec_type.dart';
import 'package:PiliBro/utils/cross_isp_ipv6.dart';
import 'package:PiliBro/utils/filtering_text.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:PiliBro/utils/video_utils.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:PiliBro/utils/desktop/win_video_host.dart';
import 'package:material_ui/material_ui.dart';

List<SettingsModel> get videoSettings => [
  if (Platform.isAndroid)
    const SwitchModel(
      title: '直通到底',
      subtitle: '硬解选 mediacodec_embed 时，画面走独立图层，不经界面 GPU 合成。重启 APP 生效',
      leading: Icon(Icons.layers_outlined),
      setKey: SettingBoxKey.androidDirectSurface,
      defaultVal: false,
      onChanged: WinVideoHost.enableSurface,
    ),
  if (Platform.isAndroid)
    const SwitchModel(
      title: '屏幕刷新率跟随片源',
      subtitle: '配合“直通到底”使用，屏幕帧率需选“自动”。下一个视频起生效',
      leading: Icon(Icons.speed_outlined),
      setKey: SettingBoxKey.androidMatchFrameRate,
      defaultVal: false,
    ),
  if (Platform.isWindows)
    const SwitchModel(
      title: '直通走 NV12 叠加层',
      subtitle: '画面一路保持 YUV，让显示硬件直接上屏。需开启直通，重启 APP 生效',
      leading: Icon(Icons.layers_outlined),
      setKey: SettingBoxKey.winDirectYuv,
      defaultVal: false,
    ),
  if (Platform.isWindows)
    const SwitchModel(
      title: '直通字幕走硬件叠加',
      subtitle: '字幕和画面一起交给视频处理器，有字幕时也不动 3D。字幕边缘可能偏暗，下一个视频起生效',
      leading: Icon(Icons.subtitles_outlined),
      setKey: SettingBoxKey.winDirectSubs,
      defaultVal: false,
    ),
  if (Platform.isWindows)
    const SwitchModel(
      title: '直通解码',
      subtitle:
          '默认开启。经系统合成通道直出画面、绕过界面纹理拷贝，大幅降低 3D 占用；与下方硬解模式及着色器档位正交，可任意组合。画面异常时请先尝试关闭此开关，下一个视频起生效',
      leading: Icon(Icons.bolt_outlined),
      setKey: SettingBoxKey.winDirectOutput,
      defaultVal: true,
    ),
  NormalModel(
    title: 'GPU 着色器档位',
    leading: const Icon(Icons.tune_outlined),
    getSubtitle: () => switch (Pref.gpuShaderMode) {
      1 => '当前：快速（硬件双线性 + 关抖动，保留 HDR 与超分，Windows 默认）',
      2 => '当前：极限单趟（--gpu-dumb-mode=yes，零中间缓冲最低 3D，禁用超分与色彩后处理）',
      _ => '当前：标准（mpv 默认完整多趟着色器与抖动，完整支持超分）',
    },
    onTap: _showGpuShaderModeDialog,
  ),
  SwitchModel(
    title: '硬件渲染输出（GPU 纹理）',
    subtitle: '默认开启，以低功耗原分辨率输出画面；关闭将退回 CPU 软渲染且直通硬解不可用，仅在画面异常时关闭',
    leading: const Icon(Icons.flash_on_outlined),
    setKey: SettingBoxKey.enableHA,
    defaultVal: Pref.enableHA,
  ),
  SwitchModel(
    title: '免登录1080P',
    subtitle: '免登录观看1080P视频',
    leading: const Icon(Icons.hd_outlined),
    setKey: SettingBoxKey.p1080,
    defaultVal: Pref.p1080,
  ),
  NormalModel(
    title: 'B站定向流量说明',
    subtitle: '若套餐含B站定向流量，则会自动使用。可查阅运营商的流量记录确认。继承自上游，不保证有效。',
    leading: const Icon(Icons.perm_data_setting_outlined),
    getTrailing: (theme) => IgnorePointer(
      child: Transform.scale(
        scale: 0.8,
        alignment: Alignment.centerRight,
        child: Switch(
          value: true,
          onChanged: (_) {},
          thumbIcon: WidgetStateProperty.all(
            const Icon(Icons.lock_outline_rounded),
          ),
        ),
      ),
    ),
  ),
  NormalModel(
    title: 'CDN 设置',
    leading: const Icon(MdiIcons.cloudPlusOutline),
    getSubtitle: () =>
        '依次使用：${Pref.defaultCDNServices.map((item) => item.desc).join(" → ")}',
    onTap: (context, setState) =>
        _showCDNDialog(context, setState, cellular: false),
  ),
  NormalModel(
    title: '蜂窝网络 CDN 设置',
    leading: const Icon(MdiIcons.cloudPlusOutline),
    getSubtitle: () =>
        '依次使用：${Pref.defaultCDNServicesCellular.map((item) => item.desc).join(" → ")}',
    onTap: (context, setState) =>
        _showCDNDialog(context, setState, cellular: true),
  ),
  NormalModel(
    title: '直播 CDN 设置',
    leading: const Icon(MdiIcons.cloudPlusOutline),
    getSubtitle: () => '当前使用：${Pref.liveCdnUrl ?? "默认"}',
    onTap: _showLiveCDNDialog,
  ),
  SwitchModel(
    title: 'CDN 测速',
    leading: const Icon(Icons.speed),
    subtitle: '测速通过模拟加载视频实现，注意流量消耗，结果仅供参考',
    setKey: SettingBoxKey.cdnSpeedTest,
    defaultVal: Pref.cdnSpeedTest,
  ),
  SwitchModel(
    title: '音频不跟随 CDN 设置',
    subtitle: '直接采用备用 URL，可解决部分视频无声',
    leading: const Icon(MdiIcons.musicNotePlus),
    setKey: SettingBoxKey.disableAudioCDN,
    defaultVal: Pref.disableAudioCDN,
    onChanged: (value) => VideoUtils.disableAudioCDN = value,
  ),
  NormalModel(
    title: '拦截 PCDN / 异常节点',
    subtitle: '拦截 MCDN/PCDN 域名、非标准端口、纯 IP 节点及 302 跳转隐藏节点',
    leading: ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Image.asset(
        kGreenPAsset,
        width: 24,
        height: 24,
        cacheWidth: 72,
      ),
    ),
    getTrailing: (theme) => Text(
      CrossIspIpv6.hasPcdnGuardEnabled ? '已开启' : '已关闭',
      style: TextStyle(
        fontSize: 13,
        color: CrossIspIpv6.hasPcdnGuardEnabled
            ? theme.colorScheme.primary
            : theme.colorScheme.outline,
      ),
    ),
    onTap: (context, setState) async {
      await showPcdnGuardDialog();
      setState();
    },
  ),
  NormalModel(
    title: '回避跨网 IPv6',
    subtitle: '按 CDN 顺序逐个拦截跨运营商的 /16，缓解网间结算带来的卡顿',
    leading: Icon(switch (CrossIspIpv6.cachedLocalPrefix) {
      CrossIspIpv6.prefixCu => MdiIcons.numeric6BoxOutline,
      CrossIspIpv6.prefixCm => MdiIcons.numeric6CircleOutline,
      CrossIspIpv6.prefixCt => MdiIcons.numeric6BoxMultipleOutline,
      final p? when p > 0 => MdiIcons.shieldCheckOutline,
      _ => MdiIcons.ipNetworkOutline,
    }),
    getTrailing: (theme) => Text(
      CrossIspIpv6.enabled ? '已开启' : '已关闭',
      style: TextStyle(
        fontSize: 13,
        color: CrossIspIpv6.enabled
            ? theme.colorScheme.primary
            : theme.colorScheme.outline,
      ),
    ),
    onTap: (context, setState) async {
      await showCrossIspIpv6Dialog();
      setState();
    },
  ),
  NormalModel(
    title: '默认画质',
    leading: const Icon(Icons.video_settings_outlined),
    getSubtitle: () =>
        '当前画质：${VideoQuality.fromCode(Pref.defaultVideoQa).desc}',
    onTap: _showVideoQaDialog,
  ),
  NormalModel(
    title: '蜂窝网络画质',
    leading: const Icon(Icons.video_settings_outlined),
    getSubtitle: () =>
        '当前画质：${VideoQuality.fromCode(Pref.defaultVideoQaCellular).desc}',
    onTap: _showVideoCellularQaDialog,
  ),
  NormalModel(
    title: '默认音质',
    leading: const Icon(Icons.music_video_outlined),
    getSubtitle: () =>
        '当前音质：${AudioQuality.fromCode(Pref.defaultAudioQa).desc}',
    onTap: _showAudioQaDialog,
  ),
  NormalModel(
    title: '蜂窝网络音质',
    leading: const Icon(Icons.music_video_outlined),
    getSubtitle: () =>
        '当前音质：${AudioQuality.fromCode(Pref.defaultAudioQaCellular).desc}',
    onTap: _showAudioCellularQaDialog,
  ),
  NormalModel(
    title: '直播默认画质',
    leading: const Icon(Icons.video_settings_outlined),
    getSubtitle: () => '当前画质：${LiveQuality.fromCode(Pref.liveQuality).desc}',
    onTap: _showLiveQaDialog,
  ),
  NormalModel(
    title: '蜂窝网络直播默认画质',
    leading: const Icon(Icons.video_settings_outlined),
    getSubtitle: () =>
        '当前画质：${LiveQuality.fromCode(Pref.liveQualityCellular).desc}',
    onTap: _showLiveCellularQaDialog,
  ),
  NormalModel(
    title: '首选解码格式',
    leading: const Icon(Icons.movie_creation_outlined),
    getSubtitle: () =>
        '首选解码格式：${(Pref.preferCodecs.map((i) => i.name).join(","))}，请根据设备支持情况与需求调整',
    onTap: _showCodecsDialog,
  ),
  NormalModel(
    title: '蜂窝网络首选解码格式',
    leading: const Icon(Icons.movie_creation_outlined),
    getSubtitle: () =>
        '首选解码格式：${(Pref.preferCodecsCellular.map((i) => i.name).join(","))}，请根据设备支持情况与需求调整',
    onTap: _showCellularCodecsDialog,
  ),
  NormalModel(
    title: 'PC & Android网络状态联动判断',
    subtitle: '按有线或 Wi-Fi 状态联动画质、音质与编码偏好，并可设置网络高峰期',
    leading: const Icon(Icons.lan_outlined),
    onTap: (_, _) => Get.toNamed('/networkPolicy'),
  ),
  NormalModel(
    title: '缓冲大小',
    leading: const Icon(Icons.storage_outlined),
    getSubtitle: () =>
        '当前：${Pref.bufferSize}MiB。点播视频的前向和后向缓冲区大小（此选项即mpv的--demuxer-max-bytes，--demuxer-max-back-bytes）。直播流请设置下方的直播缓冲大小',
    onTap: _showBufferSizeDialog,
  ),
  NormalModel(
    title: '缓冲时长',
    leading: const Icon(Icons.av_timer),
    getSubtitle: () =>
        '当前：${Pref.bufferSec}s。点播视频的实际缓冲为大小与时长二者的最小值（此选项即mpv的--cache-secs）。直播流该选项无效，请设置下方的直播缓冲时长',
    onTap: _showBufferSecDialog,
  ),
  NormalModel(
    title: '缓冲补水间隔',
    leading: const Icon(Icons.hourglass_bottom_outlined),
    getSubtitle: () =>
        '当前：${Pref.bufferHysteresisSec}s。满缓冲后掉够此时长再重新拉取（此选项即mpv的--demuxer-hysteresis-secs），实际不超过当前缓冲时长的一半；填0关闭休眠、随播随补',
    onTap: _showBufferHysteresisSecDialog,
  ),
  NormalModel(
    title: '真蜂窝缓冲大小',
    leading: const Icon(Icons.signal_cellular_alt),
    getSubtitle: () =>
        '当前：${Pref.bufferSizeCellular}MiB。只要实际接入是真蜂窝就使用，与等效宽带/移网判定无关',
    onTap: _showCellularBufferSizeDialog,
  ),
  NormalModel(
    title: '真蜂窝缓冲时长',
    leading: const Icon(Icons.av_timer),
    getSubtitle: () =>
        '当前：${Pref.bufferSecCellular}s。只要实机接入是真蜂窝就使用，与缓冲大小取先达到的一项',
    onTap: _showCellularBufferSecDialog,
  ),
  SwitchModel(
    title: '弱网缓冲区和宽带缓冲区同步',
    subtitle: '默认关闭。开启后弱网直接使用宽带缓冲大小和时长',
    leading: const Icon(Icons.sync_alt),
    setKey: SettingBoxKey.bufferWeakSync,
    defaultVal: Pref.bufferWeakSync,
  ),
  NormalModel(
    title: '弱网缓冲大小',
    leading: const Icon(Icons.network_check),
    getSubtitle: () => Pref.bufferWeakSync
        ? '已与宽带同步：${Pref.bufferSizeWeak}MiB'
        : '当前：${Pref.bufferSizeWeak}MiB。仅非蜂窝网络被判断为弱网/等效移网时使用',
    onTap: _showWeakBufferSizeDialog,
  ),
  NormalModel(
    title: '弱网缓冲时长',
    leading: const Icon(Icons.timer_outlined),
    getSubtitle: () => Pref.bufferWeakSync
        ? '已与宽带同步：${Pref.bufferSecWeak}s'
        : '当前：${Pref.bufferSecWeak}s。仅非蜂窝网络被判断为弱网/等效移网时使用',
    onTap: _showWeakBufferSecDialog,
  ),
  NormalModel(
    title: '直播缓冲大小',
    leading: const Icon(Icons.storage_outlined),
    getSubtitle: () =>
        '当前：${Pref.liveBufferSize > 0 ? '${Pref.liveBufferSize}MiB' : '跟随缓冲大小（${(Pref.bufferSize * 2).toStringAsFixed(0)}MiB）'}。仅对直播流生效，小于等于0时使用缓冲大小的2倍（此选项即mpv的--demuxer-max-bytes）',
    onTap: _showLiveBufferSizeDialog,
  ),
  NormalModel(
    title: '直播缓冲时长',
    leading: const Icon(Icons.av_timer),
    getSubtitle: () =>
        '当前：${Pref.liveBufferSec > 0 ? '${Pref.liveBufferSec}s' : '不限制'}。仅对直播流生效，大于0时可限制直播缓冲时长以降低延迟（此选项即mpv的--cache-secs）',
    onTap: _showLiveBufferSecDialog,
  ),
  NormalModel(
    title: '自动同步',
    leading: const Icon(Icons.sync_rounded),
    getSubtitle: () => Pref.autosync == '0'
        ? '当前：0，不向 mpv 传递 --autosync'
        : '当前：${Pref.autosync}（此项即mpv的--autosync）',
    onTap: _showAutoSyncDialog,
  ),
  NormalModel(
    title: '视频同步',
    leading: const Icon(Icons.view_timeline_outlined),
    getSubtitle: () => '当前：${Pref.videoSync}（此项即mpv的--video-sync）',
    onTap: _showVideoSyncDialog,
  ),
  NormalModel(
    title: '高于此倍速时无声音',
    leading: const Icon(Icons.volume_off_outlined),
    getSubtitle: () => switch (Pref.tempoFilter) {
      null => '当前：8 倍，mpv 默认，不传 --af',
      final af =>
        '当前：${Pref.muteAboveSpeed == 0 ? '不静音' : '${_speedText(Pref.muteAboveSpeed)} 倍'}（--af=$af）',
    },
    onTap: _showMuteAboveSpeedDialog,
  ),
  const SwitchModel(
    title: '倍速用轻量变速算法',
    subtitle: '用 scaletempo 代替 scaletempo2，省 CPU，音质略差。开启后上面的静音倍速不生效',
    leading: Icon(Icons.battery_saver_outlined),
    setKey: SettingBoxKey.lightTempo,
    defaultVal: false,
  ),
  NormalModel(
    title: '强制纯 CPU 软解',
    leading: const Icon(Icons.developer_board_outlined),
    getSubtitle: () => Pref.hardwareDecoding == HwDecType.no.hwdec
        ? '已开启（--hwdec=no），再次点击还原原硬解列表'
        : '已关闭（使用下方硬解模式列表）；开启时会备份原列表并临时改为 no',
    getTrailing: (_) => IgnorePointer(
      child: Switch(
        value: Pref.hardwareDecoding == HwDecType.no.hwdec,
        onChanged: (_) {},
      ),
    ),
    onTap: (_, setState) async {
      final current = Pref.hardwareDecoding;
      if (current == HwDecType.no.hwdec) {
        final backup = GStorage.setting.get(
          SettingBoxKey.hardwareDecodingBackup,
        );
        await GStorage.setting.put(
          SettingBoxKey.hardwareDecoding,
          backup is String && backup.isNotEmpty && backup != HwDecType.no.hwdec
              ? backup
              : HwDecType.kHwdec,
        );
      } else {
        await GStorage.setting.put(
          SettingBoxKey.hardwareDecodingBackup,
          current,
        );
        await GStorage.setting.put(
          SettingBoxKey.hardwareDecoding,
          HwDecType.no.hwdec,
        );
      }
      setState();
    },
  ),
  NormalModel(
    title: '硬解模式',
    leading: const Icon(Icons.memory_outlined),
    getSubtitle: () =>
        '当前：${Pref.hardwareDecoding}（此项即mpv的--hwdec，按顺序尝试；未勾选 no 时全部失败即无法播放）',
    onTap: _showHwDecDialog,
  ),
  if (Platform.isAndroid)
    NormalModel(
      title: '直通解码',
      subtitle: '在使用硬解时，部分手机开启直通性能更高，但部分手机反之。请根据实际情况选择，无论如何都是建议在硬解的条件下使用本开关',
      leading: const Icon(Icons.memory_outlined),
      getTrailing: (_) => IgnorePointer(
        child: Switch(
          value: Pref.hardwareDecoding.contains(HwDecType.mediacodecEmbed.hwdec),
          onChanged: (_) {},
        ),
      ),
      onTap: (_, setState) async {
        if (Pref.hardwareDecoding.contains(HwDecType.mediacodecEmbed.hwdec)) {
          await GStorage.setting.put(
            SettingBoxKey.hardwareDecoding,
            HwDecType.androidDefault,
          );
        } else {
          await GStorage.setting.put(
            SettingBoxKey.hardwareDecoding,
            HwDecType.embedWithFallback,
          );
        }
        setState();
      },
    ),
  if (Platform.isAndroid)
    NormalModel(
      title: '高倍速时提升硬解工作帧率',
      leading: const Icon(Icons.speed_outlined),
      getSubtitle: () => Pref.operatingRateFromSpeed == 0
          ? '当前：关闭，解码器按正常播放的节奏调度'
          : '当前：${Pref.operatingRateFromSpeed} 倍起。把「视频帧率 × 倍速」作为 MediaCodec 的 operating-rate '
                '告诉硬解码器，让它跟上；低于这个倍速不传，照常省电。跨过时重建一次解码器，长按临时倍速不算',
      onTap: _showOperatingRateDialog,
    ),
  SwitchModel(
    title: '画面落后时在解码环节丢帧',
    subtitle:
        'mpv 的 --framedrop=decoder+vo。关：只在显示时丢，每帧仍要解完。'
        '开：画面跟不上时，落后的那几帧连非参考帧都不解，跟上了照常；1 倍时不受影响。'
        '安卓硬解需要打过丢帧补丁的 FFmpeg 才生效。下一个视频起生效',
    leading: const Icon(Icons.fast_forward_outlined),
    setKey: SettingBoxKey.decoderFramedrop,
    defaultVal: Pref.decoderFramedrop,
  ),
  NormalModel(
    title: '高倍速主动跳过非参考帧',
    leading: const Icon(Icons.double_arrow_outlined),
    getSubtitle: () => Pref.highSpeedSkipFrameSpeed <= 0
        ? '当前：关闭（不传 --vd-lavc-skipframe）'
        : '当前：≥ ${_speedText(Pref.highSpeedSkipFrameSpeed)} 倍时启用 '
              '--vd-lavc-skipframe=${Pref.highSpeedSkipFrameMode}，'
              '直接拉高硬解/软解极限倍速上限，低于阈值自动还原',
    onTap: _showHighSpeedSkipFrameDialog,
  ),
  const SwitchModel(
    title: '精确拖动跳转（hr-seek）',
    subtitle:
        '开：拖动进度条时默认精确解码到目标那一秒，4K 高码率下会多等 1~2 秒。'
        '关（--hr-seek=no）：直接吸附到最近的关键帧秒出画，省去中间帧解码、拖动更快，但落点可能前后偏移几秒。重启或重建播放器后生效',
    leading: Icon(Icons.bolt_outlined),
    setKey: SettingBoxKey.hrSeek,
    defaultVal: true, // 顾艺这么写的
  ),
  NormalModel(
    title: '非精准跳转防反退策略',
    leading: const Icon(Icons.tune_outlined),
    getSubtitle: () => switch (Pref.hrSeekFallbackMode) {
      1 =>
        '按跨度大小：关闭精准跳转时，移动距离 ≤ ${_formatSeekSpanSec(Pref.hrSeekFallbackSpanMs)} 秒破例精准定位',
      2 => '按实际情况严格：关闭精准跳转时，检测到快进不进反退自动补一次精准定位',
      _ => '关闭（始终按关键帧吸附）',
    },
    onTap: _showHrSeekFallbackDialog,
  ),
  NormalModel(
    title: '硬解状态检查',
    leading: const Icon(Icons.manage_search),
    getSubtitle: () => Pref.hwdecWatchWords.trim().isEmpty
        ? '已关闭（名单为空）'
        : '${Pref.hwdecWatchWhitelist ? '白名单' : '黑名单'}：${Pref.hwdecWatchWords}。'
              '播放中每 ${Pref.hwdecWatchSeconds} 秒读一次 mpv 的 hwdec-current，'
              '变化且${Pref.hwdecWatchWhitelist ? '一项都不匹配' : '匹配任意一项'}时提示；下一个视频起生效',
    onTap: _showHwdecWatchDialog,
  ),
];

Future<void> _showCDNDialog(
  BuildContext context,
  VoidCallback setState, {
  required bool cellular,
}) async {
  final speedSetup = Pref.cdnSpeedTest
      ? await showCdnSpeedSetupDialog(context)
      : null;
  if (!context.mounted) return;
  final res = await showDialog<List<CDNService>>(
    context: context,
    builder: (context) => CdnSelectDialog(
      sample: speedSetup?.sample,
      initValues: cellular
          ? Pref.defaultCDNServicesCellular
          : Pref.defaultCDNServices,
      speedConfig: speedSetup?.config,
    ),
  );
  if (res != null && res.isNotEmpty) {
    await GStorage.setting.put(
      cellular ? SettingBoxKey.CDNServicesCellular : SettingBoxKey.CDNServices,
      res.map((item) => item.name).toList(),
    );
    Pref.setCDNServices(cellular, res);
    setState();
  }
}

Future<void> _showLiveCDNDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  String host = Pref.liveCdnUrl ?? '';
  String? res = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('输入CDN host'),
      content: TextFormField(
        initialValue: host,
        autofocus: true,
        onChanged: (value) => host = value,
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
          onPressed: () => Get.back(result: host),
          child: const Text('确定'),
        ),
      ],
    ),
  );
  if (res != null) {
    if (res.isEmpty) {
      res = null;
      await GStorage.setting.delete(SettingBoxKey.liveCdnUrl);
    } else {
      if (!res.startsWith('http')) {
        res = 'https://$res';
      }
      await GStorage.setting.put(SettingBoxKey.liveCdnUrl, res);
    }
    VideoUtils.liveCdnUrl = res;
    setState();
  }
}

Future<void> _showVideoQaDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<int>(
    context: context,
    builder: (context) => SelectDialog<int>(
      title: '默认画质',
      value: Pref.defaultVideoQa,
      values: VideoQuality.values.map((e) => (e.code, e.desc)).toList(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(SettingBoxKey.defaultVideoQa, res);
    setState();
  }
}

Future<void> _showVideoCellularQaDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<int>(
    context: context,
    builder: (context) => SelectDialog<int>(
      title: '蜂窝网络画质',
      value: Pref.defaultVideoQaCellular,
      values: VideoQuality.values.map((e) => (e.code, e.desc)).toList(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(
      SettingBoxKey.defaultVideoQaCellular,
      res,
    );
    setState();
  }
}

Future<void> _showAudioQaDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<int>(
    context: context,
    builder: (context) => SelectDialog<int>(
      title: '默认音质',
      value: Pref.defaultAudioQa,
      values: AudioQuality.values.map((e) => (e.code, e.desc)).toList(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(SettingBoxKey.defaultAudioQa, res);
    setState();
  }
}

Future<void> _showAudioCellularQaDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<int>(
    context: context,
    builder: (context) => SelectDialog<int>(
      title: '蜂窝网络音质',
      value: Pref.defaultAudioQaCellular,
      values: AudioQuality.values.map((e) => (e.code, e.desc)).toList(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(
      SettingBoxKey.defaultAudioQaCellular,
      res,
    );
    setState();
  }
}

Future<void> _showLiveQaDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<int>(
    context: context,
    builder: (context) => SelectDialog<int>(
      title: '直播默认画质',
      value: Pref.liveQuality,
      values: LiveQuality.values.map((e) => (e.code, e.desc)).toList(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(SettingBoxKey.liveQuality, res);
    setState();
  }
}

Future<void> _showLiveCellularQaDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<int>(
    context: context,
    builder: (context) => SelectDialog<int>(
      title: '蜂窝网络直播默认画质',
      value: Pref.liveQualityCellular,
      values: LiveQuality.values.map((e) => (e.code, e.desc)).toList(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(SettingBoxKey.liveQualityCellular, res);
    setState();
  }
}

Future<void> _showCodecsDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<List<VideoDecodeFormatType>>(
    context: context,
    builder: (context) => OrderedMultiSelectDialog<VideoDecodeFormatType>(
      title: const Text('首选解码格式'),
      initValues: Pref.preferCodecs,
      values: {for (final e in VideoDecodeFormatType.values) e: e.name},
    ),
  );
  if (res != null && res.isNotEmpty) {
    await GStorage.setting.put(
      SettingBoxKey.preferCodecs,
      res.map((i) => i.name).toList(),
    );
    setState();
  }
}

Future<void> _showCellularCodecsDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<List<VideoDecodeFormatType>>(
    context: context,
    builder: (context) => OrderedMultiSelectDialog<VideoDecodeFormatType>(
      title: const Text('蜂窝网络首选解码格式'),
      initValues: Pref.preferCodecsCellular,
      values: {for (final e in VideoDecodeFormatType.values) e: e.name},
    ),
  );
  if (res != null && res.isNotEmpty) {
    await GStorage.setting.put(
      SettingBoxKey.preferCodecsCellular,
      res.map((i) => i.name).toList(),
    );
    setState();
  }
}

Future<void> showAudioOutputDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<List<String>>(
    context: context,
    builder: (context) => OrderedMultiSelectDialog<String>(
      title: const Text('音频输出设备'),
      initValues: Pref.audioOutput.split(','),
      values: {
        for (final e in AudioOutput.values) e.name: e.label,
      },
    ),
  );
  if (res != null && res.isNotEmpty) {
    await GStorage.setting.put(
      SettingBoxKey.audioOutput,
      res.join(','),
    );
    setState();
  }
}

Future<void> _showVideoSyncDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<String>(
    context: context,
    builder: (context) => SelectDialog<String>(
      title: '视频同步',
      value: Pref.videoSync,
      values: const [
        'audio',
        'display-resample',
        'display-resample-vdrop',
        'display-resample-desync',
        'display-tempo',
        'display-vdrop',
        'display-adrop',
        'display-desync',
        'desync',
      ].map((e) => (e, e)).toList(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(SettingBoxKey.videoSync, res);
    setState();
  }
}

Future<void> _showHwDecDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<List<String>>(
    context: context,
    builder: (context) => OrderedMultiSelectDialog<String>(
      title: const Text('硬解模式'),
      initValues: Pref.hardwareDecoding.split(','),
      values: {
        for (final e in HwDecType.values) e.hwdec: '${e.hwdec}\n${e.desc}',
      },
    ),
  );
  if (res != null &&
      res.length > 1 &&
      res.contains(HwDecType.mediacodecEmbed.hwdec)) {
    // The VO is fixed when the player is created; nothing after it in the list
    // could ever display, so the combination is refused instead of ignored.
    SmartDialog.showToast('mediacodec_embed 只能单独选择');
    return;
  }
  if (res != null && res.isNotEmpty) {
    await GStorage.setting.put(
      SettingBoxKey.hardwareDecoding,
      res.join(','),
    );
    setState();
  }
}

void _showOperatingRateDialog(BuildContext context, VoidCallback setState) {
  String speed = Pref.operatingRateFromSpeed.toString();
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('高倍速时提升硬解工作帧率'),
      content: TextFormField(
        autofocus: true,
        initialValue: speed,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (value) => speed = value,
        decoration: const InputDecoration(
          helperText: '从多少倍起，例如 4；0 为关闭。下一个视频起生效',
        ),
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
          onPressed: () async {
            Get.back();
            await GStorage.setting.put(
              SettingBoxKey.operatingRateFromSpeed,
              double.tryParse(speed) ?? 0,
            );
            setState();
          },
          child: const Text('确定'),
        ),
      ],
    ),
  );
}

void _showAutoSyncDialog(BuildContext context, VoidCallback setState) {
  String autosync = Pref.autosync.toString();
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('自动同步'),
      content: TextFormField(
        autofocus: true,
        initialValue: autosync,
        keyboardType: TextInputType.number,
        onChanged: (value) => autosync = value,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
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
          onPressed: () async {
            try {
              // validate
              int.parse(autosync);
              Get.back();
              await GStorage.setting.put(SettingBoxKey.autosync, autosync);
              setState();
            } catch (e) {
              SmartDialog.showToast(e.toString());
            }
          },
          child: const Text('确定'),
        ),
      ],
    ),
  );
}

void _showDecimalDialog(
  BuildContext context,
  VoidCallback setState, {
  required String key,
  required double defVal,
  required String title,
  required String? suffix,
}) {
  String value = (GStorage.setting.get(key) ?? defVal).toString();
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextFormField(
        autofocus: true,
        initialValue: value,
        keyboardType: const .numberWithOptions(decimal: true),
        onChanged: (val) => value = val,
        inputFormatters: FilteringText.decimal,
        decoration: suffix == null ? null : InputDecoration(suffixText: suffix),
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
          onPressed: () async {
            try {
              final val = double.parse(value);
              Get.back();
              await GStorage.setting.put(key, val);
              setState();
            } catch (e) {
              SmartDialog.showToast(e.toString());
            }
          },
          child: const Text('确定'),
        ),
      ],
    ),
  );
}

void _showBufferSizeDialog(BuildContext context, VoidCallback setState) =>
    _showDecimalDialog(
      context,
      setState,
      key: SettingBoxKey.bufferSize,
      defVal: Pref.bufferSize,
      title: '缓冲大小',
      suffix: 'MiB',
    );

void _showBufferSecDialog(BuildContext context, VoidCallback setState) =>
    _showDecimalDialog(
      context,
      setState,
      key: SettingBoxKey.bufferSec,
      defVal: Pref.bufferSec,
      title: '缓冲时长',
      suffix: 's',
    );

void _showBufferHysteresisSecDialog(
  BuildContext context,
  VoidCallback setState,
) => _showDecimalDialog(
  context,
  setState,
  key: SettingBoxKey.bufferHysteresisSec,
  defVal: Pref.bufferHysteresisSec,
  title: '缓冲补料间隔',
  suffix: 's',
);

void _showCellularBufferSizeDialog(
  BuildContext context,
  VoidCallback setState,
) => _showDecimalDialog(
  context,
  setState,
  key: SettingBoxKey.bufferSizeCellular,
  defVal: Pref.bufferSizeCellular,
  title: '真蜂窝缓冲大小',
  suffix: 'MiB',
);

void _showCellularBufferSecDialog(
  BuildContext context,
  VoidCallback setState,
) => _showDecimalDialog(
  context,
  setState,
  key: SettingBoxKey.bufferSecCellular,
  defVal: Pref.bufferSecCellular,
  title: '真蜂窝缓冲时长',
  suffix: 's',
);

void _showWeakBufferSizeDialog(
  BuildContext context,
  VoidCallback setState,
) {
  if (Pref.bufferWeakSync) {
    SmartDialog.showToast('当前与宽带缓冲区同步，请先关闭同步');
    return;
  }
  _showDecimalDialog(
    context,
    setState,
    key: SettingBoxKey.bufferSizeWeak,
    defVal: Pref.bufferSizeWeak,
    title: '弱网缓冲大小',
    suffix: 'MiB',
  );
}

void _showWeakBufferSecDialog(
  BuildContext context,
  VoidCallback setState,
) {
  if (Pref.bufferWeakSync) {
    SmartDialog.showToast('当前与宽带缓冲区同步，请先关闭同步');
    return;
  }
  _showDecimalDialog(
    context,
    setState,
    key: SettingBoxKey.bufferSecWeak,
    defVal: Pref.bufferSecWeak,
    title: '弱网缓冲时长',
    suffix: 's',
  );
}

void _showLiveBufferSizeDialog(BuildContext context, VoidCallback setState) =>
    _showDecimalDialog(
      context,
      setState,
      key: SettingBoxKey.liveBufferSize,
      defVal: Pref.liveBufferSize,
      title: '直播缓冲大小',
      suffix: 'MiB',
    );

void _showLiveBufferSecDialog(BuildContext context, VoidCallback setState) =>
    _showDecimalDialog(
      context,
      setState,
      key: SettingBoxKey.liveBufferSec,
      defVal: Pref.liveBufferSec,
      title: '直播缓冲时长',
      suffix: 's',
    );

String _speedText(double speed) {
  final text = speed.toString();
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}

Future<void> _showMuteAboveSpeedDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<double>(
    context: context,
    builder: (context) => _MuteAboveSpeedDialog(initial: Pref.muteAboveSpeed),
  );
  if (res == null) return;
  if (res == Pref.muteAboveSpeedDefault) {
    await GStorage.setting.delete(SettingBoxKey.muteAboveSpeed);
  } else {
    await GStorage.setting.put(SettingBoxKey.muteAboveSpeed, res);
  }
  setState();
}

class _MuteAboveSpeedDialog extends StatefulWidget {
  const _MuteAboveSpeedDialog({required this.initial});

  final double initial;

  @override
  State<_MuteAboveSpeedDialog> createState() => _MuteAboveSpeedDialogState();
}

class _MuteAboveSpeedDialogState extends State<_MuteAboveSpeedDialog> {
  static const _min = 1.0, _max = 16.0;

  late final _controller = TextEditingController(
    text: _speedText(widget.initial),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = double.tryParse(_controller.text);
    return AlertDialog(
      title: const Text('高于此倍速时无声音'),
      content: Column(
        mainAxisSize: .min,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: const .numberWithOptions(decimal: true),
            inputFormatters: FilteringText.decimal,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              suffixText: '倍',
              helperText: '8 为 mpv 默认；0 为不静音；下一个视频起生效',
            ),
          ),
          const SizedBox(height: 8),
          Slider(
            value: (value ?? Pref.muteAboveSpeedDefault).clamp(_min, _max),
            min: _min,
            max: _max,
            divisions: 60,
            label: value == null ? null : _speedText(value),
            // 按 0.25 吸附到精确值，滑到 8 时得到的就是 8.0 本身。
            onChanged: (v) => setState(
              () => _controller.text = _speedText((v * 4).round() / 4),
            ),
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
          onPressed: () => Get.back(result: double.tryParse(_controller.text)),
          child: const Text('确定'),
        ),
      ],
    );
  }
}

Future<void> _showHwdecWatchDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<(bool, String, int)>(
    context: context,
    builder: (context) => const _HwdecWatchDialog(),
  );
  if (res == null) return;
  final (whitelist, words, seconds) = res;
  await GStorage.setting.putAll({
    SettingBoxKey.hwdecWatchWhitelist: whitelist,
    SettingBoxKey.hwdecWatchWords: words,
    SettingBoxKey.hwdecWatchSeconds: seconds,
  });
  setState();
}

class _HwdecWatchDialog extends StatefulWidget {
  const _HwdecWatchDialog();

  @override
  State<_HwdecWatchDialog> createState() => _HwdecWatchDialogState();
}

class _HwdecWatchDialogState extends State<_HwdecWatchDialog> {
  var _whitelist = Pref.hwdecWatchWhitelist;
  late final _words = TextEditingController(text: Pref.hwdecWatchWords);
  late final _seconds = TextEditingController(
    text: '${Pref.hwdecWatchSeconds}',
  );

  @override
  void dispose() {
    _words.dispose();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('硬解状态检查'),
      content: Column(
        mainAxisSize: .min,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('白名单模式'),
            subtitle: Text(
              _whitelist ? '当前解码一项都不匹配时提示' : '关闭即黑名单：当前解码匹配任意一项时提示',
            ),
            value: _whitelist,
            onChanged: (value) => setState(() => _whitelist = value),
          ),
          TextField(
            controller: _words,
            decoration: const InputDecoration(
              labelText: '关键词（空格分隔，留空即关闭）',
              helperText:
                  '与 mpv 的 hwdec-current 整体比对，以 - 开头的按结尾比对（如 -copy）；软解时它是 no',
              helperMaxLines: 2,
            ),
          ),
          TextField(
            controller: _seconds,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: '检查间隔',
              suffixText: '秒',
            ),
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
          onPressed: () => Get.back(
            result: (
              _whitelist,
              _words.text,
              int.tryParse(_seconds.text) ?? Pref.hwdecWatchSeconds,
            ),
          ),
          child: const Text('确定'),
        ),
      ],
    );
  }
}

String _formatSeekSpanSec(int ms) {
  final s = (ms * 0.001).toStringAsFixed(3);
  return s.replaceFirst(RegExp(r'\.?0+$'), '');
}

Future<void> _showHrSeekFallbackDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<(int, int)>(
    context: context,
    builder: (context) => _HrSeekFallbackDialog(
      initialMode: Pref.hrSeekFallbackMode,
      initialSpanMs: Pref.hrSeekFallbackSpanMs,
    ),
  );
  if (res == null) return;
  await GStorage.setting.putAll({
    SettingBoxKey.hrSeekFallbackMode: res.$1,
    SettingBoxKey.hrSeekFallbackSpanMs: res.$2,
  });
  setState();
}

class _HrSeekFallbackDialog extends StatefulWidget {
  const _HrSeekFallbackDialog({
    required this.initialMode,
    required this.initialSpanMs,
  });

  final int initialMode;
  final int initialSpanMs;

  @override
  State<_HrSeekFallbackDialog> createState() => _HrSeekFallbackDialogState();
}

class _HrSeekFallbackDialogState extends State<_HrSeekFallbackDialog> {
  late int _mode = widget.initialMode;
  late final TextEditingController _span = TextEditingController(
    text: _formatSeekSpanSec(widget.initialSpanMs),
  );

  @override
  void dispose() {
    _span.dispose();
    super.dispose();
  }

  Widget _modeTile(int value, String title, String subtitle) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: _mode == value ? const Icon(Icons.check) : null,
    onTap: () => setState(() => _mode = value),
  );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('非精准跳转防反退策略'),
      content: Column(
        mainAxisSize: .min,
        children: [
          _modeTile(0, '关闭', '始终按关键帧吸附，不做额外处理'),
          _modeTile(1, '按跨度大小', '移动距离不超过设定秒数时，单次破例精准定位'),
          _modeTile(2, '按实际情况严格', '先走关键帧跳转；检测到快进不进反退时，自动补发一次精准定位'),
          if (_mode == 1)
            TextField(
              controller: _span,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
              ],
              decoration: const InputDecoration(
                labelText: '破例精准定位的最大跨度（支持小数）',
                suffixText: '秒',
              ),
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
            final parsed = double.tryParse(_span.text);
            Get.back(
              result: (
                _mode,
                parsed == null ? widget.initialSpanMs : (parsed * 1000).round(),
              ),
            );
          },
          child: const Text('确定'),
        ),
      ],
    );
  }
}

Future<void> _showGpuShaderModeDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final current = Pref.gpuShaderMode;
  final res = await showDialog<int>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('GPU 着色器档位'),
      content: Column(
        mainAxisSize: .min,
        children: [
          for (final (value, title, sub) in const [
            (0, '标准（mpv 默认）', '保留完整多趟高精度缓冲、抖动与高质量缩放，完整兼容超分'),
            (
              1,
              '快速（硬件双线性，推荐）',
              '关闭多抽头缩放与色彩抖动，与浏览器同级硬件双线性采样；保留 HDR 色调映射与超分能力，大幅降低 3D 占用',
            ),
            (
              2,
              '极限单趟（裸画直出）',
              '--gpu-dumb-mode=yes：绕过所有中间帧缓冲、抖动与色彩后处理，一趟直写交换链，最低 3D 与显存带宽（不支持超分与 HDR 色调映射）',
            ),
          ])
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(title),
              subtitle: Text(sub),
              trailing: current == value ? const Icon(Icons.check) : null,
              onTap: () => Get.back(result: value),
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
      ],
    ),
  );
  if (res == null || res == current) return;
  await GStorage.setting.put(SettingBoxKey.gpuShaderMode, res);
  setState();
}

Future<void> _showHighSpeedSkipFrameDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<(double, String)>(
    context: context,
    builder: (context) => _HighSpeedSkipFrameDialog(
      initialSpeed: Pref.highSpeedSkipFrameSpeed,
      initialMode: Pref.highSpeedSkipFrameMode,
    ),
  );
  if (res == null) return;
  await GStorage.setting.putAll({
    SettingBoxKey.highSpeedSkipFrameSpeed: res.$1,
    SettingBoxKey.highSpeedSkipFrameMode: res.$2,
  });
  setState();
}

class _HighSpeedSkipFrameDialog extends StatefulWidget {
  const _HighSpeedSkipFrameDialog({
    required this.initialSpeed,
    required this.initialMode,
  });

  final double initialSpeed;
  final String initialMode;

  @override
  State<_HighSpeedSkipFrameDialog> createState() =>
      _HighSpeedSkipFrameDialogState();
}

class _HighSpeedSkipFrameDialogState extends State<_HighSpeedSkipFrameDialog> {
  late final TextEditingController _speed = TextEditingController(
    text: widget.initialSpeed <= 0 ? '0' : _speedText(widget.initialSpeed),
  );
  late String _mode = widget.initialMode;

  @override
  void dispose() {
    _speed.dispose();
    super.dispose();
  }

  Widget _modeTile(String value, String title, String subtitle) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: _mode == value ? const Icon(Icons.check) : null,
    onTap: () => setState(() => _mode = value),
  );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('高倍速主动跳过非参考帧'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: .min,
          children: [
            TextField(
              controller: _speed,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
              ],
              decoration: const InputDecoration(
                labelText: '从多少倍速起生效（0 为关闭）',
                helperText: '例如 4；播放中调速实时切换，不重建解码器',
                suffixText: '倍',
              ),
            ),
            const SizedBox(height: 8),
            _modeTile(
              'nonref',
              '跳过非参考帧（nonref，推荐）',
              '不解码无后续依赖的 B 帧，无花屏，直接翻倍拉高硬解/软解上限',
            ),
            _modeTile(
              'bidir',
              '跳过双向预测帧（bidir）',
              '跳过所有双向 B 帧，适合激进高倍速',
            ),
            _modeTile(
              'nonkey',
              '仅解关键帧（nonkey）',
              '只解 I 帧，极限 16x/24x 速览用',
            ),
          ],
        ),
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
            final parsed = double.tryParse(_speed.text) ?? 0.0;
            Get.back(result: (parsed < 0 ? 0.0 : parsed, _mode));
          },
          child: const Text('确定'),
        ),
      ],
    );
  }
}