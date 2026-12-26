import 'dart:async' show StreamSubscription, unawaited;
import 'dart:collection';
import 'dart:io' show File;
import 'dart:math' show log;
import 'dart:typed_data' show Uint8List;

import 'package:PiliBro/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliBro/grpc/dm.dart';
import 'package:PiliBro/http/loading_state.dart';
import 'package:PiliBro/plugin/pl_player/controller.dart';
import 'package:PiliBro/plugin/pl_player/models/data_source.dart';
import 'package:PiliBro/utils/accounts.dart';
import 'package:PiliBro/utils/danmaku_merge/models.dart';
import 'package:PiliBro/utils/danmaku_merge/worker_client.dart';
import 'package:PiliBro/utils/path_utils.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:PiliBro/utils/utils.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as path;

List<DanmakuElem> _decodeDmSegMobileElems(Uint8List bytes) =>
    DmSegMobileReply.fromBuffer(bytes).elems;

class PlDanmakuController {
  PlDanmakuController(
    this._cid,
    this._plPlayerController,
    this._isFileSource,
  ) : _mergeDanmaku = _plPlayerController.mergeDanmaku {
    if (_mergeDanmaku) {
      unawaited(
        _mergeWorker.warmUp(
          preloadPinyin:
              Pref.mergeDanmakuUsePinyin && Pref.mergeDanmakuMaxDistance > 0,
        ),
      );
      if (!_isFileSource) {
        _durationSub = _plPlayerController.duration.listen(_onDurationChanged);
      }
    }
  }

  final int _cid;
  final PlPlayerController _plPlayerController;
  final bool _mergeDanmaku;
  final bool _isFileSource;

  late final _isLogin = Accounts.main.isLogin;

  final Map<int, List<DanmakuElem>> _dmSegMap = HashMap();
  // 已请求的段落标记
  late final Set<int> _requestedSeg = HashSet();

  static const int segmentLength = 360000;
  int _segmentIndex = -1;
  int _segmentStartBucket = 0;
  int _segmentEndBucket = 0;

  // 以下仅在开启合并弹幕时使用，关闭时一个都不会被创建
  late final _rawSeg = HashMap<int, List<DanmakuElem>>();
  late final _pendingTail = HashMap<int, List<DanmakuElem>>();
  late final _earlyMerged = HashSet<int>();
  late final _mergedSeg = HashSet<int>();
  late final _mergingSeg = HashSet<int>();
  StreamSubscription<int>? _durationSub;
  late final int _workerOwnerId = DanmakuMergeWorkerClient.nextOwnerId();
  late final _mergeWorker = DanmakuMergeWorkerClient.shared(
    rootBundle.loadString,
  );
  late final _mergeWindowMs = Pref.mergeDanmakuWindowSeconds * 1000;
  late final _mergeConfig = DanmakuMergeConfig(
    enabled: true,
    windowMs: _mergeWindowMs,
    maxDistance: Pref.mergeDanmakuMaxDistance,
    maxCosine: Pref.mergeDanmakuMaxCosine,
    representativePercent: Pref.mergeDanmakuRepresentativePercent,
    usePinyin: Pref.mergeDanmakuUsePinyin,
    crossMode: Pref.mergeDanmakuCrossMode,
    skipSubtitle: Pref.mergeDanmakuSkipSubtitle,
    skipAdvanced: Pref.mergeDanmakuSkipAdvanced,
    skipBottom: Pref.mergeDanmakuSkipBottom,
  );
  // 字号 = 15 * log(count) / log(底)，count 超过门槛才放大，15 即全局基准字号
  late final bool _enlarge = Pref.danmakuEnlarge;
  late final int _enlargeThreshold = Pref.danmakuEnlargeThreshold;
  late final double _enlargeK = 15 / log(Pref.danmakuEnlargeLogBase);
  bool _disposed = false;

  void dispose() {
    _disposed = true;
    _durationSub?.cancel();
    _durationSub = null;
    if (_mergeDanmaku) {
      _mergeWorker.cancelOwner(_workerOwnerId);
      _rawSeg.clear();
      _pendingTail.clear();
      _earlyMerged.clear();
      _mergedSeg.clear();
      _mergingSeg.clear();
    }
    _dmSegMap.clear();
    _requestedSeg.clear();
  }

  void _onDurationChanged(int durationSeconds) {
    if (_disposed || durationSeconds <= 0) return;
    final last = _lastSegment;
    if (last == null || _mergedSeg.contains(last)) return;
    if (_rawSeg.containsKey(last) || _pendingTail.containsKey(last)) {
      unawaited(_mergeSegment(last));
    }
  }

  Future<void> queryDanmaku(int segmentIndex) async {
    if (_isFileSource || _disposed) {
      return;
    }
    if (_requestedSeg.contains(segmentIndex)) {
      return;
    }
    _requestedSeg.add(segmentIndex);
    final res = await DmGrpc.dmSegMobile(
      cid: _cid,
      segmentIndex: segmentIndex + 1,
    );

    if (res case Success(:final response)) {
      if (response.state == 1) {
        _plPlayerController.dmState.add(_cid);
      }
      if (_mergeDanmaku) {
        _storeRaw(segmentIndex, response.elems);
      } else {
        handleDanmaku(response.elems);
      }
    } else {
      // 后继段拿不到时，前一段不再等它，直接合并尾窗
      if (_mergeDanmaku && segmentIndex > 0) {
        unawaited(_mergeSegment(segmentIndex - 1, force: true));
      }
      _requestedSeg.remove(segmentIndex);
    }
  }

  int? get _lastSegment {
    final seconds = _plPlayerController.duration.value;
    return seconds > 0 ? (seconds * 1000 - 1) ~/ segmentLength : null;
  }

  bool _canFinalize(int segmentIndex) {
    if (_isFileSource || segmentIndex == _lastSegment) return true;
    final next = segmentIndex + 1;
    return _rawSeg.containsKey(next) ||
        _earlyMerged.contains(next) ||
        _mergedSeg.contains(next);
  }

  void _releaseRawIfUnused(int segmentIndex) {
    if ((_earlyMerged.contains(segmentIndex) ||
            _mergedSeg.contains(segmentIndex)) &&
        (segmentIndex == 0 || _mergedSeg.contains(segmentIndex - 1))) {
      _rawSeg.remove(segmentIndex);
    }
  }

  // 合并一段时前段立即发射，仅尾窗等后继段就绪后再合并；
  // 空段也要入表：它是"后继已就绪"的信号
  void _storeRaw(int segmentIndex, List<DanmakuElem> elems) {
    if (_disposed) return;
    if (_isLogin) {
      final midHash = _plPlayerController.midHash;
      for (final element in elems) {
        element.isSelf = element.midHash == midHash;
      }
    }
    _rawSeg[segmentIndex] = elems;
    if (segmentIndex > 0) {
      unawaited(_mergeSegment(segmentIndex - 1));
    }
    unawaited(_mergeSegment(segmentIndex));
  }

  Future<void> _mergeSegment(int segmentIndex, {bool force = false}) async {
    if (_disposed ||
        _mergedSeg.contains(segmentIndex) ||
        _mergingSeg.contains(segmentIndex)) {
      return;
    }

    final finalize = force || _canFinalize(segmentIndex);
    final List<DanmakuElem>? source;
    final int? cutoffProgress;
    if (_earlyMerged.contains(segmentIndex)) {
      if (!finalize) return;
      source = _pendingTail[segmentIndex];
      cutoffProgress = null;
    } else {
      source = _rawSeg[segmentIndex];
      if (source == null) return;
      if (source.isEmpty) {
        _mergedSeg.add(segmentIndex);
        _releaseRawIfUnused(segmentIndex);
        return;
      }
      if (finalize) {
        cutoffProgress = null;
      } else {
        var lastProgress = 0;
        for (final element in source) {
          if (element.progress > lastProgress) lastProgress = element.progress;
        }
        final cutoff = lastProgress - _mergeWindowMs;
        if (cutoff <= 0) return;
        cutoffProgress = cutoff;
      }
    }

    if (source == null || source.isEmpty) {
      _pendingTail.remove(segmentIndex);
      _mergedSeg.add(segmentIndex);
      _releaseRawIfUnused(segmentIndex);
      return;
    }

    _mergingSeg.add(segmentIndex);
    final next = cutoffProgress == null ? _rawSeg[segmentIndex + 1] : null;
    List<DanmakuElem> nextPrefix = const [];
    if (next != null && next.isNotEmpty) {
      var lastProgress = 0;
      for (final element in source) {
        if (element.progress > lastProgress) lastProgress = element.progress;
      }
      final prefixEnd = lastProgress + _mergeWindowMs;
      nextPrefix = next
          .where((e) => e.progress < prefixEnd)
          .toList(growable: false);
    }

    try {
      final output = await _mergeWorker.mergeSegmentWithCutoff(
        segmentIndex: segmentIndex,
        config: _mergeConfig,
        currentSegment: source,
        nextSegmentPrefix: nextPrefix,
        cutoffProgress: cutoffProgress,
        ownerId: _workerOwnerId,
      );
      if (_disposed) return;
      handleDanmaku(output.merged);
      if (cutoffProgress != null && output.deferredTail.isNotEmpty) {
        _pendingTail[segmentIndex] = output.deferredTail;
        _earlyMerged.add(segmentIndex);
        _releaseRawIfUnused(segmentIndex);
      } else {
        _pendingTail.remove(segmentIndex);
        _mergedSeg.add(segmentIndex);
        _releaseRawIfUnused(segmentIndex);
        _releaseRawIfUnused(segmentIndex + 1);
      }
    } catch (e, s) {
      if (_disposed) return;
      Utils.reportError(e, s);
      handleDanmaku(source);
      _pendingTail.remove(segmentIndex);
      _mergedSeg.add(segmentIndex);
      _releaseRawIfUnused(segmentIndex);
      _releaseRawIfUnused(segmentIndex + 1);
    } finally {
      _mergingSeg.remove(segmentIndex);
    }

    if (!_disposed &&
        !_mergedSeg.contains(segmentIndex) &&
        _canFinalize(segmentIndex)) {
      unawaited(_mergeSegment(segmentIndex));
    }
  }

  void handleDanmaku(List<DanmakuElem> elems) {
    if (elems.isEmpty) return;

    final filters = _plPlayerController.filters;
    final shouldFilter = filters.count != 0;
    for (final element in elems) {
      if (_isLogin && !_mergeDanmaku) {
        element.isSelf = element.midHash == _plPlayerController.midHash;
      }

      if (!element.isSelf && shouldFilter && filters.remove(element)) {
        continue;
      }

      if (_mergeDanmaku && element.count > 1) {
        element.fontsize = _enlarge && element.count > _enlargeThreshold
            ? (log(element.count) * _enlargeK).round()
            : 15;
      }

      final int pos = element.progress >> 7; //每128ms存储一次
      (_dmSegMap[pos] ??= []).add(element);
    }
  }

  List<DanmakuElem>? getCurrentDanmakuAtBucket(int bucket) {
    if (_isFileSource) {
      initFileDmIfNeeded();
    } else {
      if (bucket < _segmentStartBucket || bucket >= _segmentEndBucket) {
        _segmentIndex = (bucket << 7) ~/ segmentLength;
        final segStartMs = _segmentIndex * segmentLength;
        _segmentStartBucket = (segStartMs + 127) >> 7;
        _segmentEndBucket = (segStartMs + segmentLength + 127) >> 7;
        if (_mergeDanmaku) {
          final last = _lastSegment;
          for (var i = _segmentIndex; i <= _segmentIndex + 1; i++) {
            if (last == null || i <= last) unawaited(queryDanmaku(i));
          }
        }
      }
      if (!_requestedSeg.contains(_segmentIndex)) {
        queryDanmaku(_segmentIndex);
        return null;
      }
    }
    return _dmSegMap[bucket];
  }

  bool _fileDmLoaded = false;

  void initFileDmIfNeeded() {
    if (_fileDmLoaded) return;
    _fileDmLoaded = true;
    _initFileDm();
  }

  @pragma('vm:notify-debugger-on-exception')
  Future<void> _initFileDm() async {
    try {
      final file = File(
        path.join(
          (_plPlayerController.dataSource as FileSource).dir,
          PathUtils.danmakuName,
        ),
      );
      if (!file.existsSync()) return;
      final bytes = await file.readAsBytes();
      if (_disposed || bytes.isEmpty) return;
      final elem = bytes.length > 64 * 1024
          ? await compute(_decodeDmSegMobileElems, bytes)
          : _decodeDmSegMobileElems(bytes);
      if (_disposed || elem.isEmpty) return;
      if (_mergeDanmaku) {
        _storeRaw(0, elem);
      } else {
        handleDanmaku(elem);
      }
    } catch (e, s) {
      if (!_disposed) Utils.reportError(e, s);
    }
  }
}