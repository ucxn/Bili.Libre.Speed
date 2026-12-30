import 'dart:async';
import 'dart:collection';

import 'package:PiliBro/common/widgets/custom_toast.dart'
    show CdnToastStyle, showCdnSwitchToast;
import 'package:PiliBro/http/loading_state.dart';
import 'package:PiliBro/http/video.dart';
import 'package:PiliBro/models/common/rcmd_source.dart';
import 'package:PiliBro/models/home/rcmd/result.dart';
import 'package:PiliBro/models/model_rec_video_item.dart';
import 'package:PiliBro/pages/common/common_list_controller.dart';
import 'package:PiliBro/pages/rcmd/interest_choose.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:PiliBro/utils/utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

/// 混合推荐里的一路仓库。刷新时整批换新实例，迟到的旧请求自然落入旧实例被回收
class _Feed {
  _Feed(this.source, this.weight, this.quota, this.cursor);

  final RcmdSource source;
  final int weight;

  /// 单批里本路应占的份额，库存低于此值即触发后台补货
  final int quota;

  /// App 端翻页游标，Web 端为空
  final RcmdAppCursor? cursor;
  final buffer = Queue<BaseRcmdVideoItemModel>();

  /// 正在途中的请求，保证同一路同时只飞一个
  Future<void>? inflight;

  /// 上一次请求的错误；非空时续页不再让其他好源干等它，恢复成功自动清零
  String? error;

  /// 平滑加权轮转当前值
  int current = 0;

  /// 成功拉取页数，Web 端用作 fresh_idx
  int fetched = 0;

  _Feed fresh() => _Feed(source, weight, quota, cursor)..error = error;
}

class RcmdController extends CommonListController {
  static const _batch = 20;
  static const _firstBatch = 6;

  late bool enableSaveLastData = Pref.enableSaveLastData;
  late List<_Feed> _feeds = _parse(Pref.rcmdSources);
  final _seen = <int>{};

  /// 首屏仅先出一部分时，暂存待补齐的仓库批次与已出条数
  (List<_Feed>, int)? _rest;
  bool _filling = false;
  bool _again = false;
  bool _asking = false;

  int? lastRefreshAt;
  late bool savedRcmdTip = Pref.savedRcmdTip;

  @override
  bool get isEnd => false;

  @override
  void onInit() {
    super.onInit();
    page = 0;
    queryData();
  }

  static List<_Feed> _parse(int sources) {
    var total = 0;
    for (final source in RcmdSource.values) {
      if (sources & source.bit != 0) total += source.weightOf(sources);
    }
    final feeds = <_Feed>[];
    for (final source in RcmdSource.values) {
      if (sources & source.bit == 0) continue;
      final weight = source.weightOf(sources);
      feeds.add(
        _Feed(
          source,
          weight,
          (_batch * weight + total - 1) ~/ total,
          source.app == null ? null : RcmdAppCursor(source.app!),
        ),
      );
    }
    return feeds;
  }

  /// 改推荐来源：存下，首页已打开就按新来源重刷
  static void saveSources(int sources) {
    GStorage.setting.put(SettingBoxKey.rcmdSources, sources);
    if (Get.isRegistered<RcmdController>()) {
      Get.find<RcmdController>()
        .._feeds = _parse(sources)
        ..onRefresh();
    }
  }

  @override
  Future<void> onRefresh() {
    if (_filling) {
      _filling = false;
      isLoading = false;
    } else if (isLoading) {
      _again = true;
      return Future.value();
    }
    page = 0;
    isEnd = false;
    return queryData();
  }

  @override
  Future<void> queryData([bool isRefresh = true]) async {
    if (isLoading) {
      _again |= isRefresh;
      return;
    }
    await super.queryData(isRefresh);
    final rest = _rest;
    _rest = null;
    if (_again) {
      _again = false;
      return onRefresh();
    }
    if (rest != null) unawaited(_fill(rest.$1, rest.$2));
  }

  /// 后台等其余几路到齐，把首屏这一批按权重公平补满
  Future<void> _fill(List<_Feed> feeds, int head) async {
    final inflight = [
      for (final feed in feeds)
        if (feed.error == null) ?feed.inflight,
    ];
    if (inflight.isNotEmpty) {
      isLoading = _filling = true;
      await Future.wait(inflight);
      if (!identical(feeds, _feeds)) return;
      isLoading = _filling = false;
    }

    if (loadingState.value case Success(:final response?)) {
      final extra = _drain(feeds, _batch - head);
      if (extra.isEmpty) return;
      final pos = (lastRefreshAt ?? head).clamp(0, response.length);
      response.insertAll(pos, extra);
      if (lastRefreshAt != null) lastRefreshAt = pos + extra.length;
      loadingState.refresh();
    }
  }

  @override
  Future<LoadingState> customGetData() async {
    try {
      return await _loadRcmd();
    } catch (e, s) {
      _toast(e);
      Utils.reportError(e, s);
      return Error('推荐加载失败：$e');
    }
  }

  Future<LoadingState> _loadRcmd() async {
    if (_feeds.length == 1) {
      return switch (await _fetch(_feeds.first, page)) {
        Success(:final response) => Success(
          List<BaseRcmdVideoItemModel>.of(response),
        ),
        final other => other,
      };
    }

    final List<_Feed> feeds;
    final bool cold = page == 0;
    if (cold) {
      feeds = _feeds = [for (final feed in _feeds) feed.fresh()];
      _seen.clear();
      await _fastest(feeds);
    } else {
      feeds = _feeds;
      List<Future<void>>? waits;
      var anyBuffered = false;
      for (final feed in feeds) {
        if (feed.buffer.length < feed.quota) _kick(feed);
        if (feed.buffer.isNotEmpty) {
          anyBuffered = true;
        } else if (feed.error == null) {
          if (feed.inflight case final task?) (waits ??= []).add(task);
        }
      }
      if (waits == null && !anyBuffered) {
        for (final feed in feeds) {
          if (feed.inflight case final task?) (waits ??= []).add(task);
        }
      }
      if (waits != null) await Future.wait(waits);
    }

    final partial =
        cold &&
        feeds.any((feed) => feed.error == null && feed.inflight != null);
    final list = _drain(feeds, partial ? _firstBatch : _batch);
    if (list.isEmpty) {
      for (final feed in feeds) {
        if (feed.error case final error?) return Error(error);
      }
    } else if (partial) {
      _rest = (feeds, list.length);
    }
    return Success(list);
  }

  /// 全部源并行出发，任意一路带货回来立刻放行；全军覆没也放行
  Future<void> _fastest(List<_Feed> feeds) {
    final done = Completer<void>();
    var left = feeds.length;
    for (final feed in feeds) {
      _kick(feed).then((_) {
        if (!done.isCompleted && (feed.buffer.isNotEmpty || --left == 0)) {
          done.complete();
        }
      });
    }
    return done.future;
  }

  Future<void> _kick(_Feed feed) => feed.inflight ??= _load(feed);

  Future<void> _load(_Feed feed) async {
    String? error;
    try {
      switch (await _fetch(feed, feed.fetched)) {
        case Success(:final response):
          feed
            ..buffer.addAll(response)
            ..fetched += 1;
        case Error(:final errMsg):
          error = errMsg ?? '加载失败';
        case final other:
          error = '$other';
      }
    } catch (e, s) {
      error = '$e';
      Utils.reportError(e, s);
    }
    // 仅在由好变坏时弹一次提示，避免后续反复刷屏
    if (error != null && feed.error == null) _toast(error);
    feed
      ..error = error
      ..inflight = null;
  }

  static void _toast(Object error) => showCdnSwitchToast(
    '推荐出错：$error',
    style: CdnToastStyle.error,
    displayTime: const Duration(seconds: 5),
  );

  Future<LoadingState<List<BaseRcmdVideoItemModel>>> _fetch(
    _Feed feed,
    int n,
  ) async {
    final cursor = feed.cursor;
    if (cursor == null) {
      return VideoHttp.rcmdVideoList(
        freshIdx: n,
        desktop: feed.source == .desktop,
      );
    }
    final res = await VideoHttp.rcmdVideoListApp(
      cursor,
      refresh: n == 0,
      keepOld: enableSaveLastData,
    );
    if (cursor.interestChoose case final choose?) {
      cursor.interestChoose = null;
      // 留一份，设置里「再次进行 OOBE」时直接拿来弹
      GStorage.localCache.put(LocalCacheKey.rcmdInterestChoose, choose);
      _askInterest(cursor, choose);
    }
    return res;
  }

  /// 平滑加权轮转：有货的各路加上自身权重，最大者出牌并减去本轮总权重
  List<BaseRcmdVideoItemModel> _drain(List<_Feed> feeds, int limit) {
    final list = <BaseRcmdVideoItemModel>[];
    while (list.length < limit) {
      _Feed? next;
      var total = 0;
      for (final feed in feeds) {
        if (feed.buffer.isEmpty) continue;
        feed.current += feed.weight;
        total += feed.weight;
        if (next == null || feed.current > next.current) next = feed;
      }
      if (next == null) break;
      next.current -= total;
      final item = next.buffer.removeFirst();
      if (item.aid == null || _seen.add(item.aid!)) list.add(item);
    }
    return list;
  }

  void _askInterest(RcmdAppCursor cursor, Map<String, dynamic> choose) {
    if (_asking) return;
    if (Get.context case final context?) {
      _asking = true;
      showInterestChoose(context, choose)
          .then((interest) {
            if (interest == null) return;
            GStorage.setting.put(SettingBoxKey.rcmdInterestDone, true);
            // 跳过时返回空表
            if (interest.isEmpty) return;
            cursor.interest = interest;
            onRefresh();
          })
          .whenComplete(() => _asking = false);
    }
  }

  /// 重新选择兴趣：以新设备、未登录的身份请求一次推荐，拿新用户才有的兴趣选择
  /// 当场弹，选完带着结果用自己的身份重刷 App 推荐；拿不到就用存过的那份。
  static Future<void> redoInterest() async {
    GStorage.setting.put(SettingBoxKey.rcmdInterestDone, false);
    final controller = Get.isRegistered<RcmdController>()
        ? Get.find<RcmdController>()
        : null;
    final cursor = controller?._feeds
        .map((feed) => feed.cursor)
        .nonNulls
        .firstOrNull;
    if (controller == null || cursor == null) {
      SmartDialog.showToast(
        controller == null
            ? '已重置，下次 App 推荐下发兴趣选择时会弹出'
            : '兴趣偏好只对 App 推荐生效，请先勾选手机或平板推荐',
      );
      return;
    }
    SmartDialog.showLoading(msg: '获取兴趣选择');
    final probe = RcmdAppCursor(cursor.app);
    await VideoHttp.rcmdVideoListApp(
      probe,
      refresh: true,
      keepOld: false,
      newDevice: true,
    );
    SmartDialog.dismiss();
    final choose =
        probe.interestChoose ??
        GStorage.localCache.get(LocalCacheKey.rcmdInterestChoose);
    if (choose is! Map) {
      SmartDialog.showToast('没拿到兴趣选择，已重置，下次 App 推荐下发时会弹出');
      return;
    }
    if (probe.interestChoose != null) {
      GStorage.localCache.put(LocalCacheKey.rcmdInterestChoose, choose);
    }
    controller._askInterest(cursor, Map<String, dynamic>.from(choose));
  }

  @override
  bool handleError(String? errMsg) {
    if (!enableSaveLastData || loadingState.value is! Success) return false;
    page = 1; // 旧内容还在，下次上滑接着往后翻
    return true;
  }

  @override
  void handleListResponse(List dataList) {
    if (!enableSaveLastData || page != 0) return;
    if (loadingState.value case Success(:final response?)
        when response.isNotEmpty) {
      if (savedRcmdTip) lastRefreshAt = dataList.length;
      dataList.addAll(response.length > 200 ? response.take(50) : response);
    }
  }
}