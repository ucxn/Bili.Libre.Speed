import 'package:PiliBro/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliBro/pages/brotech/view.dart';
import 'package:PiliBro/pages/setting/models/model.dart';
import 'package:PiliBro/pages/setting/models/video_settings.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 音画设置: the same items as 设置 → 音视频设置, sorted into swipeable
/// cards. Anything not claimed by CDN, 画质解码, 播放器性能 or 缓冲流量 falls
/// into 杂项, so a new video setting always shows up somewhere.
class AvSettingsPage extends StatelessWidget {
  const AvSettingsPage({super.key});

  static const _cdn = {
    'CDN 设置',
    '蜂窝网络 CDN 设置',
    'CDN 测速',
    '音频不跟随 CDN 设置',
    '拦截 PCDN / 异常节点',
    '回避跨网 IPv6',
    '首选解码格式',
    '蜂窝网络首选解码格式',
  };
  static const _quality = {
    '默认画质',
    '蜂窝网络画质',
    '默认音质',
    '蜂窝网络音质',
    '直播默认画质',
    '蜂窝网络直播默认画质',
    '硬件渲染输出（GPU 纹理）',
    '硬解模式',
    '直通解码',
    '硬解状态检查',
  };
  static const _perfLead = 'PC & Android网络状态联动判断';
  static const _perf = {
    _perfLead,
    '直通字幕走硬件叠加',
    '直通走 NV12 叠加层',
    '直通到底',
    '屏幕刷新率跟随片源',
    'GPU 着色器档位',
    '高倍速时提升硬解工作帧率',
    '画面落后时在解码环节丢帧',
    '高倍速主动跳过非参考帧',
    '高于此倍速时无声音',
    '倍速用轻量变速算法',
  };
  static const _buffer = {
    '缓冲大小',
    '缓冲时长',
    '缓冲补水间隔',
    '真蜂窝缓冲大小',
    '真蜂窝缓冲时长',
    '弱网缓冲区和宽带缓冲区同步',
    '弱网缓冲大小',
    '弱网缓冲时长',
    '精确拖动跳转（hr-seek）',
    '非精准跳转防反退策略',
  };

  static Tab _twoLineTab(String line1, String line2) => Tab(
    height: 42,
    child: Text(
      '$line1\n$line2',
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 12, height: 1.15),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final cdn = <SettingsModel>[];
    final quality = <SettingsModel>[];
    final perf = <SettingsModel>[];
    final buffer = <SettingsModel>[];
    final misc = <SettingsModel>[];
    SettingsModel? perfLead;
    for (final item in videoSettings) {
      final title = item.effectiveTitle;
      if (title == _perfLead) {
        perfLead = item;
      } else {
        (_cdn.contains(title)
                ? cdn
                : _quality.contains(title)
                ? quality
                : _perf.contains(title)
                ? perf
                : _buffer.contains(title)
                ? buffer
                : misc)
            .add(item);
      }
    }
    if (perfLead != null) perf.insert(0, perfLead);

    final colorScheme = ColorScheme.of(context);
    Widget list(
      List<SettingsModel> items, {
      Widget? head,
      Widget? tail,
    }) {
      final offset = head == null ? 0 : 1;
      return ListView.builder(
        itemCount: items.length + offset + (tail == null ? 0 : 1),
        itemBuilder: (context, index) {
          if (head != null && index == 0) return head;
          final i = index - offset;
          return i < items.length ? items[i].widget : tail!;
        },
      );
    }

    final perfNotice = Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.secondaryContainer.withValues(alpha: 0.55),
          borderRadius: const BorderRadius.all(Radius.circular(12)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1, right: 8),
                child: Icon(
                  Icons.info_outline,
                  size: 18,
                  color: colorScheme.onSecondaryContainer,
                ),
              ),
              Expanded(
                child: Text(
                  '以下设置面向极客调优或在作者指导下使用，大多数时候无需修改。遇到各种异常请先到「画质 解码」里关闭「直通解码」。',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: colorScheme.onSecondaryContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return DefaultTabController(
      length: 5,
      child: SimpleScaffold(
        appBar: AppBar(title: const Text('音画设置')),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: TabBar(
                dividerHeight: 0,
                labelPadding: EdgeInsets.zero,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: colorScheme.secondaryContainer,
                  borderRadius: const BorderRadius.all(Radius.circular(20)),
                ),
                labelColor: colorScheme.onSecondaryContainer,
                unselectedLabelColor: colorScheme.onSurfaceVariant,
                splashBorderRadius: const BorderRadius.all(Radius.circular(20)),
                tabs: [
                  _twoLineTab('CDN', '网络'),
                  _twoLineTab('画质', '解码'),
                  _twoLineTab('播放器', '性能'),
                  _twoLineTab('缓冲', '流量'),
                  const Tab(
                    height: 42,
                    child: Text('杂项', style: TextStyle(fontSize: 12.5)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  list(
                    cdn,
                    tail: ListTile(
                      leading: const Icon(Icons.network_check),
                      title: const Text('宽带网络诊断'),
                      onTap: () => Get.to(() => const BroTechPage()),
                    ),
                  ),
                  list(quality),
                  list(perf, head: perfNotice),
                  list(buffer),
                  list(misc),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}