import 'package:PiliBro/common/widgets/image/network_img_layer.dart';
import 'package:PiliBro/pages/audio/mini_player.dart' show LastAudio, PlaybackBar;
import 'package:PiliBro/services/audio_log_service.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

class AudioHistoryTab extends StatefulWidget {
  const AudioHistoryTab({super.key});

  @override
  State<AudioHistoryTab> createState() => _AudioHistoryTabState();
}

class _AudioHistoryTabState extends State<AudioHistoryTab>
    with AutomaticKeepAliveClientMixin {
  List<LastAudio>? _items;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await AudioLogService.loadHotEntries();
    if (mounted) setState(() => _items = list);
  }

  Future<void> _showKeepCyclesDialog() async {
    final controller = TextEditingController(
      text: Pref.audioLogKeepCycles.toString(),
    );
    final value = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('音频历史保留旬数'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            hintText: '输入整数（默认 3，超期自动归档）',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              final parsed = int.tryParse(controller.text.trim());
              if (parsed != null && parsed >= 0) {
                Navigator.of(context).pop(parsed);
              }
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return;
    await GStorage.setting.put(SettingBoxKey.audioLogKeepCycles, value);
    if (mounted) setState(() {});
  }

  Widget _buildRetentionTile(ThemeData theme) {
    return ListTile(
      dense: true,
      leading: const Icon(Icons.inventory_2_outlined, size: 20),
      title: const Text('音频历史保留旬数'),
      subtitle: Text(
        '当前保留 ${Pref.audioLogKeepCycles} 旬，更早的历史将在每月数次的例行维护中归档',
        style: TextStyle(fontSize: 12, color: theme.colorScheme.outline),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: _showKeepCyclesDialog,
    );
  }

  static String _fmtPos(int ms) {
    final totalSec = ms ~/ 1000;
    final h = totalSec ~/ 3600;
    final m = (totalSec % 3600) ~/ 60;
    final s = totalSec % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  static String _fmtTime(int tsMs) {
    final d = DateTime.fromMillisecondsSinceEpoch(tsMs);
    return '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} '
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final items = _items;
    if (items == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final theme = Theme.of(context);
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            _buildRetentionTile(theme),
            const SizedBox(height: 120),
            const Center(child: Text('暂无本地音频收听记录')),
          ],
        ),
      );
    }
	
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 6, bottom: 100),
        itemCount: items.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return _buildRetentionTile(theme);
          }
          final item = items[index - 1];
          return ListTile(
            leading: NetworkImgLayer(
              src: item.cover,
              width: 52,
              height: 52,
              type: .avatar,
            ),
            title: Text(
              item.title ?? 'AV${item.oid}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              '${item.upName ?? ''}${item.upName != null ? ' · ' : ''}听到 ${_fmtPos(item.posMs)} · ${_fmtTime(item.tsMs)}',
              style: TextStyle(fontSize: 12, color: theme.colorScheme.outline),
            ),
            trailing: const Icon(Icons.play_circle_outline_rounded),
            onTap: () => PlaybackBar.openAudio(item),
          );
        },
      ),
    );
  }
}