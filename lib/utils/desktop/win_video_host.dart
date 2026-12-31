import 'dart:async' show unawaited;
import 'dart:io' show Platform;
import 'dart:ui' show BlendMode, Paint, PlatformDispatcher;

import 'package:flutter/rendering.dart' show PipelineOwner;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/widgets.dart';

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
  static Future<(double, String?)> attach(int mpvHandle) async {
    if (!Platform.isWindows || mpvHandle == 0) {
      return (0.0, 'invalid handle');
    }
    final res = await _channel.invokeMethod<Object?>('attach', mpvHandle);
    if (res is num && res != 0) {
      _attached = true;
      return (res.toDouble(), null);
    }
    _attached = false;
    return (0.0, res is String && res.isNotEmpty ? res : 'unknown error');
  }

  static Future<void> detach() async {
    if (!Platform.isWindows || !_attached) return;
    _attached = false;
    _visible = false;
    _lastX = _lastY = _lastW = _lastH = -1;
    await _channel.invokeMethod<void>('detach');
  }

  static void setRect(int x, int y, int width, int height) {
    if (!Platform.isWindows) return;
    if (width <= 0 || height <= 0) {
      hide();
      return;
    }
    if (_visible &&
        x == _lastX &&
        y == _lastY &&
        width == _lastW &&
        height == _lastH) {
      return;
    }
    _lastX = x;
    _lastY = y;
    _lastW = width;
    _lastH = height;
    _visible = true;
    unawaited(_channel.invokeMethod<void>('setRect', [x, y, width, height]));
  }

  static void hide() {
    if (!Platform.isWindows || !_visible) return;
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
  const WinNativeVideoHole({super.key, this.disableRasterCache = false});

  final bool disableRasterCache;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderWinNativeVideoHole(disableRasterCache: disableRasterCache);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderWinNativeVideoHole).disableRasterCache =
        disableRasterCache;
  }
}

class _RenderWinNativeVideoHole extends RenderBox {
  _RenderWinNativeVideoHole({required this.disableRasterCache});

  static final _clearPaint = Paint()..blendMode = BlendMode.clear;
  bool disableRasterCache;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    WinVideoHost._register(this);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    // 仅应用内小窗（独立浮层叠在首页之上）需要禁离屏光栅缓存，正常视频页零税。
    if (disableRasterCache) context.setWillChangeHint();
    if (WinVideoHost._isTop(this)) {
      final topLeft = localToGlobal(Offset.zero);
      final dpr = PlatformDispatcher.instance.views.first.devicePixelRatio;
      WinVideoHost.setRect(
        (topLeft.dx * dpr).round(),
        (topLeft.dy * dpr).round(),
        (size.width * dpr).round(),
        (size.height * dpr).round(),
      );
      context.canvas.drawRect(offset & size, _clearPaint);
    }
  }

  @override
  void detach() {
    WinVideoHost._unregister(this);
    super.detach();
  }
}