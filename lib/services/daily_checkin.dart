import 'dart:convert' show utf8;

import 'package:PiliBro/http/api.dart';
import 'package:PiliBro/http/browser_ua.dart';
import 'package:PiliBro/http/constants.dart';
import 'package:PiliBro/http/init.dart';
import 'package:PiliBro/http/video.dart';
import 'package:PiliBro/utils/accounts.dart';
import 'package:PiliBro/utils/accounts/account.dart';
import 'package:PiliBro/utils/bili_device.dart';
import 'package:PiliBro/utils/id_utils.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:PiliBro/utils/utils.dart';
import 'package:crypto/crypto.dart' show sha1;
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

abstract final class DailyCheckin {
  static bool get _vip => Pref.userInfoCache?.vipStatus == 1;

  static Options _form([Map<String, String>? headers]) => Options(
    contentType: Headers.formUrlEncodedContentType,
    headers: headers,
    extra: {'account': Accounts.main},
  );

  static const _comics = [
    (28616, 492793),
    (29665, 570343),
    (28455, 529969),
    (28509, 485290),
    (27652, 401045),
    (26985, 359465),
    (26405, 366704),
    (28390, 481060),
  ];

  static void onNewDay(int day) {
    if (!Accounts.main.isLogin) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _report([
        if (Pref.mangaCheckin) ...[_manga(), _mangaRead(_comics[day & 7])],
        _share(),
        if (_vip) _vipPoints(),
        if (Pref.silver2coin) _silver2coin(),
      ]);
      _dailyWatch().then((_) async {
        if (!_vip) return;
        final err = await _vipExp();
        if (err != null) SmartDialog.showToast(err);
      });
    });
  }

  static Future<String?> _dailyWatch() async {
    final video = (await VideoHttp.videoIntro(bvid: 'BV19ZpB64E6D')).data;
    final base = <String, dynamic>{
      'session': sha1
          .convert(
            utf8.encode(
              '${BiliDevice.buvid}${DateTime.now().millisecondsSinceEpoch}'
              '${Utils.random.nextInt(1 << 30)}',
            ),
          )
          .toString(),
      'mid': Accounts.main.mid,
      'aid': IdUtils.bv2av('BV19ZpB64E6D'),
      'cid': video.cid!,
      'type': 3,
      'sub_type': 0,
      'quality': 0,
      'video_duration': video.duration,
      'play_type': 1,
      'network_type': 1,
      'play_status': 0,
      'user_status': 0,
      'auto_play': 0,
      'play_mode': 1,
      'is_auto_qn': 1,
      'cur_language': '',
      'oaid': '',
      'from': 7,
      'from_spmid': 'tm.recommend.0.0',
      'spmid': 'united.player-video-detail.0.0',
      'extra': '{"from_outer_spmid":"tm.recommend.0.0"}',
    };
    final startTs = switch (
      (await VideoHttp.heartBeatMobile(
        Accounts.main.app,
        Accounts.main as LoginAccount,
        Accounts.main.accessKey!,
        {
          ...base,
          'start_ts': 0,
          'total_time': 0,
          'paused_time': 0,
          'played_time': 0,
          'last_play_progress_time': 0,
          'max_play_progress_time': 0,
          'actual_played_time': 0,
          'list_play_time': 0,
          'miniplayer_play_time': 0,
        },
      )).data
    ) {
      {'data': {'ts': final ts}} => ts,
      _ => 0,
    };
    await Future<void>.delayed(const Duration(seconds: 8));
    await VideoHttp.heartBeatMobile(
      Accounts.main.app,
      Accounts.main as LoginAccount,
      Accounts.main.accessKey!,
      {
        ...base,
        'start_ts': startTs,
        'total_time': 8,
        'paused_time': 0,
        'played_time': 8,
        'last_play_progress_time': 120,
        'max_play_progress_time': 120,
        'actual_played_time': 8,
        'list_play_time': 0,
        'miniplayer_play_time': 0,
      },
    );
    return null;
  }

  static Future<void> _report(List<Future<String?>> tasks) async {
    final failed = (await Future.wait(tasks)).nonNulls;
    SmartDialog.showToast(
      failed.isEmpty ? '今日签到全部完成，经验已到账' : failed.join('\n'),
    );
  }

  static final _done = RegExp(
    '已签|重复|duplicate|already|余额不足',
    caseSensitive: false,
  );

  // 返回 null 表示成功或今天已做过，否则是给人看的失败原因
  static String? _check(String name, Response res, [int? doneCode]) {
    final data = res.data;
    final code = data is Map ? data['code'] : null;
    final msg = data is Map ? '${data['message'] ?? data['msg'] ?? ''}' : '';
    // 漫画的 Twirp 接口出错必回 4xx/5xx 与字符串 code，2xx 且无错误 code/msg 即成功
    if (code == 0 ||
        (doneCode != null && code == doneCode) ||
        msg.contains(_done) ||
        (code == null &&
            msg.isEmpty &&
            res.statusCode != null &&
            res.statusCode! >= 200 &&
            res.statusCode! < 300)) {
      return null;
    }
    return '$name失败：${code ?? ''} $msg';
  }

  static Future<String?> _manga() async => _check(
    '漫画签到',
    await Request().post(
      'https://manga.bilibili.com/twirp/activity.v1.Activity/ClockIn',
      queryParameters: {'platform': 'android'},
      options: _form()
        ..validateStatus = (status) =>
            status != null && (status >= 200 && status < 300 || status == 400),
    ),
  );

  static Future<String?> _mangaRead((int, int) comic) async => _check(
    '漫画阅读',
    await Request().post(
      'https://manga.bilibili.com/twirp/bookshelf.v1.Bookshelf/AddHistory',
      queryParameters: {
        'platform': 'android',
        'comic_id': comic.$1,
        'ep_id': comic.$2,
      },
      options: _form(),
    ),
  );

  static Future<String?> _silver2coin() async => _check(
    '银瓜子换硬币',
    await Request().post(
      '${HttpString.liveBaseUrl}/xlive/revenue/v1/wallet/silver2coin',
      data: {'csrf': Accounts.main.csrf, 'csrf_token': Accounts.main.csrf},
      options: _form(),
    ),
  );

  static Future<String?> _vipPoints() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    return _check(
      '大会员积分签到',
      await Request().post(
        '/pgc/activity/score/task/sign2',
        queryParameters: {
          'mobi_app': 'android',
          'platform': 'android',
          'csrf': Accounts.main.csrf,
        },
        data: {'device': 'phone', 't': now, 'ts': now ~/ 1000},
        options: _form({
          'referer': 'https://big.bilibili.com/mobile/bigPoint/task',
        }),
      ),
    );
  }

  static Future<String?> _share() async => _check(
    '分享视频',
    await Request().post(
      '/x/web-interface/share/add',
      data: {'bvid': 'BV1PtR7B8ECC', 'csrf': Accounts.main.csrf, 'source': 'web_normal'},
      options: _form(),
    ),
  );

  // 与「我的」页手动领取同一个请求；69198：今天已领过
  static Future<String?> _vipExp() async => _check(
    '大会员每日经验',
    await Request().post(
      Api.vipExpAdd,
      queryParameters: {'mid': Accounts.main.mid, 'csrf': Accounts.main.csrf},
      options: _form({
        'origin': 'https://www.bilibili.com',
        'referer': 'https://www.bilibili.com/video/BV1PtR7B8ECC',
        'user-agent': BrowserUa.pc,
      }),
    ),
    69198,
  );
}