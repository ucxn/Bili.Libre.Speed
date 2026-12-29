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

/// 混合推荐里的一端：缓冲区不足一批时才再请求
class _Feed {
  _Feed(this.source, this.weight)
    : cursor = source.app == null ? null : RcmdAppCursor(source.app!);

  final RcmdSource source;
  final int weight;

  /// App 端的翻页游标，Web 端为空
  final RcmdAppCursor? cursor;
  final buffer = Queue<BaseRcmdVideoItemModel>();

  /// 正在飞行中的请求，避免同一路重复并发拉取
  Future<LoadingState<List<BaseRcmdVideoItemModel>>>? inflight;

  /// 平滑加权轮转的当前值
  int current = 0;

  /// 本轮刷新后请求过几次，Web 端当作 fresh_idx
  int fetched = 0;
}

class RcmdController extends CommonListController {
  late bool enableSaveLastData = Pref.enableSaveLastData;
  late List<_Feed> _feeds = _parse(Pref.rcmdSources);

  // 混合推荐每批条数、首屏起跑门槛与跨页去重
  static const _batch = 20;
  static const _minReady = 8;
  final _seen = <int>{};
  int _gen = 0;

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

  static List<_Feed> _parse(int sources) => [
    for (final source in RcmdSource.values)
      if (sources & source.bit != 0) _Feed(source, source.weightOf(sources)),
  ];

  /// 改推荐来源：存下，首页已打开就按新来源重刷
  static void saveSources(int sources) {
    GStorage.setting.put(SettingBoxKey.rcmdSources, sources);
    if (Get.isRegistered<RcmdController>()) {
      Get.find<RcmdController>()
        .._feeds = _parse(sources)
        ..onRefresh();
    }
  }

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

  bool _asking = false;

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
  /// 已完成标记先清掉，之后服务端再下发时还会再问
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
  Future<LoadingState> customGetData() async {
    try {
      return await _loadRcmd();
    } catch (e, s) {
      showCdnSwitchToast(
        '推荐出错：$e',
        style: CdnToastStyle.error,
        displayTime: const Duration(seconds: 5),
      );
      Utils.reportError(e, s);
      return Error('推荐加载失败：$e');
    }
  }

  Future<LoadingState<List<BaseRcmdVideoItemModel>>> _kick(
    _Feed feed,
    int gen,
  ) {
    late final Future<LoadingState<List<BaseRcmdVideoItemModel>>> task;
    task = _fetch(feed, feed.fetched)
        .onError<Object>((e, s) {
          showCdnSwitchToast(
            '推荐出错：$e',
            style: CdnToastStyle.error,
            displayTime: const Duration(seconds: 5),
          );
          Utils.reportError(e, s);
          return Error('$e');
        })
        .then((res) {
          if (gen == _gen) {
            if (identical(feed.inflight, task)) feed.inflight = null;
            if (res case Success(:final response)) {
              feed
                ..buffer.addAll(response)
                ..fetched += 1;
            }
          }
          return res;
        });
    return feed.inflight = task;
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
    final gen = page == 0 ? ++_gen : _gen;
    if (page == 0) {
      _seen.clear();
      for (final feed in _feeds) {
        feed
          ..buffer.clear()
          ..inflight = null
          ..current = 0
          ..fetched = 0;
      }
    }
    // 只为余量低于本批权重份额且未在请求中的端补货，不阻塞已有库存
    final totalWeight = _feeds.fold(0, (sum, f) => sum + f.weight);
    var buffered = 0;
    final pending = <Future<LoadingState<List<BaseRcmdVideoItemModel>>>>[];
    for (final feed in _feeds) {
      buffered += feed.buffer.length;
      final quota = (_batch * feed.weight + totalWeight - 1) ~/ totalWeight;
      if (feed.buffer.length < quota) {
        pending.add(feed.inflight ?? _kick(feed, gen));
      } else if (feed.inflight case final task?) {
        pending.add(task);
      }
    }
    // 库存不足首屏时只等最快一路有货即上屏，其余各路后台继续进池
    LoadingState? error;
    if (buffered < _minReady && pending.isNotEmpty) {
      final done = Completer<void>();
      var left = pending.length;
      for (final task in pending) {
        task.then((res) {
          if (res case Success(:final response)) {
            if (response.isNotEmpty && !done.isCompleted) done.complete();
          } else {
            error ??= res;
          }
          if (--left == 0 && !done.isCompleted) done.complete();
        });
      }
      await done.future;
    }
    // 平滑加权轮转：每出一张，有货的各端加上自己的权重，最大的出牌并减去这些权重之和
    final list = <BaseRcmdVideoItemModel>[];
    while (list.length < _batch) {
      _Feed? next;
      var total = 0;
      for (final feed in _feeds) {
        if (feed.buffer.isEmpty) continue;
        feed.current += feed.weight;
        total += feed.weight;
        if (next == null || feed.current > next.current) next = feed;
      }
      if (next == null) break;
      next.current -= total;
      final item = next.buffer.removeFirst();
      if (_seen.add(item.aid ?? 0)) list.add(item);
    }
    if (list.isEmpty && error != null) return error!;
    return Success(list);
  }

  @override
  bool handleError(String? errMsg) {
    if (!enableSaveLastData || loadingState.value is! Success) return false;
    page = 1; // 旧内容还在，下次上滑接着往后翻
    return true;
  }

  @override
  void handleListResponse(List dataList) {
    if (enableSaveLastData && page == 0) {
      if (loadingState.value case Success(:final response)) {
        if (response != null && response.isNotEmpty) {
          if (savedRcmdTip) {
            lastRefreshAt = dataList.length;
          }
          if (response.length > 200) {
            dataList.addAll(response.take(50));
          } else {
            dataList.addAll(response);
          }
        }
      }
    }
  }

  @override
  Future<void> onRefresh() {
    page = 0;
    isEnd = false;
    return queryData();
  }
}