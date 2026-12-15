import 'package:PiliBro/utils/desktop/window_controller.dart';

export 'package:brother_orientation/brother_orientation.dart'
    show
        androidRequestedOrientationMode,
        applyAutoOrientationMask,
        applyStartupSystemBar,
        followSystemMode,
        fullMode,
        fullSensorMode,
        hideSystemBar,
        landscapeLeftMode,
        landscapeRightMode,
        lockedMode,
        portraitDownMode,
        portraitUpMode,
        setSystemBarMask,
        showSystemBar,
        showSystemBar_;

bool _isDesktopFullScreen = false;

void enterDesktopFullScreen({bool inAppFullScreen = false}) {
  if (!inAppFullScreen && !_isDesktopFullScreen) {
    WindowController.instance.window?.isFullScreen = _isDesktopFullScreen =
        true;
  }
}

void exitDesktopFullScreen() {
  if (_isDesktopFullScreen) {
    WindowController.instance.window?.isFullScreen = _isDesktopFullScreen =
        false;
  }
}