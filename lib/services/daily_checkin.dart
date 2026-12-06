import 'package:PiliBro/http/api.dart';
import 'package:PiliBro/http/browser_ua.dart';
import 'package:PiliBro/http/constants.dart';
import 'package:PiliBro/http/init.dart';
import 'package:PiliBro/http/user.dart';
import 'package:PiliBro/http/video.dart';
import 'package:PiliBro/utils/accounts.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

abstract final class DailyCheckin {
  static bool get _vip =>
      Accounts.main.isLogin && Pref.userInfoCache?.vipStatus == 1;

  static const _bvids = [
    'BV1PtR7B8ECC',
    'BV13K4y1p7tN',
    'BV14t4y1X7Lv',
    'BV1XRWdzxEsn',
    'BV1zZCmYDExc',
    'BV1LZ6yBXESq',
    'BV12woQBwEh7',
    'BV1eZ3wzrEcn',
    'BV1kX4N6xEHT',
    'BV19ZpB64E6D',
  ];

  static String get _bvid {
    try {
      if (Accounts.main.isLogin && Accounts.main.mid > 0) {
        return _bvids[Accounts.main.mid % 10];
      }
    } catch (_) {}
    return 'BV1dp4y1f7HL';
  }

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
    final bvid = _bvid;
    final login = Accounts.main.isLogin;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _report([
        if (login && Pref.mangaCheckin) ...[
          _manga(),
          _mangaRead(_comics[day & 7]),
        ],
        _share(bvid),
        if (_vip) _vipPoints(),
        if (login && Pref.silver2coin) _silver2coin(),
      ], login);
      _dailyWatch(bvid, login);
    });
  }

  static Future<void> _dailyWatch(String bvid, bool login) async {
    final info = (await VideoHttp.videoIntro(bvid: bvid)).data;
    await Request().post(
      Api.heartBeat,
      data: {
        'bvid': bvid,
        'cid': info.cid!,
        'type': 3,
        'played_time': DateTime.now().millisecondsSinceEpoch % 250 + 100,
        'csrf': Accounts.main.csrf,
      },
      options: _form(),
    );
    if (_vip) {
      await Future<void>.delayed(const Duration(seconds: 9));
      final err = await _vipExp(bvid);
      if (err != null) SmartDialog.showToast(err);
    }
    if (login) {
      await Future<void>.delayed(const Duration(seconds: 3));
      await UserHttp.delHistory(
        'archive_${info.aid}',
        account: Accounts.main,
      );
    }
  }

  static Future<void> _report(List<Future<String?>> tasks, bool login) async {
    final failed = (await Future.wait(tasks)).nonNulls;
    if (!login) return;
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

  static Future<String?> _share(String bvid) async => _check(
    '分享视频',
    await Request().post(
      '/x/web-interface/share/add',
      data: {'bvid': bvid, 'csrf': Accounts.main.csrf, 'source': 'web_normal'},
      options: _form(),
    ),
  );

  // 与「我的」页手动领取同一个请求；69198：今天已领过
  static Future<String?> _vipExp(String bvid) async => _check(
    '大会员每日经验',
    await Request().post(
      Api.vipExpAdd,
      queryParameters: {'mid': Accounts.main.mid, 'csrf': Accounts.main.csrf},
      options: _form({
        'origin': 'https://www.bilibili.com',
        'referer': 'https://www.bilibili.com/video/$bvid',
        'user-agent': BrowserUa.pc,
      }),
    ),
    69198,
  );
}