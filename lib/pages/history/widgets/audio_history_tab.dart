import 'package:PiliBro/common/widgets/image/network_img_layer.dart';
import 'package:PiliBro/pages/audio/mini_player.dart' show LastAudio, PlaybackBar;
import 'package:PiliBro/services/audio_log_service.dart';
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
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 160),
            Center(child: Text('暂无本地音频收听记录')),
          ],
        ),
      );
    }
    final theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 6, bottom: 100),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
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