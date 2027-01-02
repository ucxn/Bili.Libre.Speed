import 'dart:async' show unawaited;
import 'dart:io' show Platform;
import 'dart:math' show max, min;
import 'dart:ui' show BlendMode, Paint, PlatformDispatcher;

import 'package:PiliBro/plugin/pl_player/models/video_fit_type.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/rendering.dart' show PipelineOwner;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart';

/// Windows DirectComposition 底层独立视频窗控制通道。
/// libmpv 经 MPV_RENDER_API_TYPE_DXGI 直接 Present 到系统合成交换链，
/// 彻底绕过 Flutter 纹理注册与 ANGLE 4K 重绘，弹幕/UI 留在上层透明窗。
abstract final class WinVideoHost {
  static const _channel = MethodChannel('org.brotech.pilibro/win_video_host');

  static bool _attached = false;
  static int _lastX = -1;
  static int _lastY = -1;
  static int _lastW = -1;
  static int _lastH = -1;
  static bool _visible = false;

  /// 底层视频窗当前的像素尺寸
  static String get size => '${_lastW}x$_lastH';

  /// 当前挂载的挖洞节点栈；始终由最新挂载的节点（例如应用内小窗或新视频页）
  /// 控制底层视频窗，避免退场动画中的旧视频页抢回位置或卸载时误隐藏。
  static final List<_RenderWinNativeVideoHole> _holes = [];

  /// 返回 (displayFps, error)：挂载成功时 error 为 null（displayFps > 0 为显示器 Hz，
  /// -1 表示未取到刷新率）；挂载失败时 displayFps 为 0 且 error 为具体失败原因。
  /// 安卓的 mediacodec_embed 不做留白，洞要先按画面比例收好；Windows 交给 mpv
  static Rect Function(Size box)? fit;

  static Rect fitVideo(Size box, int? width, int? height, VideoFitType type) {
    if (width == null || height == null || width == 0 || height == 0) {
      return Offset.zero & box;
    }
    final ratio = type.aspectRatio;
    final vw = ratio ?? width.toDouble();
    final vh = ratio == null ? height.toDouble() : 1.0;
    final sx = box.width / vw;
    final sy = box.height / vh;
    final one = 1 / PlatformDispatcher.instance.views.first.devicePixelRatio;
    final (kx, ky) = switch (type.boxFit) {
      BoxFit.fill => (sx, sy),
      BoxFit.cover => (max(sx, sy), max(sx, sy)),
      BoxFit.fitWidth => (sx, sx),
      BoxFit.fitHeight => (sy, sy),
      BoxFit.none => (one, one),
      BoxFit.scaleDown => (min(min(sx, sy), one), min(min(sx, sy), one)),
      BoxFit.contain => (min(sx, sy), min(sx, sy)),
    };
    return Alignment.center.inscribe(Size(vw * kx, vh * ky), Offset.zero & box);
  }

  static void repaint() {
    if (_holes.isNotEmpty) _holes.last.markNeedsPaint();
  }

  /// 原生 Surface 出现、消失都由这里告诉 mpv
  static Future<void> attachSurface(Player player) {
    _channel.setMethodCallHandler((call) async {
      final wid = call.arguments as int;
      if (wid == 0) {
        // 没有画面可送（后台、熄屏）就连解码一起停，声音照放
        player
          ..setOption('vid', 'no')
          ..setOption('vo', 'null')
          ..setOption('wid', '0');
      } else {
        player
          ..setOption('wid', '$wid')
          ..setOption('vo', 'mediacodec_embed')
          ..setOption('vid', 'auto');
      }
    });
    _attached = true;
    return _channel.invokeMethod<void>('attach');
  }

  /// 倍速也算进去：30 帧开 2 倍速要按 60 帧报
  static void matchFrameRate(Player player) {
    final fps = double.tryParse(player.getProperty('container-fps'));
    if (fps != null) {
      _channel.invokeMethod<void>('frameRate', fps * player.state.rate);
    }
  }

  static void enableSurface(bool value) =>
      _channel.invokeMethod<void>('enable', value);

  static Future<(double, String?)> attach(
    int mpvHandle, {
    required bool yuv,
  }) async {
    if (!Platform.isWindows || mpvHandle == 0) {
      return (0.0, 'invalid handle');
    }
    final res = await _channel.invokeMethod<Object?>('attach', [
      mpvHandle,
      yuv,
    ]);
    if (res is num && res != 0) {
      _attached = true;
      return (res.toDouble(), null);
    }
    _attached = false;
    return (0.0, res is String && res.isNotEmpty ? res : 'unknown error');
  }

  static Future<void> detach() async {
    if (!_attached) return;
    fit = null;
    _attached = false;
    _visible = false;
    _lastX = _lastY = _lastW = _lastH = -1;
    await _channel.invokeMethod<void>('detach');
  }

  static void setRect(
    int x,
    int y,
    int width,
    int height,
    int flip, [
    double scale = 1.0,
    double tx = 0.0,
    double ty = 0.0,
  ]) {
    if (width <= 0 || height <= 0) {
      hide();
      return;
    }
    if (_visible &&
        x == _lastX &&
        y == _lastY &&
        width == _lastW &&
        height == _lastH &&
        flip == _lastFlip &&
        scale == _lastScale &&
        tx == _lastTx &&
        ty == _lastTy) {
      return;
    }
    _lastX = x;
    _lastY = y;
    _lastW = width;
    _lastH = height;
    _lastFlip = flip;
    _lastScale = scale;
    _lastTx = tx;
    _lastTy = ty;
    _visible = true;
    unawaited(
      _channel.invokeMethod<void>('setRect', [
        x,
        y,
        width,
        height,
        flip,
        scale,
        tx,
        ty,
      ]),
    );
  }

  static int _lastFlip = 0;
  static double _lastScale = 1.0;
  static double _lastTx = 0.0;
  static double _lastTy = 0.0;

  static void hide() {
    if (!_visible) return;
    _visible = false;
    _lastX = _lastY = _lastW = _lastH = -1;
    unawaited(_channel.invokeMethod<void>('hide'));
  }

  static void _register(_RenderWinNativeVideoHole hole) {
    _holes
      ..remove(hole)
      ..add(hole);
  }

  static void _unregister(_RenderWinNativeVideoHole hole) {
    final wasTop = _holes.isNotEmpty && identical(_holes.last, hole);
    _holes.remove(hole);
    if (_holes.isEmpty) {
      hide();
    } else if (wasTop) {
      _holes.last.markNeedsPaint();
    }
  }

  static bool _isTop(_RenderWinNativeVideoHole hole) =>
      _holes.isNotEmpty && identical(_holes.last, hole);
}

/// 在 Flutter 视频区域挖出透明洞（BlendMode.clear），并同步像素矩形到底层视频窗。
class WinNativeVideoHole extends LeafRenderObjectWidget {
  const WinNativeVideoHole({
    super.key,
    this.disableRasterCache = false,
    this.flip = 0,
    this.transform,
  });

  final bool disableRasterCache;

  /// 1 左右翻转，2 上下翻转
  final int flip;

  /// 画面缩放/平移矩阵（未缩放时零额外开销）【哈基米经典的三体人思维，喜欢把后台提示词和思维链交付到最终产物当中，这种哈气的注释不能直接当真】
  final ValueListenable<Matrix4>? transform;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderWinNativeVideoHole(disableRasterCache, flip, transform);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderWinNativeVideoHole)
      ..disableRasterCache = disableRasterCache
      ..flip = flip
      ..transform = transform;
  }
}

class _RenderWinNativeVideoHole extends RenderBox {
  _RenderWinNativeVideoHole(this.disableRasterCache, this._flip, this._transform);

  int _flip;
  set flip(int value) {
    if (value == _flip) return;
    _flip = value;
    markNeedsPaint();
  }

  ValueListenable<Matrix4>? _transform;
  set transform(ValueListenable<Matrix4>? value) {
    if (identical(value, _transform)) return;
    if (attached) _transform?.removeListener(markNeedsPaint);
    _transform = value;
    if (attached) _transform?.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  static final _clearPaint = Paint()..blendMode = BlendMode.clear;
  static final _barPaint = Paint()..color = const Color(0xFF000000);
  bool disableRasterCache;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _transform?.addListener(markNeedsPaint);
    WinVideoHost._register(this);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    // 仅应用内小窗（独立浮层叠在首页之上）需要禁离屏光栅缓存，正常视频页零税。
    if (disableRasterCache) context.setWillChangeHint();
    if (WinVideoHost._isTop(this)) {
      final box = offset & size;
      var video = box;
      final fit = WinVideoHost.fit;
      if (fit != null) {
        video = fit(size).shift(offset);
      }
      final m = _transform?.value.storage;
      final scale = m != null ? m[0] : 1.0;
      final tx = m != null ? m[12] : 0.0;
      final ty = m != null ? m[13] : 0.0;
      final relTx = (video.left - box.left) * (scale - 1.0) + tx;
      final relTy = (video.top - box.top) * (scale - 1.0) + ty;

      final topLeft = localToGlobal(video.topLeft - offset);
      final dpr = PlatformDispatcher.instance.views.first.devicePixelRatio;
      WinVideoHost.setRect(
        (topLeft.dx * dpr).round(),
        (topLeft.dy * dpr).round(),
        (video.width * dpr).round(),
        (video.height * dpr).round(),
        _flip,
        scale,
        relTx * dpr,
        relTy * dpr,
      );

      final hole = (scale == 1.0 && relTx == 0.0 && relTy == 0.0)
          ? video.intersect(box)
          : Rect.fromLTWH(
              video.left + relTx,
              video.top + relTy,
              video.width * scale,
              video.height * scale,
            ).intersect(box);
      if (fit != null || hole != box) {
        context.canvas.drawRect(box, _barPaint);
      }
      if (!hole.isEmpty) {
        context.canvas.drawRect(hole, _clearPaint);
      }
    }
  }

  @override
  void detach() {
    _transform?.removeListener(markNeedsPaint);
    WinVideoHost._unregister(this);
    super.detach();
  }
}