import 'dart:math';

import 'package:canvas_danmaku/danmaku_controller.dart';
import 'package:canvas_danmaku/models/danmaku_content_item.dart';
import 'package:canvas_danmaku/models/danmaku_item.dart';
import 'package:canvas_danmaku/models/danmaku_option.dart';
import 'package:canvas_danmaku/utils/utils.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

class DanmakuScreen<T> extends StatefulWidget {
  // 创建Screen后返回控制器
  final ValueChanged<DanmakuController<T>> createdController;
  final DanmakuOption option;
  final Size size;
  final double opacity;

  const DanmakuScreen({
    super.key,
    required this.createdController,
    required this.option,
    required this.size,
    this.opacity = 1.0,
  });

  @override
  State<DanmakuScreen<T>> createState() => _DanmakuScreenState<T>();
}

class _RepaintNotifier extends ChangeNotifier {
  @pragma("vm:prefer-inline")
  void markNeedsPaint() => notifyListeners();
}

class _DanmakuScreenState<T> extends State<DanmakuScreen<T>>
    with SingleTickerProviderStateMixin {
  /// 视图宽度
  double _viewWidth = 0;
  double _viewHeight = 0;
  double devicePixelRatio = 1;
  double _invDpr = 1.0;

  /// 弹幕配置
  late DanmakuOption _option;
  late double _opacity;
  final Paint _paint = Paint()..filterQuality = FilterQuality.none;

  /// 滚动弹幕
  final _scrollDanmakuItems = <List<DanmakuItem<T>>>[];

  /// 静态弹幕
  final _staticDanmakuItems = <DanmakuItem<T>?>[];

  /// 高级弹幕
  final _specialDanmakuItems = <DanmakuItem<T>>[];

  bool get _hasMoving {
    if (_specialDanmakuItems.isNotEmpty) return true;
    for (var i = 0; i < _scrollDanmakuItems.length; i++) {
      if (_scrollDanmakuItems[i].isNotEmpty) return true;
    }
    return false;
  }

  bool get _isEmpty {
    if (_hasMoving) return false;
    for (var i = 0; i < _staticDanmakuItems.length; i++) {
      if (_staticDanmakuItems[i] != null) return false;
    }
    return true;
  }

  /// 弹幕高度
  double _danmakuHeight = 0;

  /// 弹幕轨道数
  int _trackCount = 0;

  /// 滚动弹幕速度或时长倒数，负号表示固定速度（px/ms），正数表示 1/durationInMilliseconds
  double _scrollVelocityOrDuration = 0;

  late final _random = Random();

  late final Ticker _ticker;
  final _repaint = _RepaintNotifier();
  late final _DanmakuPainter<T> _painter;
  int _currentTick = 0;
  int _lastTick = 0;
  int _lastPaintUs = -1;

  /// 运行状态
  bool _running = true;

  @override
  void initState() {
    super.initState();
    _option = widget.option;
    _opacity = widget.opacity;
    _paint.color = Color.fromARGB((_opacity * 255).round(), 0, 0, 0);
    if (!_option.scrollFixedVelocity) {
      _scrollVelocityOrDuration = 1.0 / _option.durationInMilliseconds;
    }
    DmUtils.updateSelfSendPaint(_option.strokeWidth);

    _danmakuHeight = _textPainter.height;

    _ticker = createTicker(_tick);
    _painter = _DanmakuPainter<T>(this);

    widget.createdController(DanmakuController<T>(
      addDanmaku: _addDanmaku,
      updateOption: _updateOption,
      pause: _pause,
      resume: _resume,
      clear: _clear,
      getOption: () => _option,
      isRunning: () => _running,
      findDanmaku: findDanmaku,
      findSingleDanmaku: findSingleDanmaku,
      getTrackCount: () => _trackCount,
      scrollDanmaku: _scrollDanmakuItems,
      staticDanmaku: _staticDanmakuItems,
      specialDanmaku: _specialDanmakuItems,
    ));

    _init(widget.size);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    DmUtils.fontFamily = DefaultTextStyle.of(context).style.fontFamily;

    final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
    DmUtils.devicePixelRatio = devicePixelRatio;
    if (devicePixelRatio != this.devicePixelRatio) {
      for (var i in _scrollDanmakuItems) {
        for (var e in i) {
          e.dispose();
        }
      }
      for (var e in _staticDanmakuItems) {
        e?.dispose();
      }
      for (var item in _specialDanmakuItems) {
        item.dispose();
      }
      this.devicePixelRatio = devicePixelRatio;
      _invDpr = 1.0 / devicePixelRatio;
      _repaint.markNeedsPaint();
    }
  }

  int _time = 0;
  void _tick(Duration elapsed) {
    final tickUs = elapsed.inMicroseconds;
    final interval = _option.frameIntervalUs;
    final needPaint = _opacity > 0 &&
        _hasMoving &&
        (interval == 0 ||
            _lastPaintUs < 0 ||
            tickUs - _lastPaintUs >= interval);
    final needLazy = (++_time & 15) == 0;
    if (!needPaint && !needLazy) return;
    final tick = (tickUs ~/ 1000) + _lastTick;
    _currentTick = tick;
    if (needPaint) {
      _lastPaintUs = tickUs;
      _repaint.markNeedsPaint();
    }
    if (needLazy) {
      _lazyTick(tick);
    }
  }

  TextPainter get _textPainter => TextPainter(
        text: TextSpan(
          text: '弹幕',
          style: TextStyle(
            fontSize: _option.fontSize,
            height: _option.lineHeight,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

  @override
  void dispose() {
    _running = false;
    _ticker.dispose();
    _clearDanmakus();
    _repaint.dispose();
    super.dispose();
  }

  bool _handleNormalDanmaku(
    DanmakuContentItem<T> content,
    bool Function(int, double) canAdd, {
    bool scroll = false,
  }) {
    bool added = false;

    final paragraph = DmUtils.generateParagraph(
      content: content,
      fontSize: _option.fontSize,
      fontWeight: _option.fontWeight,
    );

    final danmakuWidth = (content.selfSend
            ? paragraph.maxIntrinsicWidth + 4
            : paragraph.maxIntrinsicWidth) +
        _option.strokeWidth;
    final danmakuHeight = paragraph.height + _option.strokeWidth;

    if (!scroll &&
        content.type != DanmakuItemType.scroll &&
        _option.static2Scroll &&
        danmakuWidth > _viewWidth) {
      paragraph.dispose();
      return false;
    }

    DanmakuItem<T> getItem() => DanmakuItem<T>(
        xPosition: _viewWidth,
        width: danmakuWidth,
        height: danmakuHeight,
        content: content,
        image: DmUtils.recordDanmakuImage(
          contentParagraph: paragraph,
          content: content,
          fontSize: _option.fontSize,
          fontWeight: _option.fontWeight,
          strokeWidth: _option.strokeWidth,
        ));

    for (var i = 0; i < _trackCount; i++) {
      final index =
          content.type == DanmakuItemType.bottom ? _trackCount - 1 - i : i;

      if (added = canAdd(index, danmakuWidth)) {
        final item = getItem();
        if (content.type == DanmakuItemType.scroll || scroll) {
          _scrollDanmakuItems[index].add(item);
        } else {
          _staticDanmakuItems[index] = item;
          if (_running && _opacity > 0) {
            _repaint.markNeedsPaint();
          }
        }
        break;
      }
    }

    if (!added) {
      if (content.selfSend && _trackCount > 0) {
        _scrollDanmakuItems[0].add(getItem());
        added = true;
      } else if ((content.type == DanmakuItemType.scroll || scroll) &&
          _option.massiveMode &&
          _trackCount > 0) {
        _scrollDanmakuItems[_random.nextInt(_trackCount)].add(getItem());
        added = true;
      }
    }
    if (added && _running && !_ticker.isActive) {
      _ticker.start();
    }

    paragraph.dispose();
    return added;
  }

  /// 添加弹幕
  bool _addDanmaku(DanmakuContentItem<T> content) {
    if (!mounted) {
      return false;
    }

    bool added;
    switch (content.type) {
      case DanmakuItemType.scroll:
        if (_option.hideScroll) return false;
        added = _handleNormalDanmaku(content, _scrollCanAddToTrack);
        break;
      case DanmakuItemType.top:
      case DanmakuItemType.bottom:
        if (_option.hideWhat(content.type)) return false;
        added = _handleNormalDanmaku(content, _staticCanAddToTrack);
        if (!added && _option.static2Scroll && !_option.hideScroll) {
          added =
              _handleNormalDanmaku(content, _scrollCanAddToTrack, scroll: true);
        }
        break;
      case DanmakuItemType.special:
        if (_option.hideSpecial) return false;
        added = true;
        _specialDanmakuItems.add(
          DanmakuItem<T>(
              width: 0,
              height: 0,
              content: content,
              image: DmUtils.recordSpecialDanmakuImg(
                content: content as SpecialDanmakuContentItem,
                fontWeight: _option.fontWeight,
                strokeWidth: _option.strokeWidth,
              )),
        );
        if (_running && !_ticker.isActive) {
          _ticker.start();
        }
        break;
    }
    return added;
  }

  /// 暂停
  void _pause() {
    if (!mounted) return;
    _running = false;
    if (_ticker.isActive) {
      _lastTick = _currentTick;
      _lastPaintUs = -1;
      _ticker.stop();
    }
  }

  /// 恢复
  void _resume() {
    if (!mounted) return;
    _running = true;
    if (!_isEmpty && !_ticker.isActive) {
      _ticker.start();
    }
    if (_opacity > 0) _repaint.markNeedsPaint();
  }

  /// 清空弹幕
  void _clear() {
    if (!mounted) return;
    _clearDanmakus();
    _repaint.markNeedsPaint();
  }

  /// 更新弹幕设置
  void _updateOption(DanmakuOption option) {
    if (option.durationInMilliseconds != _option.durationInMilliseconds ||
        option.scrollFixedVelocity != _option.scrollFixedVelocity) {
      _scrollVelocityOrDuration = option.scrollFixedVelocity
          ? -_viewWidth / option.durationInMilliseconds
          : 1.0 / option.durationInMilliseconds;
    }

    final lineHeightChanged = option.lineHeight != _option.lineHeight;
    if (lineHeightChanged) {
      _option = option;
      _danmakuHeight = _textPainter.height;
      _calcTracks();
      _repaint.markNeedsPaint();
      return;
    }

    final fontSizeChanged = option.fontSize != _option.fontSize;

    final clearScroll = option.hideScroll && !_option.hideScroll;

    final clearParagraph = fontSizeChanged ||
        option.fontWeight != _option.fontWeight ||
        option.strokeWidth != _option.strokeWidth;

    final needRestart = _ticker.isActive && clearScroll && clearParagraph;
    if (needRestart) {
      _lastTick = _currentTick;
      _lastPaintUs = -1;
      _ticker.stop();
    }

    /// 需要隐藏弹幕时清理已有弹幕
    if (clearScroll) {
      for (var i in _scrollDanmakuItems) {
        for (var e in i) {
          e.dispose();
        }
        i.clear();
      }
    }

    final clearTop = option.hideTop && !_option.hideTop;
    final clearBottom = option.hideBottom && !_option.hideBottom;
    if (clearTop || clearBottom) {
      _removeStaticWhere((e) => e.needRemove(
            (clearTop && e.content.type == DanmakuItemType.top) ||
                (clearBottom && e.content.type == DanmakuItemType.bottom),
          ));
    }
    if (option.hideSpecial && !_option.hideSpecial) {
      for (var e in _specialDanmakuItems) {
        e.dispose();
      }
      _specialDanmakuItems.clear();
    }

    /// 清理已经存在的 Paragraph 缓存
    if (clearParagraph) {
      DmUtils.updateSelfSendPaint(option.strokeWidth);
      for (var i in _scrollDanmakuItems) {
        for (var e in i) {
          e.dispose();
        }
      }
      for (var e in _staticDanmakuItems) {
        e?.dispose();
      }
      for (var item in _specialDanmakuItems) {
        item.dispose();
      }
    }

    final areaChanged = option.area != _option.area;
    final safeAreaChanged = option.safeArea != _option.safeArea;
    if (option.maxFps != _option.maxFps) _lastPaintUs = -1;
    _option = option;
    if (fontSizeChanged) {
      _danmakuHeight = _textPainter.height;
    }
    if (fontSizeChanged || areaChanged || safeAreaChanged) {
      _calcTracks();
    }

    if (needRestart) {
      _ticker.start();
    } else {
      _repaint.markNeedsPaint();
    }
  }

  void _clearDanmakus() {
    for (var i in _scrollDanmakuItems) {
      for (var e in i) {
        e.dispose();
      }
      i.clear();
    }
    for (int i = 0; i < _trackCount; i++) {
      final item = _staticDanmakuItems[i];
      if (item != null) {
        item.dispose();
        _staticDanmakuItems[i] = null;
      }
    }
    for (var e in _specialDanmakuItems) {
      e.dispose();
    }
    _specialDanmakuItems.clear();
  }

  bool _removeStaticWhere(bool Function(DanmakuItem<T> element) test) {
    bool removed = false;
    for (int i = 0; i < _staticDanmakuItems.length; i++) {
      final item = _staticDanmakuItems[i];
      if (item != null && test(item)) {
        _staticDanmakuItems[i] = null;
        removed = true;
      }
    }
    return removed;
  }

  /// 确定滚动弹幕是否可以添加
  bool _scrollCanAddToTrack(int index, double newDanmakuWidth) {
    final item = _scrollDanmakuItems[index].lastOrNull;
    if (item == null) return true;
    // 首先保证进入屏幕时不发生重叠
    final right = item.xPosition + item.width;
    if (_viewWidth < right) {
      return false;
    }
    // 其次保证知道移出屏幕前不与速度慢的弹幕(弹幕宽度较小)发生重叠
    if (!_option.scrollFixedVelocity && item.width < newDanmakuWidth) {
      // (1 - ((_viewWidth - item.xPosition) / (item.width + _viewWidth))) > ((_viewWidth) / (_viewWidth + newDanmakuWidth))
      if (right * newDanmakuWidth >
          _viewWidth * (_viewWidth - item.xPosition)) {
        return false;
      }
    }
    return true;
  }

  /// 确定静态弹幕是否可以添加
  bool _staticCanAddToTrack(int index, double _) {
    return _staticDanmakuItems[index] == null;
  }

  @pragma("vm:prefer-inline")
  void _lazyTick(int tick) {
    // 移除屏幕外滚动弹幕
    for (var i in _scrollDanmakuItems) {
      i.removeWhereUnsafe((item) => item.needRemove(item.expired ||
          // `paint()` is skipped when `opacity` is `0`, `expired` is always `false`
          (!item.suspend &&
              item.drawTick != null &&
              (tick - item.drawTick!) >= _option.durationInMilliseconds)));
    }
    // 移除静态弹幕
    final staticRemoved = _removeStaticWhere((item) => item.needRemove(
        !item.suspend &&
            item.drawTick != null &&
            (tick - item.drawTick!) >= _option.staticDurationInMilliseconds));
    // 移除高级弹幕
    _specialDanmakuItems.removeWhereUnsafe((item) => item.needRemove(
        item.expired ||
            (item.drawTick != null &&
                (tick - item.drawTick!) >=
                    (item.content as SpecialDanmakuContentItem).duration)));
    // 暂停动画
    if (_isEmpty && _ticker.isActive) {
      _lastTick = tick;
      _lastPaintUs = -1;
      _ticker.stop();
      if (_opacity > 0) _repaint.markNeedsPaint();
    } else if (staticRemoved && _opacity > 0) {
      _repaint.markNeedsPaint();
    }
  }

  void _calcTracks() {
    final area = _viewHeight * _option.area;
    int newTrackCount = area ~/ _danmakuHeight;

    /// 为字幕留出余量
    if (_option.safeArea && _option.area == 1.0) {
      newTrackCount--;
    }
    if (newTrackCount != _trackCount) {
      // 丢弃超出屏幕范围的弹幕
      _staticDanmakuItems.length = newTrackCount;
      _scrollDanmakuItems.changeLength(newTrackCount);
      _trackCount = newTrackCount;
    }
  }

  @override
  void didUpdateWidget(DanmakuScreen<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.size != widget.size) {
      _init(widget.size);
    }
    if (oldWidget.opacity != widget.opacity) {
      _opacity = widget.opacity;
      _paint.color = Color.fromARGB((_opacity * 255).round(), 0, 0, 0);
      _repaint.markNeedsPaint();
    }
  }

  void _init(Size size) {
    final viewWidth = size.width;
    final viewHeight = size.height;
    if (_viewWidth != viewWidth) {
      _viewWidth = viewWidth;
      if (_option.scrollFixedVelocity) {
        _scrollVelocityOrDuration = -_viewWidth / _option.durationInMilliseconds;
      }
    }
    if (_viewHeight != viewHeight) {
      _viewHeight = viewHeight;
      _calcTracks();
    }
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          willChange: _running,
          painter: _painter,
          size: widget.size,
        ),
      ),
    );
  }

  Iterable<(double, DanmakuItem<T>)> findDanmaku(Offset position) sync* {
    final index = position.dy ~/ _danmakuHeight;

    if (index >= _trackCount) {
      return;
    }

    late final trackHeight = index * _danmakuHeight;

    final dx = position.dx;
    final item = _staticDanmakuItems[index];
    if (item != null &&
        item.xPosition <= dx &&
        dx <= item.xPosition + item.width) {
      yield (trackHeight, item);
    }

    for (var i in _scrollDanmakuItems[index].reversed) {
      if (i.xPosition <= dx && dx <= i.xPosition + i.width) {
        yield (trackHeight, i);
      }
    }
  }

  (double, DanmakuItem<T>)? findSingleDanmaku(Offset position) {
    final index = position.dy ~/ _danmakuHeight;

    if (index >= _trackCount) {
      return null;
    }

    late final trackHeight = index * _danmakuHeight;

    final dx = position.dx;
    final item = _staticDanmakuItems[index];
    if (item != null &&
        item.xPosition <= dx &&
        dx <= item.xPosition + item.width) {
      return (trackHeight, item);
    }

    for (var i in _scrollDanmakuItems[index].reversed) {
      if (i.xPosition <= dx && dx <= i.xPosition + i.width) {
        return (trackHeight, i);
      }
    }
    return null;
  }
}

final class _DanmakuPainter<T> extends CustomPainter {
  final _DanmakuScreenState<T> _s;

  static final _specialPaint = Paint()..filterQuality = FilterQuality.none;

  _DanmakuPainter(this._s) : super(repaint: _s._repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final opacity = _s._opacity;
    if (opacity <= 0) return;

    final paint = _s._paint;
    final dpr = _s.devicePixelRatio;
    final scaled = dpr != 1.0;
    if (scaled) {
      canvas
        ..save()
        ..scale(_s._invDpr);
    }

    final opt = _s._option;
    final tick = _s._currentTick;
    final trackStepPx = _s._danmakuHeight * dpr;
    final duration = _s._scrollVelocityOrDuration;
    final width = size.width;

    // 1. 滚动弹幕
    DanmakuItem<T>? suspend;
    double suspendY = 0;
    final tracks = _s._scrollDanmakuItems;
    for (int i = 0; i < tracks.length; i++) {
      final list = tracks[i];
      if (list.isEmpty) continue;
      final yPos = (i * trackStepPx).roundToDouble();
      for (int j = 0; j < list.length; j++) {
        final item = list[j];
        if (item.expired) continue;
        if (item.suspend) {
          suspend = item;
          suspendY = yPos;
          continue;
        }
        _paintScroll(canvas, width, duration, opt, tick, dpr, item, yPos);
      }
    }
    if (suspend != null) {
      _paintScroll(canvas, width, duration, opt, tick, dpr, suspend, suspendY);
    }

    // 2. 顶部/底部静态弹幕
    final statics = _s._staticDanmakuItems;
    for (int i = 0; i < statics.length; i++) {
      final item = statics[i];
      if (item == null) continue;
      item
        ..drawTick ??= tick
        ..drawParagraphIfNeeded(opt.fontSize, opt.fontWeight, opt.strokeWidth)
        ..xPosition = (width - item.width) * 0.5;
      canvas.drawImage(
        item.image!,
        Offset(
          (item.xPosition * dpr).roundToDouble(),
          (i * trackStepPx).roundToDouble(),
        ),
        paint,
      );
    }

    // 3. 高级弹幕（绝大多数视频为空，直接跳过）
    final specials = _s._specialDanmakuItems;
    if (specials.isNotEmpty) {
      for (int i = 0; i < specials.length; i++) {
        final item = specials[i];
        if (item.expired) continue;
        _paintSpecial(canvas, size, opt, tick, dpr, opacity, item);
      }
    }

    if (scaled) canvas.restore();
  }

  @pragma("vm:prefer-inline")
  void _paintScroll(
    Canvas canvas,
    double startPosition,
    double duration,
    DanmakuOption opt,
    int tick,
    double dpr,
    DanmakuItem<T> item,
    double yPos,
  ) {
    item.drawParagraphIfNeeded(opt.fontSize, opt.fontWeight, opt.strokeWidth);
    if (!item.suspend) {
      final endPosition = -item.width;
      if (item.drawTick == null) {
        item
          ..drawTick = tick
          ..xPosition = startPosition;
      } else if (duration.isNegative) {
        item.xPosition += (tick - item.drawTick!) * duration;
      } else {
        item.xPosition +=
            (item.drawTick! - tick) * duration * (startPosition - endPosition);
      }
      if (item.xPosition < endPosition || item.xPosition > startPosition) {
        item.expired = true;
        return;
      }
    }
    canvas.drawImage(
      item.image!,
      Offset((item.xPosition * dpr).roundToDouble(), yPos),
      _s._paint,
    );
    item.drawTick = tick;
  }

  @pragma("vm:prefer-inline")
  void _paintSpecial(
    Canvas canvas,
    Size size,
    DanmakuOption opt,
    int tick,
    double dpr,
    double opacity,
    DanmakuItem<T> dm,
  ) {
    final elapsed = tick - (dm.drawTick ??= tick);
    final item = dm.content as SpecialDanmakuContentItem;
    if (elapsed < 0 || elapsed >= item.duration) {
      dm.expired = true;
      return;
    }
    final itemAlpha = item.alphaTween == null
        ? item.color.a
        : item.alphaTween!.transform(elapsed * item.invDuration);
    _specialPaint.color = Color.fromARGB(
      (itemAlpha * opacity * 255).round().clamp(0, 255),
      0,
      0,
      0,
    );
    double dx, dy;
    if (elapsed > item.translationStartDelay) {
      final t = item.easingType.transform(
        min(
          1.0,
          (elapsed - item.translationStartDelay) * item.invTranslationDuration,
        ),
      );
      dx = (item.translateXTween is ConstantTween
              ? item.translateXTween.begin!
              : item.translateXTween.transform(t)) *
          size.width;
      dy = (item.translateYTween is ConstantTween
              ? item.translateYTween.begin!
              : item.translateYTween.transform(t)) *
          size.height;
    } else {
      dx = item.translateXTween.begin! * size.width;
      dy = item.translateYTween.begin! * size.height;
    }
    dx += item.rect.left;
    dy += item.rect.top;
    final img = dm.image ??= DmUtils.recordSpecialDanmakuImg(
      content: item,
      fontWeight: opt.fontWeight,
      strokeWidth: opt.strokeWidth,
    );
    canvas.drawImage(
      img,
      Offset((dx * dpr).roundToDouble(), (dy * dpr).roundToDouble()),
      _specialPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _DanmakuPainter<T> oldDelegate) => false;
}

extension<E> on List<E> {
  bool removeWhereUnsafe(bool Function(E) test) {
    int write = 0;
    final length = this.length;
    for (int read = 0; read < length; read++) {
      final element = this[read];
      if (!test(element)) {
        if (write < read) this[write] = element;
        write++;
      }
    }
    if (length != write) {
      this.length = write;
      return true;
    }
    return false;
  }
}

extension<T> on List<List<T>> {
  @pragma("vm:prefer-inline")
  void changeLength(int length) {
    if (length > this.length) {
      addAll(Iterable.generate(length - this.length, (_) => <T>[]));
    } else {
      this.length = length;
    }
  }
}