import 'dart:io' show Platform;

import 'package:PiliBro/http/constants.dart';
import 'package:PiliBro/utils/device_utils.dart';
import 'package:PiliBro/utils/platform_utils.dart';
import 'package:PiliBro/utils/utils.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/rendering.dart' show Rect;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:share_plus/share_plus.dart';

abstract final class ShareUtils {
  static const _videoPrefix = '${HttpString.baseUrl}/video/';
  static const _bangumiPrefix = '${HttpString.baseUrl}/bangumi/play/';
  static const _shareFooter =
      '\n～来自 PiliBro，无广告、网络路由优化、自动签到的多功能自由B站';

  static bool? _isIpad;

  static Future<bool> get isIpad => !Platform.isIOS
      ? Future<bool>.value(false)
      : _isIpad != null
      ? Future<bool>.value(_isIpad!)
      : DeviceInfoPlugin().iosInfo.then(
          (info) => _isIpad =
              info.model.contains('iPad') || info.model.contains('ipad'),
        );

  static Future<Rect?> get sharePositionOrigin => !Platform.isIOS
      ? Future<Rect?>.value()
      : isIpad.then(
          (v) => v
              ? switch (DeviceUtils.size) {
                  final s => Rect.fromLTRB(0, 0, s.width, s.height * 0.5),
                }
              : null,
        );

  /// [id] 形如 `av123` 或 `BV1xx`；[part] 为分 P 序号（从 1 起）
  static String videoUrl(String id, [int? part]) => part == null
      ? '$_videoPrefix$id'
      : '$_videoPrefix$id?p=$part';

  static String toShortUrl(String url) => url.startsWith(_videoPrefix)
      ? 'https://b23.tv/${url.substring(_videoPrefix.length)}'
      : url.startsWith(_bangumiPrefix)
      ? 'https://b23.tv/${url.substring(_bangumiPrefix.length)}'
      : url;

  /// 「分享视频」文案（移动端唤起系统分享，桌面端直接复制）
  static Future<void> shareVideo(String? title, String? up, String url) =>
      shareText(
        up == null
            ? '$title - ${toShortUrl(url)}$_shareFooter'
            : '$title UP主: $up - ${toShortUrl(url)}$_shareFooter',
      );

  static Future<void> shareText(String text) {
    if (PlatformUtils.isDesktop) {
      Utils.copyText(text);
      return Future<void>.value();
    }
    return _shareMobile(text);
  }

  static Future<void> _shareMobile(String text) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: text,
          sharePositionOrigin: Platform.isIOS
              ? await sharePositionOrigin
              : null,
        ),
      );
    } catch (e) {
      SmartDialog.showToast(e.toString());
    }
  }
}