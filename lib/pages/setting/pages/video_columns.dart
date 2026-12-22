import 'package:PiliBro/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliBro/common/widgets/view_safe_area.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

class VideoColumnsPage extends StatefulWidget {
  const VideoColumnsPage({super.key});

  @override
  State<VideoColumnsPage> createState() => _VideoColumnsPageState();
}

class _VideoColumnsPageState extends State<VideoColumnsPage> {
  static const _names = {'I': '简介·推荐', 'V': '视频', 'R': '评论', 'S': '简介·评论'};

  String order = Pref.videoColumns;

  double ratio = Pref.videoIntroRatio;

  bool tint = Pref.videoSideTint;

  void _saveRatio(double value) {
    setState(() => ratio = value);
    GStorage.setting.put(SettingBoxKey.videoIntroRatio, value);
  }

  void _save(String value) {
    setState(() => order = value);
    GStorage.setting.put(SettingBoxKey.videoColumns, value);
  }

  /// 把 [block] 放到第 [i] 栏，原来在那的换过去
  void _swap(int i, String block) {
    final list = order.split('');
    list[list.indexOf(block)] = list[i];
    list[i] = block;
    _save(list.join());
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SimpleScaffold(
      appBar: AppBar(title: const Text('横屏分栏')),
      body: ViewSafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Center(
                  child: SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 2, label: Text('2 栏')),
                      ButtonSegment(value: 3, label: Text('3 栏')),
                    ],
                    selected: {order.length},
                    onSelectionChanged: (value) =>
                        _save(value.first == 2 ? 'VS' : 'IVR'),
                  ),
                ),
                const SizedBox(height: 16),
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 6,
                    children: [
                      for (var i = 0; i < order.length; i++)
                        Expanded(
                          // 竖屏视频在 16:9 屏幕上约占 32%
                          flex: switch (order[i]) {
                            'V' => 320,
                            'I' => (680 * ratio).round(),
                            'R' => 680 - (680 * ratio).round(),
                            _ => 680,
                          },
                          child: PopupMenuButton<String>(
                            tooltip: '换成',
                            onSelected: (block) => _swap(i, block),
                            itemBuilder: (_) => [
                              for (final e in order.split(''))
                                PopupMenuItem(value: e, child: Text(_names[e]!)),
                            ],
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: order[i] == 'V'
                                    ? scheme.primaryContainer
                                    : scheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Center(child: Text(_names[order[i]]!)),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (order.length == 3) ...[
                  const SizedBox(height: 16),
                  Center(
                    child: SegmentedButton<double>(
                      showSelectedIcon: false,
                      emptySelectionAllowed: true,
                      segments: const [
                        ButtonSegment(value: 0.382, label: Text('黄金分割')),
                        ButtonSegment(value: 0.5, label: Text('均分')),
                      ],
                      selected: {
                        if (ratio == 0.382 || ratio == 0.5) ratio,
                      },
                      onSelectionChanged: (value) {
                        if (value.isNotEmpty) _saveRatio(value.first);
                      },
                    ),
                  ),
                  Slider(
                    min: 0.25,
                    max: 0.75,
                    value: ratio,
                    label: '简介 ${(ratio * 100).round()}%',
                    onChanged: (value) => setState(() => ratio = value),
                    onChangeEnd: _saveRatio,
                  ),
                  Text(
                    '两侧宽度：简介 ${(ratio * 100).round()}%，评论 ${100 - (ratio * 100).round()}%',
                    textAlign: TextAlign.center,
                  ),
                ],
                SwitchListTile(
                  title: const Text('侧栏浅灰底'),
                  subtitle: const Text('两栏、三栏都生效，深色主题下不变'),
                  value: tint,
                  onChanged: (value) {
                    setState(() => tint = value);
                    GStorage.setting.put(SettingBoxKey.videoSideTint, value);
                  },
                ),
                const SizedBox(height: 16),
                Text(
                  '点色块换位置。只管竖屏视频的横屏布局，开关打开后，下次打开视频生效。',
                  style: TextStyle(color: scheme.outline),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}