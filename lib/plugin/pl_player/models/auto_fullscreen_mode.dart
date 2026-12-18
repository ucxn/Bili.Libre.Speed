import 'package:PiliBro/models/common/enum_with_label.dart';

enum AutoFullscreenMode implements EnumWithLabel {
  off('关闭'),
  landscape('画面已横屏时'),
  sameAxis('画面与视频同向时'),
  always('总是'),
  physicalLandscape('机身物理横着时（含画面尚竖）'),
  physicalMismatchLandscape('画面尚竖但机身已横着时'),
  physicalSameAxis('机身物理与视频同向时'),
  ;

  @override
  final String label;
  const AutoFullscreenMode(this.label);

  bool get needsPhysical => index >= physicalLandscape.index;

  bool allows({
    required bool screenLandscape,
    required bool videoVertical,
    bool? physicalLandscape,
  }) => switch (this) {
    off => false,
    landscape => screenLandscape,
    sameAxis => screenLandscape != videoVertical,
    always => true,
    AutoFullscreenMode.physicalLandscape =>
      physicalLandscape ?? screenLandscape,
    physicalMismatchLandscape =>
      !screenLandscape && (physicalLandscape ?? false),
    physicalSameAxis => (physicalLandscape ?? screenLandscape) != videoVertical,
  };
}