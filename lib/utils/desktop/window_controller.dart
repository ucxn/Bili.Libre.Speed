import 'dart:io' show Platform;

import 'package:PiliBro/pages/audio/mini_player.dart' show PlaybackBar;
import 'package:PiliBro/plugin/pl_player/controller.dart';
import 'package:PiliBro/services/pip_overlay_service.dart';
import 'package:PiliBro/services/playback_archive_service.dart';
import 'package:PiliBro/services/playback_stats_service.dart';
import 'package:PiliBro/services/traffic_stats_service.dart';
import 'package:PiliBro/utils/desktop/tray_controller.dart';
import 'package:PiliBro/utils/device_utils.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:PiliBro/utils/update.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:nativeapi/nativeapi.dart' as nativeapi;
import 'package:window_manager/window_manager.dart';

class WindowController {
  WindowController._();
  static WindowController get instance => _instance;
  static final WindowController _instance = WindowController._();

  static const _channel = MethodChannel('org.brotech.pilibro/network_traffic');

  int? _windowId;
  nativeapi.Window? _window;
  nativeapi.Window? get window => _window;

  double? _opacity;

  final _setting = GStorage.setting;
  bool _isMinimized = false;
  bool _boundsDirty = false;
  set windowMaximizedPref(bool value) {
    _setting.put(SettingBoxKey.isWindowMaximized, value);
  }
  late int exitBehavior = Pref.exitBehavior;
  late bool pauseOnMinimize = Pref.pauseOnMinimize;
  late int minimizePipMode = Pref.minimizePipMode;
  bool _hiddenPlaying = false;
  bool _minimizedPlaying = false;

  void init() {
    assert(_window == null);

    final window = WindowManager.instance.getCurrent();
    if (window == null) return;
    _window = window;
    _windowId = window.addListener(_windowListener);
    if (Platform.isWindows) {
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'onWindowActivate') show();
      });
    }
  }

  void _windowListener(WindowEvent event) {
    switch (event) {
      case WindowFocusedEvent():
        // https://github.com/leanflutter/window_manager/issues/571
        _setOpacityOnWindows(1.0);
        Update.onLaunch(false);
        break;
      case WindowBlurredEvent():
        break;
      case WindowMinimizedEvent():
        if (minimizePipMode != 0) {
          final player = PlPlayerController.instance;
          if (player != null &&
              player.playerStatus.isPlaying &&
              !player.isDesktopPip &&
              !player.isFullScreen.value) {
            _isMinimized = false;
            _window?.restore();
            if (PipOverlayService.active) {
              PipOverlayService.restore();
            }
            player.enterDesktopPip(alwaysOnTop: minimizePipMode == 1);
            break;
          }
        }
        _isMinimized = true;
        if (pauseOnMinimize) {
          if (PlPlayerController.instance case final player?) {
            if (_minimizedPlaying = player.playerStatus.isPlaying) {
              player.pause();
            }
          } else {
            _minimizedPlaying = false;
          }
        }
        break;
      case WindowMaximizedEvent():
        _isMinimized = false;
        windowMaximizedPref = true;
        break;
      case WindowRestoredEvent():
        if (_isMinimized) {
          _isMinimized = false;
          if (pauseOnMinimize && _minimizedPlaying) {
            _minimizedPlaying = false;
            PlPlayerController.instance?.play();
          }
        } else {
          windowMaximizedPref = false;
        }
        break;
      case WindowMovedEvent():
      case WindowResizedEvent():
        if (_window case final window?) {
          if (!(PlPlayerController.instance?.updatePipBounds(window) ?? false) &&
              !window.isMaximized &&
              !_isMinimized) {
            _boundsDirty = true;
          }
        }
        break;
      case WindowCreatedEvent():
        break;
      case WindowClosedEvent():
        break;
      case WindowEnteredFullScreenEvent():
        break;
      case WindowExitedFullScreenEvent():
        break;
      case WindowCloseRequestedEvent():
        event.request.cancel();
        exitBehavior == 2 ? onClose() : _hide();
        break;
      case WindowPropertyChangedEvent():
        break;
      case WindowOcclusionChangedEvent():
        break;
    }
  }

  void _saveWindowBounds() {
    if (!_boundsDirty) return;
    final window = _window;
    if (window == null || window.isMaximized || _isMinimized) return;
    if (PlPlayerController.instance?.updatePipBounds(window) ?? false) {
      return;
    }
    final bounds = window.bounds;
    _setting.putAll({
      SettingBoxKey.windowSize: [bounds.width, bounds.height],
      SettingBoxKey.windowPosition: [bounds.x, bounds.y],
    });
  }

  bool _closing = false;
  static const _closeCleanupTimeout = Duration(seconds: 5);

  Future<void> onClose() async {
    // The window and the tray menu can both ask to close: shut down once.
    if (_closing) return;
    _closing = true;
    _saveWindowBounds();
    PipOverlayService.flush();
    // A step that hangs or throws (the Linux tray did) must not keep the
    // process alive: cleanup gets a bounded time, then the process exits.
    await () async {
      PlaybackBar.flushPendingVideo();
      await PlaybackStatsService.flush();
      await PlaybackArchiveService.waitForMaintenance();
      await TrafficStatsService.instance.dispose();
      await PlPlayerController.flushDesktopVolume();
      await GStorage.close();
      TrayController.instance.dispose();
    }().timeout(_closeCleanupTimeout, onTimeout: () {}).catchError((_) {});
    DeviceUtils.exitApp();
  }

  void _setOpacityOnWindows(double opacity) {
    if (Platform.isWindows && _opacity != opacity) {
      _opacity = opacity;
      _window?.opacity = opacity;
    }
  }

  void _hide() {
    if (exitBehavior != 1) {
      if (PlPlayerController.instance case final player?) {
        if (_hiddenPlaying = player.playerStatus.isPlaying) {
          player.pause();
        }
      } else {
        _hiddenPlaying = false;
      }
    } else {
      _hiddenPlaying = false;
    }
    // https://github.com/leanflutter/window_manager/issues/571
    _setOpacityOnWindows(0.0);
    _window?.hide();
    TrafficStatsService.instance.pauseWindowsSampling();
  }

  void show() {
    if (_isMinimized) _window?.restore();
    _window
      ?..show()
      ..focus();
    _setOpacityOnWindows(1.0);
    TrafficStatsService.instance.resumeWindowsSampling();
    if (_hiddenPlaying) {
      _hiddenPlaying = false;
      PlPlayerController.instance?.play();
    }
  }

  void toggleVisibility() {
    final window = _window;
    if (window == null) return;
    window.isVisible ? _hide() : show();
  }

  void dispose() {
    if (Platform.isWindows) {
      _channel.setMethodCallHandler(null);
    }
    _window?.removeListener(_windowId!);
    _window = null;
  }
}