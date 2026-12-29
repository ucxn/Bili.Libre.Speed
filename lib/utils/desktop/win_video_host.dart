import 'dart:async' show unawaited;
import 'dart:io' show Platform;
import 'dart:ui' show BlendMode, Paint, PlatformDispatcher;

import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/widgets.dart';

/// Windows DirectComposition（topmost = FALSE）底层 SwapChain 宿主控制通道。
/// libmpv 经 MPV_RENDER_API_TYPE_DXGI 直接 Present 到 DirectComposition，
/// 彻底绕过 Flutter 纹理注册与 ANGLE 4K 重绘，弹幕/UI 留在上层透明层。
abstract final class WinVideoHost {
  static const _channel = MethodChannel('org.brotech.pilibro/win_video_host');

  static bool _attached = false;
  static int _lastX = -1;
  static int _lastY = -1;
  static int _lastW = -1;
  static int _lastH = -1;
  static bool _visible = false;

  static Future<bool> attach(int mpvHandle) async {
    if (!Platform.isWindows || mpvHandle == 0) return false;
    final ok = await _channel.invokeMethod<bool>('attach', mpvHandle) ?? false;
    _attached = ok;
    return ok;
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
}

/// 在 Flutter 视频区域挖出透明洞（BlendMode.clear），并同步像素矩形到底层 DComp 节点。
class WinNativeVideoHole extends LeafRenderObjectWidget {
  const WinNativeVideoHole({super.key});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderWinNativeVideoHole();
}

class _RenderWinNativeVideoHole extends RenderBox {
  static final _clearPaint = Paint()..blendMode = BlendMode.clear;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void paint(PaintingContext context, Offset offset) {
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

  @override
  void detach() {
    WinVideoHost.hide();
    super.detach();
  }
}