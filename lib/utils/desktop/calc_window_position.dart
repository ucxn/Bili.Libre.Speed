import 'dart:ffi' hide Size;
import 'dart:io' show Platform;

import 'package:PiliBro/utils/storage_pref.dart';
import 'package:collection/collection.dart';
import 'package:ffi/ffi.dart' show calloc;
import 'package:flutter/rendering.dart' show Offset, Size;
import 'package:nativeapi/nativeapi.dart' as nativeapi;
import 'package:screen_retriever/screen_retriever.dart';

const _displayManager = nativeapi.DisplayManager.instance;

nativeapi.Rectangle calcWindowBounds() {
  final windowSize = Pref.windowSize;
  final offset = calcWindowPosition(windowSize);
  return nativeapi.Rectangle(
    x: offset.dx,
    y: offset.dy,
    width: windowSize.width,
    height: windowSize.height,
  );
}

Offset calcWindowPosition(Size windowSize) {
  final displays = _displayManager.getAll();
  final cursorPosition = _displayManager.getCursorPosition().toOffset();

  final currentDisplay =
      displays.firstWhereOrNull(
        (display) => (display.position.toOffset() & display.size.toSize())
            .contains(cursorPosition),
      ) ??
      _displayManager.getPrimary();

  if (currentDisplay == null) return .zero;

  final workArea = currentDisplay.workArea.toRect();

  final double visibleWidth = workArea.width;
  final double visibleHeight = workArea.height;

  final double visibleStartX = workArea.left;
  final double visibleStartY = workArea.top;

  final windowPosition = Pref.windowPosition;
  if (windowPosition != null) {
    try {
      final dx = windowPosition[0];
      final dy = windowPosition[1];
      if (dx >= visibleStartX &&
          dy >= visibleStartY &&
          dx < (visibleWidth - 30) &&
          dy < (visibleHeight - 30)) {
        return Offset(dx, dy);
      }
    } catch (_) {}
  }

  return Offset(
    visibleStartX + (visibleWidth / 2) - (windowSize.width / 2),
    visibleStartY + ((visibleHeight / 2) - (windowSize.height / 2)),
  );
}

final class _StartupInfoW extends Struct {
  @Uint32()
  external int cb;
  external Pointer<Void> lpReserved;
  external Pointer<Void> lpDesktop;
  external Pointer<Void> lpTitle;
  @Uint32()
  external int dwX;
  @Uint32()
  external int dwY;
  @Uint32()
  external int dwXSize;
  @Uint32()
  external int dwYSize;
  @Uint32()
  external int dwXCountChars;
  @Uint32()
  external int dwYCountChars;
  @Uint32()
  external int dwFillAttribute;
  @Uint32()
  external int dwFlags;
  @Uint16()
  external int wShowWindow;
  @Uint16()
  external int cbReserved2;
  external Pointer<Void> lpReserved2;
  external Pointer<Void> hStdInput;
  external Pointer<Void> hStdOutput;
  external Pointer<Void> hStdError;
}

enum WindowsStartupShow { normal, minimized, maximized }

/// 读取 Windows 快捷方式传入的初始窗口显示方式
WindowsStartupShow windowsStartupShow() {
  if (!Platform.isWindows) return .normal;
  final si = calloc<_StartupInfoW>()..ref.cb = sizeOf<_StartupInfoW>();
  try {
    DynamicLibrary.open('kernel32.dll')
        .lookupFunction<
          Void Function(Pointer<_StartupInfoW>),
          void Function(Pointer<_StartupInfoW>)
        >('GetStartupInfoW')(si);
    if (si.ref.dwFlags & 1 == 0) return .normal;
    return switch (si.ref.wShowWindow) {
      2 || 6 || 7 => .minimized,
      3 => .maximized,
      _ => .normal,
    };
  } finally {
    calloc.free(si);
  }
}