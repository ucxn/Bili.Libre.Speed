// Adapted from pakku.js (https://github.com/xmcp/pakku.js)
// Uses a copied dictionary derived from
// pakkujs/similarity/repo-cpp/src/pinyin_dict.txt.

import 'dart:collection';
import 'dart:io' show File;
import 'dart:typed_data';

class DanmakuPinyinEncoder {
  // The dictionary is parsed eagerly so encode() can stay synchronous inside
  // the merge hot loop.
  DanmakuPinyinEncoder.withDictionaryContent(String content) {
    _load(content);
  }

  factory DanmakuPinyinEncoder.fromFileSystem() {
    return DanmakuPinyinEncoder.withDictionaryContent(
      File(_assetPath).readAsStringSync(),
    );
  }

  static const String _assetPath = 'assets/danmaku_merge/pinyin_dict.txt';
  static const int _tokenBase = 0xE000;
  static const int _tableMin = 0x4E00;
  static const int _tableSize = 0x9FA0 - 0x4E00 + 1;

  static String get assetPath => _assetPath;

  final Map<String, List<int>> _cache = HashMap<String, List<int>>();
  final Uint16List _table = Uint16List(_tableSize);

  List<int> encode(String text) {
    return _cache.putIfAbsent(text, () {
      // Adapted from pakku's pinyin token strategy: map Hanzi to lightweight
      // private-use tokens and lowercase ASCII for mixed-language matching.
      final tokens = <int>[];
      for (final rune in text.runes) {
        final idx = rune - _tableMin;
        if (idx >= 0 && idx < _tableSize) {
          final packed = _table[idx];
          if (packed != 0) {
            tokens.add(_tokenBase + (packed & 0xFF));
            final secondary = packed >> 8;
            if (secondary != 0) {
              tokens.add(_tokenBase + secondary);
            }
            continue;
          }
        }
        tokens.add((rune >= 0x41 && rune <= 0x5A) ? (rune | 32) : rune);
      }
      return tokens;
    });
  }

  void _load(String content) {
    final lineRe = RegExp(r'^\{0x([0-9a-fA-F]+), \{(\d+), (\d+)\}\},?$');
    for (final rawLine in content.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) {
        continue;
      }
      final match = lineRe.firstMatch(line);
      if (match == null) {
        continue;
      }
      final idx = int.parse(match.group(1)!, radix: 16) - _tableMin;
      if (idx >= 0 && idx < _tableSize) {
        final primary = int.parse(match.group(2)!);
        final secondary = int.parse(match.group(3)!);
        _table[idx] = primary | (secondary << 8);
      }
    }
  }
}
