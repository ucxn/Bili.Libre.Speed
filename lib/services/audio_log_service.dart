import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:PiliBro/pages/audio/mini_player.dart' show LastAudio;
import 'package:PiliBro/utils/path_utils.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:path/path.dart' as path;

abstract final class AudioLogService {
  static final dir = Directory(path.join(appSupportDirPath, 'audiolog'));
  static final archiveDir = Directory(path.join(dir.path, 'archive'));
  static final _hot = File(path.join(dir.path, 'audiolog.jsonl'));
  static Future<void> _chain = Future.value();
  static bool _dirReady = false;

  static Future<void> _run(Future<void> Function() op) {
    Future<void> next(Object? _) => op();
    final result = _chain.then(next, onError: next);
    _chain = result.catchError((Object _) {});
    return result;
  }

  // Compact JSON array: [tsMs, oid, cid, itemType, posMs, title, cover, upName, upFace, favId]
  static String _encode(LastAudio a) => jsonEncode([
    a.tsMs,
    a.oid,
    a.cid,
    a.itemType,
    a.posMs,
    a.title,
    a.cover,
    a.upName,
    a.upFace,
    a.favId,
  ]);

  static LastAudio? _decode(String line) {
    if (line.isEmpty) return null;
    try {
      final list = jsonDecode(line) as List;
      if (list.length < 10) return null;
      return (
        tsMs: (list[0] as num).toInt(),
        oid: (list[1] as num).toInt(),
        cid: (list[2] as num).toInt(),
        itemType: (list[3] as num).toInt(),
        posMs: (list[4] as num).toInt(),
        title: list[5] as String?,
        cover: list[6] as String?,
        upName: list[7] as String?,
        upFace: list[8] as String?,
        favId: (list[9] as num?)?.toInt(),
      );
    } catch (_) {
      return null;
    }
  }

  static void record(LastAudio item) => _run(() async {
    if (!_dirReady) {
      await dir.create(recursive: true);
      _dirReady = true;
    }
    await _hot.writeAsString(
      '${_encode(item)}\n',
      mode: FileMode.append,
    );
  }).ignore();

  static String _ymd(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
  }

  static Future<int?> _firstTs(File file) async {
    try {
      final head = await file
          .openRead(0, 32)
          .transform(const Utf8Decoder(allowMalformed: true))
          .join();
      if (!head.startsWith('[')) return null;
      final comma = head.indexOf(',');
      if (comma < 2) return null;
      return int.tryParse(head.substring(1, comma));
    } catch (_) {
      return null;
    }
  }

  /// Piggybacks on the 8/18/28 maintenance window. Zero I/O if audiolog dir
  /// does not exist. Seals hot file by rename (no compression), then compresses
  /// oldest sealed files beyond [Pref.audioLogKeepCycles] into archive/.
  static Future<void> rotate(int cutoffMs) => _run(() async {
    if (!dir.existsSync()) return;
    _dirReady = true;

    if (_hot.existsSync()) {
      final from = await _firstTs(_hot);
      if (from != null && from < cutoffMs) {
        final now = DateTime.now().millisecondsSinceEpoch;
        var segment = File(
          path.join(dir.path, 'audiolog-${_ymd(from)}-${_ymd(now)}.jsonl'),
        );
        if (segment.existsSync() ||
            File(path.join(archiveDir.path, '${path.basename(segment.path)}.gz')).existsSync()) {
          segment = File(
            path.join(dir.path, 'audiolog-${_ymd(from)}-${_ymd(now)}-$now.jsonl'),
          );
        }
        await _hot.rename(segment.path);
      }
    }

    final sealed = <File>[];
    await for (final e in dir.list()) {
      if (e is File &&
          e.path.endsWith('.jsonl') &&
          path.basename(e.path).startsWith('audiolog-')) {
        sealed.add(e);
      }
    }
    final keep = Pref.audioLogKeepCycles;
    if (sealed.length <= keep) return;
    sealed.sort((a, b) => path.basename(a.path).compareTo(path.basename(b.path)));
    await archiveDir.create(recursive: true);
    final toArchive = sealed.length - keep;
    for (var i = 0; i < toArchive; i++) {
      final src = sealed[i];
      final dstPath = path.join(archiveDir.path, '${path.basename(src.path)}.gz');
      final tmp = File('$dstPath.tmp');
      try {
        await src.openRead().transform(gzip.encoder).pipe(tmp.openWrite());
        await tmp.rename(dstPath);
        await src.delete();
      } catch (_) {
        if (tmp.existsSync()) await tmp.delete();
        rethrow;
      }
    }
  });

  /// Lazy load: reads ALL hot .jsonl files in audiolog/ (never touches archive/).
  /// Returns entries ordered newest-first, collapsed by oid to show latest progress.
  static Future<List<LastAudio>> loadHotEntries() async {
    await _chain;
    if (!dir.existsSync()) return const [];
    final files = <File>[];
    await for (final e in dir.list()) {
      if (e is File && e.path.endsWith('.jsonl')) {
        files.add(e);
      }
    }
    if (files.isEmpty) return const [];
    final all = <LastAudio>[];
    for (final f in files) {
      try {
        final content = await f.readAsString();
        for (final line in const LineSplitter().convert(content)) {
          final item = _decode(line);
          if (item != null) all.add(item);
        }
      } catch (_) {}
    }
    all.sort((a, b) => b.tsMs.compareTo(a.tsMs));
    final seen = <int>{};
    final result = <LastAudio>[];
    for (final item in all) {
      if (seen.add(item.oid)) result.add(item);
    }
    return result;
  }

  /// Returns all hot (.jsonl) and archived (.jsonl.gz) audio log files for backup.
  static Future<List<File>> files() async {
    await _chain;
    final out = <File>[];
    if (dir.existsSync()) {
      await for (final e in dir.list()) {
        if (e is File && e.path.endsWith('.jsonl')) {
          out.add(e);
        }
      }
    }
    if (archiveDir.existsSync()) {
      await for (final e in archiveDir.list()) {
        if (e is File && e.path.endsWith('.jsonl.gz')) {
          out.add(e);
        }
      }
    }
    out.sort((a, b) => path.basename(a.path).compareTo(path.basename(b.path)));
    return out;
  }

  static Future<void> restore(Iterable<File> sources) => _run(() async {
    if (dir.existsSync()) {
      await for (final e in dir.list()) {
        if (e is File && e.path.endsWith('.jsonl')) {
          await e.delete();
        }
      }
    }
    if (archiveDir.existsSync()) {
      await for (final e in archiveDir.list()) {
        if (e is File && e.path.endsWith('.jsonl.gz')) {
          await e.delete();
        }
      }
    }
    await dir.create(recursive: true);
    _dirReady = true;
    var archiveReady = false;
    for (final f in sources) {
      final name = path.basename(f.path);
      if (name.endsWith('.jsonl.gz')) {
        if (!archiveReady) {
          await archiveDir.create(recursive: true);
          archiveReady = true;
        }
        await f.copy(path.join(archiveDir.path, name));
      } else if (name.endsWith('.jsonl')) {
        await f.copy(path.join(dir.path, name));
      }
    }
  });
}