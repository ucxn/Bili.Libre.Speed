import 'package:PiliBro/http/api.dart';
import 'package:PiliBro/http/browser_ua.dart';
import 'package:PiliBro/http/constants.dart';
import 'package:PiliBro/http/init.dart';
import 'package:PiliBro/http/loading_state.dart';
import 'package:PiliBro/http/user.dart';
import 'package:PiliBro/http/video.dart';
import 'package:PiliBro/utils/accounts.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

abstract final class DailyCheckin {
  static bool get _vip => Pref.userInfoCache?.vipStatus == 1;

  static Options _form([Map<String, String>? headers]) => Options(
    contentType: Headers.formUrlEncodedContentType,
    headers: {'user-agent': BrowserUa.mob, ...?headers},
    extra: {'account': Accounts.main},);

  static Future<void> _playUrl(String bvid, int cid) async {
    try {
      await VideoHttp.videoUrl(
        bvid: bvid,
        cid: cid,
        qn: 129,
        tryLook: !Accounts.video.isLogin && Pref.p1080,
        videoType: .ugc,
      );
    } catch (_) {}
  }

  static const _comics = [
    (28616, 492793), (29665, 570343), (28455, 529969), (28509, 485290),
    (27652, 401045), (26985, 359465), (26405, 366704), (28390, 481060),];

  static void onNewDay(int day, void Function() markDay) {
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _runDaily(day, markDay),
    );
  }

  static Future<void> _runDaily(int day, void Function() markDay) async {
    await Future<void>.delayed(const Duration(seconds: 3));
    final vip = _vip;
    final activated = await _activateWatch(vip);
    final gap = Future<void>.delayed(const Duration(seconds: 8));
    final failed = <String>[];
    var reached = false; // 至少有一项连上了 B 站
    var lost = false; // 有没做成、下次还要再试的
    Future<void> run(Future<String?> Function() task) async {
      try {
        final err = await task();
        reached = true;
        if (err != null) failed.add(err);
      } catch (_) {
        lost = true;
      }
    }

    for (final task in [
      if (Accounts.main.isLogin && Pref.mangaCheckin) ...[
        _manga,
        () => _mangaRead(_comics[day & 7]),
      ],
      () => _share(day),
      if (vip) _vipPoints,
      if (Pref.silver2coin) _silver2coin,
    ]) {
      await run(task);
    }
    await gap;
    try {
      if (await VideoHttp.videoIntro(bvid: 'BV1LZ6yBXESq',).timeout(const Duration(seconds: 5))
          case Success(:final response) when response.cid != null) {
        await _playUrl('BV1LZ6yBXESq', 35732918037);
        await VideoHttp.clickAndroid2(
          aid: 115989618360675,
          bvid: 'BV1LZ6yBXESq',
          cid: 35732918037,
        );
      }
    } catch (_) {}
    if (vip) {
      if (activated) {
        await Future<void>.delayed(const Duration(seconds: 1));
        await run(_vipExp);
        await Future<void>.delayed(const Duration(seconds: 3));
      } else {
        lost = true;
      }
      try {
        await UserHttp.delHistory(
          'archive_117434824589788',
          account: Accounts.main,
        );
      } catch (_) {}
    }
    if (!reached) return;
    if (!lost) markDay();
    if (lost) failed.add('部分任务没做成，下次打开再试');
    SmartDialog.showToast(failed.isEmpty ? '今日签到完成' : failed.join('\n'));
  }

  static Future<bool> _activateWatch(bool vip) async {
    try {
      if (vip) {
        try {
          await VideoHttp.videoIntro(
            bvid: 'BV19ZpB64E6D',
          ).timeout(const Duration(seconds: 3));
        } catch (_) {}
        await _playUrl('BV19ZpB64E6D', 42718203610);
        await VideoHttp.clickAndroid2(
          aid: 117434824589788,
          bvid: 'BV19ZpB64E6D',
          cid: 42718203610,
        );
        final res = await Request().post(
          Api.heartBeat,
          data: {
            'bvid': 'BV19ZpB64E6D',
            'cid': 42718203610,
            'type': 3,
            'played_time': (DateTime.now().millisecondsSinceEpoch & 255) + 94,
            'csrf': Accounts.main.csrf,
          },
          options: _form(),
        );
        return res.data['code'] == 0;
      }
      await _playUrl('BV1SeEb67Ep1', 38931663468);
      await VideoHttp.clickAndroid2(
        aid: 116708236922363,
        bvid: 'BV1SeEb67Ep1',
        cid: 38931663468,
      );
    } catch (_) {}
    return false;
  }

  static final _done = RegExp(
    '已签|重复|duplicate|already|余额不足|最多能兑换',
    caseSensitive: false,);

  // 返回 null 表示成功或今天已做过，否则是给人看的失败原因
  static String? _check(String name, Response res, [int? doneCode]) {
    if ((res.statusCode ?? -1) < 0) throw '';
    final data = res.data;
    final code = data is Map ? data['code'] : null;
    final msg = data is Map ? '${data['message'] ?? data['msg'] ?? ''}' : '';
    if (code == 0 ||
        (doneCode != null && code == doneCode) ||
        msg.contains(_done)) {
      return null;
    }
    return '$name失败：${code ?? ''} $msg';
  }

  // 漫画是 Twirp 接口：出错时 body 是 {"code":"字符串","msg":"..."}，成功时 body 为空或非对象。
  // 放行所有状态码让 body 原样回来，按协议判断
  static String? _mangaCheck(String name, Response res) {
    final status = res.statusCode ?? -1;
    if (status < 0) throw '';
    final data = res.data;
    if (data is Map && data['code'] is String) {
      final msg = '${data['msg'] ?? ''}';
      return msg.contains(_done) ? null : '$name失败：${data['code']} $msg';
    }
    if (data is Map && data['code'] is int && data['code'] != 0) {
      final msg = '${data['msg'] ?? ''}';
      return msg.contains(_done) ? null : '$name失败：${data['code']} $msg';
    }
    return status > 199 && status < 300 ? null : '$name失败：$status';
  }

  static Future<String?> _manga() async => _mangaCheck(
    '漫画签到',
    await Request().post(
      'https://manga.bilibili.com/twirp/activity.v1.Activity/ClockIn',
      queryParameters: {'platform': 'android'},
      options: _form()..validateStatus = (_) => true,
    ),
  );

  static Future<String?> _mangaRead((int, int) comic) async => _mangaCheck(
    '漫画阅读',
    await Request().post(
      'https://manga.bilibili.com/twirp/bookshelf.v1.Bookshelf/AddHistory',
      queryParameters: {
        'platform': 'android',
        'comic_id': comic.$1,
        'ep_id': comic.$2,
      },
      options: _form()..validateStatus = (_) => true,
    ),
  );

  static Future<String?> _silver2coin() async => _check(
    '银瓜子换硬币',
    await Request().post(
      '${HttpString.liveBaseUrl}/xlive/revenue/v1/wallet/silver2coin',
      data: {'csrf': Accounts.main.csrf, 'csrf_token': Accounts.main.csrf},
      options: _form(),
    ),);

  static Future<String?> _vipPoints() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    return _check(
      '大会员积分签到',
      await Request().post(
        '/pgc/activity/score/task/sign2',
        queryParameters: {
          'mobi_app': 'android',
          'platform': 'android',
          'csrf': Accounts.main.csrf,},
        data: {'device': 'phone', 't': now, 'ts': now ~/ 1000},
        options: _form({
          'referer': 'https://big.bilibili.com/mobile/bigPoint/task',
        }),
      ),
    );
  }

  static Future<String?> _share(int day) async {
    var bvid = day < 3 ? 'BV1gf4y1p7c8' : 'BV1SeEb67Ep1';
    try {
      if (Accounts.main.isLogin) {
        if (Accounts.main.mid > 0) {
          bvid = ['BV1PtR7B8ECC','BV13K4y1p7tN','BV14t4y1X7Lv','BV1XRWdzxEsn','BV1zZCmYDExc',
            'BV1LZ6yBXESq','BV12woQBwEh7','BV1eZ3wzrEcn','BV1kX4N6xEHT','BV19ZpB64E6D',][Accounts.main.mid % 10];
        } else {
          bvid = 'BV1Pe411g7Ti';
        }
      }
    } catch (_) {
      bvid = 'BV1vZwvz7EzE';
    }
    return _check('分享视频',
      await Request().post(
        '/x/web-interface/share/add',
        data: {'bvid': bvid, 'csrf': Accounts.main.csrf, 'source': 'web_normal'},
        options: _form(),),
    );
  }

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