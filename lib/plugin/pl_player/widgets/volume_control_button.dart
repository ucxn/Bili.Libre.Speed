import 'dart:async';

import 'package:PiliBro/plugin/pl_player/controller.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:get/get.dart';

/// 播放器底部栏悬浮音量控制：
/// - 左键单击：静音 / 恢复原音量
/// - 右键单击：在当前音量与上次音量之间来回切换
/// - 滚轮滚动：直接按 5% 步进微调（按住 Shift 为 1%）
/// - 悬停 / 长按：弹出竖向双段增益胶囊（100% 刻度磁吸 + 超 100% 琥珀色增益提示）
class VolumeControlButton extends StatefulWidget {
  const VolumeControlButton({
    super.key,
    required this.controller,
    this.width = 35,
    this.height = 30,
  });

  final PlPlayerController controller;
  final double width;
  final double height;

  @override
  State<VolumeControlButton> createState() => _VolumeControlButtonState();
}

class _VolumeControlButtonState extends State<VolumeControlButton> {
  static const double _trackHeight = 124;
  static const double _capsuleWidth = 40;
  static const double _snapThreshold = 0.03;
  static const Color _boostColor = Color(0xFFFFB74D);

  final LayerLink _link = LayerLink();
  final OverlayPortalController _portal = OverlayPortalController();
  Timer? _hideTimer;

  double _lastNonZero = 1.0;
  double _prevVolume = 1.0;
  Duration _lastScrollStamp = Duration.zero;
  bool _hoverIcon = false;
  bool _hoverCapsule = false;
  bool _dragging = false;

  PlPlayerController get _ctr => widget.controller;
  double get _maxVol => _ctr.maxVolume > 0 ? _ctr.maxVolume : 1.0;

  @override
  void initState() {
    super.initState();
    final v = _ctr.volume.value;
    if (v > 0.001) _lastNonZero = v;
    _prevVolume = (v - 1.0).abs() > 0.01 ? 1.0 : 0.5;
  }

  void _syncControlsLock() {
    final active = _hoverIcon || _hoverCapsule || _dragging;
    if (_ctr.volumeHovering == active) return;
    _ctr.volumeHovering = active;
    if (!active) _ctr.hideTaskControls();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _ctr.volumeHovering = false;
    super.dispose();
  }

  void _showCapsule() {
    _hideTimer?.cancel();
    _syncControlsLock();
    if (!_portal.isShowing) {
      _portal.show();
    }
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (_hoverIcon || _hoverCapsule || _dragging) return;
    _hideTimer = Timer(const Duration(milliseconds: 180), () {
      if (mounted && !_hoverIcon && !_hoverCapsule && !_dragging) {
        if (_portal.isShowing) _portal.hide();
        _syncControlsLock();
      }
    });
  }

  void _applyVolume(double target, {bool showIndicator = false}) {
    final v = target.clamp(0.0, _maxVol);
    if (v > 0.001) _lastNonZero = v;
    _ctr.setVolume(v, showIndicator: showIndicator);
  }

  void _toggleMute() {
    final cur = _ctr.volume.value;
    if (cur > 0.001) {
      _lastNonZero = cur;
      _applyVolume(0.0);
    } else {
      _applyVolume(_lastNonZero > 0.001 ? _lastNonZero : 1.0);
    }
  }

  void _snapshotPrev() {
    final cur = _ctr.volume.value;
    if ((cur - _prevVolume).abs() > 0.005) {
      _prevVolume = cur;
    }
  }

  void _resetTo100() {
    _snapshotPrev();
    _applyVolume(1.0.clamp(0.0, _maxVol));
  }

  void _togglePrevVolume() {
    final cur = _ctr.volume.value;
    final target = _prevVolume.clamp(0.0, _maxVol);
    if ((cur - target).abs() <= 0.005) return;
    _prevVolume = cur;
    _applyVolume(target, showIndicator: !_portal.isShowing);
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final dy = event.scrollDelta.dy;
    if (dy == 0) return;
    // 同一波连续滚轮只记开头那一次，避免右键只在相邻 5% 之间来回跳
    if (event.timeStamp - _lastScrollStamp > const Duration(milliseconds: 600)) {
      _snapshotPrev();
    }
    _lastScrollStamp = event.timeStamp;
    final step = HardwareKeyboard.instance.isShiftPressed ? 0.01 : 0.05;
    final delta = dy < 0 ? step : -step;
    _applyVolume(_ctr.volume.value + delta, showIndicator: !_portal.isShowing);
  }

  void _updateFromLocalDy(double dy, {bool snap = true}) {
    final ratio = (1.0 - dy / _trackHeight).clamp(0.0, 1.0);
    var v = ratio * _maxVol;
    // 开启超 100% 增益上限时，在 100% 刻度附近做轻微磁吸，方便精准归位
    if (snap && _maxVol > 1.01 && (v - 1.0).abs() <= _snapThreshold) {
      v = 1.0;
    }
    _applyVolume(v);
  }

  Widget _buildIcon(double vol) {
    final IconData icon;
    final Color color;
    if (vol <= 0.001) {
      icon = Icons.volume_off_rounded;
      color = Colors.white70;
    } else if (vol < 0.5) {
      icon = Icons.volume_down_rounded;
      color = Colors.white;
    } else if (vol > 1.005) {
      icon = Icons.volume_up_rounded;
      color = _boostColor;
    } else {
      icon = Icons.volume_up_rounded;
      color = Colors.white;
    }
    return Icon(icon, size: 20, color: color);
  }

  Widget _buildCapsule(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final maxVol = _maxVol;
    final hasBoost = maxVol > 1.01;
    final unitRatio = hasBoost ? (1.0 / maxVol) : 1.0;

    return Positioned(
      left: 0,
      top: 0,
      child: CompositedTransformFollower(
        link: _link,
      showWhenUnlinked: false,
      targetAnchor: Alignment.topCenter,
      followerAnchor: Alignment.bottomCenter,
      // 保留 4px 桥接间距，鼠标从图标移入胶囊不会断触发
      offset: const Offset(0, -4),
      child: MouseRegion(
        onEnter: (_) {
          _hoverCapsule = true;
          _showCapsule();
        },
        onExit: (_) {
          _hoverCapsule = false;
          _scheduleHide();
        },
        child: Listener(
          onPointerSignal: _onPointerSignal,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: _capsuleWidth,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xE6181A1F),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white12, width: 1),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x66000000),
                      blurRadius: 12,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Obx(() {
                  final vol = _ctr.volume.value.clamp(0.0, maxVol);
                  final pct = (vol * 100).round();
                  final isBoost = vol > 1.005;
                  final isMuted = vol <= 0.001;
                  final fillRatio = (vol / maxVol).clamp(0.0, 1.0);
                  final normalFill =
                      (fillRatio < unitRatio ? fillRatio : unitRatio);
                  final boostFill =
                      fillRatio > unitRatio ? (fillRatio - unitRatio) : 0.0;

                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$pct',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: isBoost
                              ? _boostColor
                              : (isMuted ? Colors.white54 : Colors.white),
                        ),
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) {
                          _snapshotPrev();
                          _updateFromLocalDy(d.localPosition.dy);
                        },
                        onVerticalDragStart: (d) {
                          _snapshotPrev();
                          setState(() => _dragging = true);
                          _syncControlsLock();
                          _updateFromLocalDy(d.localPosition.dy);
                        },
                        onVerticalDragUpdate: (d) =>
                            _updateFromLocalDy(d.localPosition.dy),
                        onVerticalDragEnd: (_) {
                          setState(() => _dragging = false);
                          _scheduleHide();
                        },
                        onVerticalDragCancel: () {
                          setState(() => _dragging = false);
                          _scheduleHide();
                        },
                        child: SizedBox(
                          width: _capsuleWidth,
                          height: _trackHeight,
                          child: CustomPaint(
                            painter: _VolumeTrackPainter(
                              normalFill: normalFill,
                              boostFill: boostFill,
                              unitRatio: unitRatio,
                              hasBoost: hasBoost,
                              dragging: _dragging,
                              primaryColor: primary,
                              boostColor: _boostColor,
                            ),
                          ),
                        ),
                      ),
                      if (hasBoost) ...[
                        const SizedBox(height: 6),
                        GestureDetector(
                          onTap: _resetTo100,
                          child: Text(
                            '100',
                            style: TextStyle(
                              fontSize: 9,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              color: pct == 100
                                  ? Colors.white70
                                  : Colors.white38,
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                }),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: _buildCapsule,
      child: CompositedTransformTarget(
        link: _link,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) {
            _hoverIcon = true;
            _showCapsule();
          },
          onExit: (_) {
            _hoverIcon = false;
            _scheduleHide();
          },
          child: Listener(
            onPointerSignal: _onPointerSignal,
            child: Tooltip(
              message: '静音 / 滚轮调音量 / 右键切换上次音量',
              waitDuration: const Duration(milliseconds: 600),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _toggleMute,
                onSecondaryTap: _togglePrevVolume,
                onLongPress: () {
                  if (_portal.isShowing) {
                    _portal.hide();
                  } else {
                    _showCapsule();
                  }
                },
                child: SizedBox(
                  width: widget.width,
                  height: widget.height,
                  child: Center(
                    child: Obx(() => _buildIcon(_ctr.volume.value)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VolumeTrackPainter extends CustomPainter {
  const _VolumeTrackPainter({
    required this.normalFill,
    required this.boostFill,
    required this.unitRatio,
    required this.hasBoost,
    required this.dragging,
    required this.primaryColor,
    required this.boostColor,
  });

  final double normalFill;
  final double boostFill;
  final double unitRatio;
  final double _trackWidth = 4.0;
  final bool hasBoost;
  final bool dragging;
  final Color primaryColor;
  final Color boostColor;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final h = size.height;
    final r = Radius.circular(_trackWidth * 0.5);

    // 底层轨道
    final bgRect = RRect.fromRectAndRadius(
      Rect.fromLTRB(cx - _trackWidth * 0.5, 0, cx + _trackWidth * 0.5, h),
      r,
    );
    canvas.drawRRect(bgRect, Paint()..color = Colors.white24);

    // 正常段填充 (0% .. 100%)
    if (normalFill > 0) {
      final top = h * (1.0 - normalFill);
      final fillRect = RRect.fromRectAndRadius(
        Rect.fromLTRB(cx - _trackWidth * 0.5, top, cx + _trackWidth * 0.5, h),
        r,
      );
      canvas.drawRRect(fillRect, Paint()..color = primaryColor);
    }

    // 超 100% 增益段填充 (100% .. maxVolume)
    if (hasBoost && boostFill > 0) {
      final bottom = h * (1.0 - unitRatio);
      final top = h * (1.0 - unitRatio - boostFill);
      final boostRect = RRect.fromRectAndRadius(
        Rect.fromLTRB(
          cx - _trackWidth * 0.5,
          top,
          cx + _trackWidth * 0.5,
          bottom,
        ),
        r,
      );
      canvas.drawRRect(boostRect, Paint()..color = boostColor);
    }

    // 100% 刻度线
    if (hasBoost) {
      final y100 = h * (1.0 - unitRatio);
      canvas.drawLine(
        Offset(cx - 6, y100),
        Offset(cx + 6, y100),
        Paint()
          ..color = Colors.white54
          ..strokeWidth = 1.2,
      );
    }

    // 滑块圆点
    final totalFill = (normalFill + boostFill).clamp(0.0, 1.0);
    final thumbY = h * (1.0 - totalFill);
    final thumbR = dragging ? 6.5 : 5.5;
    canvas.drawCircle(
      Offset(cx, thumbY),
      thumbR,
      Paint()..color = boostFill > 0 ? boostColor : Colors.white,
    );
  }

  @override
  bool shouldRepaint(_VolumeTrackPainter old) =>
      old.normalFill != normalFill ||
      old.boostFill != boostFill ||
      old.dragging != dragging ||
      old.unitRatio != unitRatio ||
      old.primaryColor != primaryColor;
}