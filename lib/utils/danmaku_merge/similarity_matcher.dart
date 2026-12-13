// Inspired by pakku.js (https://github.com/xmcp/pakku.js)
// Reference: pakkujs/similarity/repo-cpp/src/main.cpp

import 'dart:collection';
import 'dart:typed_data';

import 'package:PiliBro/utils/danmaku_merge/models.dart';

class DanmakuSimilarityMatcher {
  DanmakuSimilarityMatcher({required this.config})
      : _maxDistance = config.maxDistance,
        _doubleMaxDistance = config.maxDistance << 1;

  final DanmakuMergeConfig config;
  final int _maxDistance;
  final int _doubleMaxDistance;

  DanmakuSimilarityMatchResult? match(
    DanmakuMergeCandidate source,
    DanmakuMergeCandidate target,
  ) {
    if (!config.crossMode && source.mode != target.mode) {
      return null;
    }

    final sourceText = source.prepared;
    final targetText = target.prepared;
    final lenSum = sourceText.charLength + targetText.charLength;
    int? charDist;
    if ((sourceText.charLength - targetText.charLength).abs() <= _maxDistance) {
      charDist = _bagDistance(sourceText.charCounts, targetText.charCounts);
      if (_withinDistance(charDist, lenSum)) {
        return DanmakuSimilarityMatchResult(
          reason: DanmakuMergeReason.charDistance,
          distance: charDist,
        );
      }
    }

    if (config.usePinyin &&
        (sourceText.pinyinLength - targetText.pinyinLength).abs() <=
            _maxDistance) {
      final pinyinDist = _bagDistance(
        sourceText.pinyinCounts,
        targetText.pinyinCounts,
      );
      if (_withinDistance(
        pinyinDist,
        sourceText.pinyinLength + targetText.pinyinLength,
      )) {
        return DanmakuSimilarityMatchResult(
          reason: DanmakuMergeReason.pinyinDistance,
          distance: pinyinDist,
        );
      }
    }

    final maxCosine = config.maxCosine;
    if (maxCosine < 101) {
      // pakku's no-common-char guard, reusing the char distance computed
      // above instead of recomputing it.
      final noCommonChar = charDist != null && !(charDist < lenSum);
      if (!noCommonChar) {
        final y = sourceText.gramSelfDot;
        final z = targetText.gramSelfDot;
        if (y != 0 && z != 0) {
          final x = _gramDot(sourceText.gramCounts, targetText.gramCounts);
          if (x != 0) {
            final num = 100 * x * x;
            final den = y * z;
            if (num >= maxCosine * den) {
              return DanmakuSimilarityMatchResult(
                reason: DanmakuMergeReason.cosineDistance,
                distance: num ~/ den,
              );
            }
          }
        }
      }
    }

    return null;
  }

  static List<int> buildGramTokens(List<int> runes) {
    final len = runes.length;
    if (len == 0) {
      return const <int>[];
    }

    final grams = Int64List(len);
    var previous = runes[len - 1];
    for (var i = 0; i < len; i++) {
      final current = runes[i];
      grams[i] = (previous << 21) | current;
      previous = current;
    }
    return grams;
  }

  static HashMap<int, int> countTokens(List<int> tokens) {
    final counts = HashMap<int, int>();
    for (final token in tokens) {
      counts[token] = (counts[token] ?? 0) + 1;
    }
    return counts;
  }

  int charDistance(DanmakuPreparedText source, DanmakuPreparedText target) =>
      _bagDistance(source.charCounts, target.charCounts);

  int pinyinDistance(DanmakuPreparedText source, DanmakuPreparedText target) =>
      _bagDistance(source.pinyinCounts, target.pinyinCounts);

  int cosineSimilarity(
    DanmakuPreparedText source,
    DanmakuPreparedText target,
  ) => _cosineSimilarity(source, target);

  // Adapted from pakku's O(n) bag-distance approximation instead of using a
  // textbook edit distance, to keep matching fast in danmaku-heavy segments.
  bool _withinDistance(int distance, int lenSum) {
    if (_maxDistance == 0) {
      return distance == 0;
    }
    return lenSum < _doubleMaxDistance
        ? (distance << 1) < lenSum
        : !(distance > _maxDistance);
  }

  int _bagDistance(Map<int, int> source, Map<int, int> target) {
    var distance = 0;
    for (final entry in source.entries) {
      distance += (entry.value - (target[entry.key] ?? 0)).abs();
    }
    for (final entry in target.entries) {
      if (!source.containsKey(entry.key)) {
        distance += entry.value;
      }
    }
    return distance;
  }

  int _gramDot(Map<int, int> a, Map<int, int> b) {
    var small = a;
    var large = b;
    if (small.length > large.length) {
      small = b;
      large = a;
    }
    var x = 0;
    for (final entry in small.entries) {
      final other = large[entry.key];
      if (other != null) {
        x += entry.value * other;
      }
    }
    return x;
  }

  int _cosineSimilarity(
    DanmakuPreparedText source,
    DanmakuPreparedText target,
  ) {
    final y = source.gramSelfDot;
    final z = target.gramSelfDot;
    if (y == 0 || z == 0) {
      return 0;
    }
    final x = _gramDot(source.gramCounts, target.gramCounts);
    if (x == 0) {
      return 0;
    }
    return (100 * x * x) ~/ (y * z);
  }
}