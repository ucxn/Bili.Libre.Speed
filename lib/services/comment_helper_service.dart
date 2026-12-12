import 'dart:io' show Platform;

import 'package:PiliBro/pages/main/controller.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

abstract final class CommentHelperService {
  static const uid = 0;
  static const name = '哥哥科技小助手';
  static final avatarAsset = Platform.isAndroid
      ? 'assets/images/logo/launcher/launcher_realoriginalpic.jpg'
      : 'assets/images/logo/desktop/logo_2.jpg';

  static final ValueNotifier<int> revision = ValueNotifier(0);

  static List<Map<String, dynamic>> get records {
    final values = GStorage.commentHelper.values
        .whereType<Map>()
        .map(
          (item) => item.map(
            (key, value) => MapEntry(key.toString(), value),
          ),
        )
        .toList();
    values.sort(
      (a, b) => ((b['detectedAtMs'] as num?) ?? 0).compareTo(
        (a['detectedAtMs'] as num?) ?? 0,
      ),
    );
    return values;
  }

  static Map<String, dynamic>? get latest {
    final values = records;
    return values.isEmpty ? null : values.first;
  }

  static int get unreadCount => GStorage.commentHelper.values
      .where((item) => item is Map && item['unread'] == true)
      .length;

  static Future<void> markAllRead() async {
    var changed = false;
    final box = GStorage.commentHelper;
    for (final key in box.keys) {
      final raw = box.get(key);
      if (raw is Map && raw['unread'] == true) {
        final updated = Map<String, dynamic>.from(raw)..['unread'] = false;
        await box.put(key, updated);
        changed = true;
      }
    }
    if (changed) {
      revision.value++;
      if (Get.isRegistered<MainController>()) {
        Get.find<MainController>().queryUnreadMsg();
      }
    }
  }

  static Future<void> recordHidden({
    required int oid,
    required int type,
    required int rpid,
    required int root,
    required int parent,
    required int sentAtSeconds,
    required int authorUid,
    required String message,
    required List pictures,
    required Object? sourceId,
    required String reason,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await GStorage.commentHelper.put(rpid.toString(), {
      'assistantUid': uid,
      'assistantName': name,
      'status': 'hidden',
      'reason': reason,
      'message': message,
      'pictures': pictures,
      'oid': oid,
      'type': type,
      'rpid': rpid,
      'root': root,
      'parent': parent,
      'authorUid': authorUid,
      'sourceId': sourceId?.toString(),
      'sentAtSeconds': sentAtSeconds,
      'detectedAtMs': now,
      'unread': true,
    });
    revision.value++;
    if (Get.isRegistered<MainController>()) {
      Get.find<MainController>().queryUnreadMsg();
    }
  }
}