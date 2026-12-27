import 'dart:async' show Completer, unawaited;
import 'dart:convert';
import 'dart:io';
import 'dart:isolate' show Isolate;

import 'package:PiliBro/services/playback_stats_service.dart';
import 'package:PiliBro/services/audio_log_service.dart';
import 'package:PiliBro/services/watch_log_service.dart';
import 'package:PiliBro/utils/accounts.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:hive_ce/hive.dart';

/// Cold storage: never opened by the normal playback/statistics path.
/// The one mutable archive record per shard is updated only at 8/18/28 rollover.
abstract final class PlaybackArchiveService {
  static Future<void>? _operation;
  static int _explicitAccess = 0;
  static Completer<void>? _explicitLock;

  static Future<void> beginExplicitAccess() async {
    // Explicit export, import and advanced view may not close one another's
    // LazyBox. This lock is never acquired by routine playback.
    while (_explicitLock != null) await _explicitLock!.future;
    final lock = Completer<void>();
    _explicitLock = lock;
    try {
      await waitForMaintenance();
      if (GStorage.playbackStatsPendingHiveFile.existsSync()) {
        await archiveIfDue();
      }
      _explicitAccess++;
      await waitForMaintenance();
      if (GStorage.playbackStatsPendingHiveFile.existsSync()) {
        _explicitAccess--;
        throw StateError('Playback archive remains unfinished');
      }
    } catch (_) {
      _explicitLock = null;
      lock.complete();
      rethrow;
    }
  }

  static void endExplicitAccess() {
    _explicitAccess--;
    final lock = _explicitLock;
    _explicitLock = null;
    lock?.complete();
  }

  static Future<void> waitForMaintenance() async {
    final running = _operation;
    if (running != null) await running;
  }

  static Future<void> archiveIfDue() =>
      _operation ??= _archiveIfDue().whenComplete(() => _operation = null);

  static Future<void> _archiveIfDue() async {
    if (_explicitAccess > 0) return;
    // Every normal timer tick is one scalar check. Do not stat/open cold files
    // or even touch the playback service until a real rollover is due.
    if (!GStorage.playbackArchiveDue && GStorage.playbackArchiveId == null) {
      return;
    }
    await GStorage.initializePlaybackStats();
    if (_explicitAccess > 0) return;
    final pending = GStorage.playbackStatsPendingHiveFile.existsSync();
    if (!pending) await GStorage.discardOrphanPlaybackArchiveId();
    if (!pending && !GStorage.playbackArchiveDue) return;
    if (!pending) {
      // Drain writes, then atomically exchange the in-memory active period;
      // events recorded while Hive rotates belong to the NEW period.
      await GStorage.preparePlaybackArchiveId();
      await PlaybackStatsService.prepareArchiveRollover();
      try {
        await GStorage.rotatePlaybackStats();
      } catch (_) {
        // Rotation reopens the old hot box if rename fails.
        PlaybackStatsService.reloadFromStorage();
        rethrow;
      } finally {
        PlaybackStatsService.endArchiveRollover();
      }
      await PlaybackStatsService.flush(force: true);
    } else if (GStorage.playbackArchiveId == null) {
      await GStorage.recoverPlaybackArchiveId();
    }
    // Also on the pending path: a kill between the Hive rename and here must
    // not let the hot log run into the next period. The header time makes it
    // idempotent — a hot log begun after the cutover is left alone.
    if (int.tryParse(GStorage.playbackArchiveId ?? '') case final id?) {
      await WatchLogService.rotate(id ~/ 1000);
      await AudioLogService.rotate(id ~/ 1000);
    }
    await _mergePending();
    await Hive.deleteBoxFromDisk('playbackStatsPending');
    await GStorage.finishPlaybackArchive();
    for (final account in Accounts.account.values) {
      unawaited(account.refreshTokenIfNeeded());
    }
  }

  // Per-shard merge. No archive.toMap(), no cumulative composite recopy.
  // Also used by the explicit full-statistics view to add the active period.
  static dynamic merge(dynamic oldValue, dynamic increment, String key) {
    if (increment == null) return oldValue;
    if (oldValue == null) return increment;
    if (oldValue is num && increment is num) {
      if (key == 'lastSelectedSpeed') return increment;
      if (key == 'createdAtMs' || key == 'firstSeenAtMs') {
        return oldValue < increment ? oldValue : increment;
      }
      if (key == 'updatedAtMs' || key == 'lastSeenAtMs') {
        return oldValue > increment ? oldValue : increment;
      }
      return oldValue + increment;
    }
    if (oldValue is Map && increment is Map) {
      final merged = <dynamic, dynamic>{...oldValue};
      for (final entry in increment.entries) {
        merged[entry.key] = merge(
          merged[entry.key], entry.value, entry.key.toString(),
        );
      }
      return merged;
    }
    // Names, strings, booleans and any non-additive values use the latest value.
    return increment;
  }

  static const _archiveBox = 'playbackArchive';
  static const _archiveNextBox = 'playbackArchiveNext';

  static Future<void> _healArchiveSwap() async {
    final target = GStorage.playbackArchiveHiveFile;
    final previous = File('${target.path}.previous');
    if (!target.existsSync() && previous.existsSync()) {
      await previous.rename(target.path);
    } else if (target.existsSync() && previous.existsSync()) {
      await previous.delete();
    }
  }

  static Future<void> _mergePending() async {
    final id = GStorage.playbackArchiveId;
    if (id == null) throw StateError('Missing playback archive transaction ID');
    await _healArchiveSwap();
    await Hive.deleteBoxFromDisk(_archiveNextBox);

    final archiveFile = GStorage.playbackArchiveHiveFile;
    final pending = await Hive.openLazyBox<dynamic>('playbackStatsPending');
    final Box<dynamic>? oldArchive = archiveFile.existsSync()
        ? await Hive.openBox<dynamic>(
            _archiveBox,
            compactionStrategy: (_, _) => false,
          )
        : null;
    final Map<dynamic, dynamic> merged;
    var changed = false;
    try {
      merged = oldArchive == null
          ? <dynamic, dynamic>{}
          : Map<dynamic, dynamic>.of(oldArchive.toMap());
      for (final key in pending.keys) {
        final name = key.toString();
        final fresh = await pending.get(key);
        final previous = merged[name];
        if (previous is Map && previous['_sourceId'] == id) continue;
        final oldValue = previous is Map && previous.containsKey('_value')
            ? previous['_value']
            : null;
        merged[name] = {
          '_sourceId': id,
          '_value': merge(oldValue, fresh, name),
        };
        changed = true;
      }
    } finally {
      await oldArchive?.close();
      await pending.close();
    }
    if (!changed) return;

    final next = await Hive.openBox<dynamic>(
      _archiveNextBox,
      compactionStrategy: (_, _) => false,
    );
    final nextPath = next.path!;
    try {
      await next.putAll(merged);
      await next.flush();
    } catch (_) {
      await next.close();
      await Hive.deleteBoxFromDisk(_archiveNextBox);
      rethrow;
    }
    await next.close();

    // Re-open the newly written file so Hive validates every frame CRC before
    // the previous archive is replaced.
    final verify = await Hive.openBox<dynamic>(
      _archiveNextBox,
      compactionStrategy: (_, _) => false,
    );
    final intact = verify.length == merged.length;
    await verify.close();
    if (!intact) {
      await Hive.deleteBoxFromDisk(_archiveNextBox);
      throw StateError('Playback archive verification failed');
    }

    final nextFile = File(nextPath);
    if (!Platform.isWindows) {
      await nextFile.rename(archiveFile.path);
    } else {
      final previous = File('${archiveFile.path}.previous');
      if (previous.existsSync()) await previous.delete();
      if (archiveFile.existsSync()) await archiveFile.rename(previous.path);
      try {
        await nextFile.rename(archiveFile.path);
      } catch (_) {
        if (!archiveFile.existsSync() && previous.existsSync()) {
          await previous.rename(archiveFile.path);
        }
        rethrow;
      }
      if (previous.existsSync()) await previous.delete();
    }
    final nextLock = File(
      '${nextPath.substring(0, nextPath.length - 5)}.lock',
    );
    if (nextLock.existsSync()) await nextLock.delete();
  }

  /// The only full archive traversal, used by an explicit user action.
  static Future<Map<String, dynamic>> loadRawArchive() async {
    if (GStorage.playbackStatsPendingHiveFile.existsSync()) {
      if (_explicitAccess > 0) throw StateError('Playback archive pending during export');
      await archiveIfDue();
    }
    await waitForMaintenance();
    await _healArchiveSwap();
    final historical = <String, dynamic>{};
    if (!GStorage.playbackArchiveHiveFile.existsSync()) return historical;
    // Every value is needed here, so one sequential read of the whole file
    // beats a per-key round trip through a LazyBox. Callers hold the explicit
    // lock, so no rollover has the box open meanwhile.
    final archive = await Hive.openBox<dynamic>(
      _archiveBox,
      compactionStrategy: (_, _) => false,
    );
    try {
      for (final MapEntry(:key, value: data) in archive.toMap().entries) {
        if (data is Map && data.containsKey('_value')) {
          historical[key.toString()] = data['_value'];
        }
      }
    } finally {
      await archive.close();
    }
    return historical;
  }

  /// Called only by expanding Advanced Statistics, never by its parent page.
  static Future<String> advancedJson() async {
    await beginExplicitAccess();
    try {
      final historical = await loadRawArchive();
      final active = PlaybackStatsService.advancedData();
      return await Isolate.run(
        () => const JsonEncoder.withIndent('  ').convert({
          '活动统计': active,
          '历史归档原语': historical,
        }),
      );
    } finally {
      endExplicitAccess();
    }
  }

  /// A user-triggered snapshot; null while nothing has been archived yet.
  static Future<File?> copyArchiveSnapshot(File destination) async {
    await waitForMaintenance();
    await _healArchiveSwap();
    if (!GStorage.playbackArchiveHiveFile.existsSync()) return null;
    return GStorage.playbackArchiveHiveFile.copy(destination.path);
  }

  static Future<void> resetArchive() async {
    await beginExplicitAccess();
    try {
      await Hive.deleteBoxFromDisk(_archiveNextBox);
      final previous = File('${GStorage.playbackArchiveHiveFile.path}.previous');
      if (previous.existsSync()) await previous.delete();
      if (GStorage.playbackArchiveHiveFile.existsSync()) {
        await Hive.deleteBoxFromDisk(_archiveBox);
      }
      if (GStorage.playbackStatsPendingHiveFile.existsSync()) {
        await Hive.deleteBoxFromDisk('playbackStatsPending');
      }
      await GStorage.markPlaybackArchiveReset();
    } finally {
      endExplicitAccess();
    }
  }
}