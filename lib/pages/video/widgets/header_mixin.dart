import 'package:PiliBro/common/widgets/button/icon_button.dart';
import 'package:PiliBro/pages/video/introduction/ugc/widgets/menu_row.dart';
import 'package:PiliBro/plugin/pl_player/controller.dart';
import 'package:PiliBro/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliBro/utils/extension/num_ext.dart';
import 'package:PiliBro/utils/filtering_text.dart';
import 'package:PiliBro/utils/page_utils.dart';
import 'package:PiliBro/utils/theme_utils.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

mixin HeaderMixin<T extends StatefulWidget> on State<T> {
  PlPlayerController get plPlayerController;

  bool get isFullScreen => plPlayerController.isFullScreen.value;

  ThemeData? get theme {
    if (plPlayerController.darkVideoPage) {
      return ThemeUtils.darkTheme;
    }
    return null;
  }

  Future<void>? showBottomSheet(
    StatefulWidgetBuilder builder, {
    ValueGetter<EdgeInsets>? padding,
  }) {
    final theme = this.theme;
    return PageUtils.showVideoBottomSheet(
      context,
      maxWidth: 512,
      padding: padding,
      child: theme != null
          ? Theme(
              data: theme,
              child: StatefulBuilder(builder: builder),
            )
          : StatefulBuilder(builder: builder),
    );
  }

  Widget resetBtn(ThemeData theme, Object def, VoidCallback onPressed) {
    return iconButton(
      tooltip: '默认值: $def',
      icon: const Icon(Icons.refresh),
      onPressed: onPressed,
      iconColor: theme.colorScheme.outline,
      size: 24,
      iconSize: 24,
    );
  }

  /// 弹幕功能
  void showSetDanmaku({bool isLive = false}) {
    // 屏蔽类型
    const blockTypesList = [
      (value: 2, label: '滚动'),
      (value: 5, label: '顶部'),
      (value: 4, label: '底部'),
      (value: 6, label: '彩色'),
      (value: 7, label: '高级'),
    ];

    final danmakuController = plPlayerController.danmakuController;

    final isFullScreen = this.isFullScreen;

    showBottomSheet(
      (context, setState) {
        final theme = Theme.of(context);

        void setOptions() => danmakuController?.updateOption(
          DanmakuOptions.get(
            notFullscreen: !isFullScreen,
            speed: plPlayerController.playbackSpeed,
          ),
        );

        const EdgeInsets sliderPadding = .symmetric(vertical: 16);

        final sliderTheme = SliderThemeData(
          trackHeight: 10,
          padding: const .symmetric(horizontal: 6),
          trackShape: const MSliderTrackShape(),
          thumbColor: theme.colorScheme.primary,
          activeTrackColor: theme.colorScheme.primary,
          inactiveTrackColor: theme.colorScheme.onInverseSurface,
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.0),
        );

        void updateLineHeight(double val, [bool round = true]) {
          if (val <= 0) return;
          DanmakuOptions.danmakuLineHeight = round ? val.toPrecision(1) : val;
          setState(() {});
          setOptions();
        }

        void updateMaxFps(double val) {
          DanmakuOptions.danmakuMaxFps = val.round();
          setState(() {});
          setOptions();
        }

        void updateDuration(double val, [bool round = true]) {
          if (val <= 0) return;
          DanmakuOptions.danmakuDuration = round ? val.toPrecision(1) : val;
          setState(() {});
          setOptions();
        }

        void updateStaticDuration(double val, [bool round = true]) {
          if (val <= 0) return;
          DanmakuOptions.danmakuStaticDuration = round ? val.toPrecision(1) : val;
          setState(() {});
          setOptions();
        }

        void updateFontSizeFS(double val, [bool round = true]) {
          if (val <= 0) return;
          DanmakuOptions.danmakuFontScaleFS = round ? val.toPrecision(2) : val;
          setState(() {});
          if (isFullScreen) {
            setOptions();
          }
        }

        void updateFontSize(double val, [bool round = true]) {
          if (val <= 0) return;
          DanmakuOptions.danmakuFontScale = round ? val.toPrecision(2) : val;
          setState(() {});
          if (!isFullScreen) {
            setOptions();
          }
        }

        void updateStrokeWidth(double val) {
          DanmakuOptions.danmakuStrokeWidth = val;
          setState(() {});
          setOptions();
        }

        void updateFontWeight(double val) {
          final w = val.toInt();
          if (w < 0 || w > 8) return;
          DanmakuOptions.danmakuFontWeight = w;
          setState(() {});
          setOptions();
        }

        void updateOpacity(double val, [bool round = true]) {
          plPlayerController.danmakuOpacity.value = round ? val.toPrecision(2) : val;
          setState(() {});
        }

        void updateShowArea(double val, [bool round = true]) {
          DanmakuOptions.danmakuShowArea = round ? val.toPrecision(1) : val;
          setState(() {});
          setOptions();
        }

        void updateDanmakuWeight(double val) {
          DanmakuOptions.danmakuWeight = val.toInt();
          setState(() {});
        }

        void onUpdateBlockType(int blockType, bool blocked) {
          if (blocked) {
            DanmakuOptions.blockTypes.remove(blockType);
          } else {
            DanmakuOptions.blockTypes.add(blockType);
          }
          DanmakuOptions.blockColorful = DanmakuOptions.blockTypes.contains(6);
          setState(() {});
          setOptions();
        }

        return Padding(
          padding: const EdgeInsets.all(12),
          child: Material(
            clipBehavior: Clip.hardEdge,
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.all(Radius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: SliderTheme(
                data: sliderTheme,
                child: ListView(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  children: [
                    const SizedBox(
                      height: 45,
                      child: Center(
                        child: Text('弹幕设置', style: TextStyle(fontSize: 14)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (!isLive) ...[
                      Row(
                        mainAxisAlignment: .spaceBetween,
                        children: [
                          _InlineNum('智能云屏蔽 ', '${DanmakuOptions.danmakuWeight}', suffix: ' 级', decimal: false, onSubmit: updateDanmakuWeight),
                          TextButton(
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () => Get
                              ..back()
                              ..toNamed(
                                '/danmakuBlock',
                                arguments: plPlayerController,
                              ),
                            child: Text(
                              "屏蔽管理(${plPlayerController.filters.count})",
                            ),
                          ),
                        ],
                      ),
                      Padding(
                        padding: sliderPadding,
                        child: Slider(
                          min: 0,
                          max: 11,
                          value: DanmakuOptions.danmakuWeight.clamp(0, 11).toDouble(),
                          divisions: 11,
                          label: DanmakuOptions.danmakuWeight.toString(),
                          onChanged: updateDanmakuWeight,
                        ),
                      ),
                    ],
                    const Text('按类型屏蔽'),
                    SingleChildScrollView(
                      scrollDirection: .horizontal,
                      padding: const .symmetric(vertical: 10),
                      child: Row(
                        spacing: 10,
                        children: blockTypesList.map(
                          (e) {
                            final blocked = DanmakuOptions.blockTypes.contains(
                              e.value,
                            );
                            return ActionRowLineItem(
                              onTap: () => onUpdateBlockType(e.value, blocked),
                              text: e.label,
                              selectStatus: blocked,
                            );
                          },
                        ).toList(),
                      ),
                    ),
                    const Text('其他'),
                    SingleChildScrollView(
                      scrollDirection: .horizontal,
                      padding: const .symmetric(vertical: 10),
                      child: Row(
                        spacing: 10,
                        children: [
                          ActionRowLineItem(
                            selectStatus: DanmakuOptions.danmakuMassiveMode,
                            onTap: () {
                              DanmakuOptions.danmakuMassiveMode =
                                  !DanmakuOptions.danmakuMassiveMode;
                              setState(() {});
                              setOptions();
                            },
                            text: '海量弹幕',
                          ),
                          ActionRowLineItem(
                            selectStatus: DanmakuOptions.danmakuStatic2Scroll,
                            onTap: () {
                              DanmakuOptions.danmakuStatic2Scroll =
                                  !DanmakuOptions.danmakuStatic2Scroll;
                              setState(() {});
                              setOptions();
                            },
                            text: '固定转滚动',
                          ),
                          ActionRowLineItem(
                            selectStatus: DanmakuOptions.danmakuFixedV,
                            onTap: () {
                              DanmakuOptions.danmakuFixedV =
                                  !DanmakuOptions.danmakuFixedV;
                              setState(() {});
                              setOptions();
                            },
                            text: '滚动弹幕固定速度',
                          ),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _InlineNum('显示区域 ', (DanmakuOptions.danmakuShowArea * 100).toStringAsFixed(1), suffix: '%', onSubmit: (v) => updateShowArea(v * 0.01, false)),
                        resetBtn(theme, '50.0%', () => updateShowArea(0.5)),
                      ],
                    ),
                    Padding(
                      padding: sliderPadding,
                      child: Slider(
                        min: 0.1,
                        max: 1,
                        value: DanmakuOptions.danmakuShowArea.clamp(0.1, 1.0),
                        divisions: 9,
                        label: '${DanmakuOptions.danmakuShowArea * 100}%',
                        onChanged: updateShowArea,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _InlineNum('不透明度 ', (plPlayerController.danmakuOpacity * 100).toStringAsFixed(1), suffix: '%', onSubmit: (v) => updateOpacity(v * 0.01, false)),
                        resetBtn(theme, '100.0%', () => updateOpacity(1.0)),
                      ],
                    ),
                    Padding(
                      padding: sliderPadding,
                      child: Slider(
                        min: 0,
                        max: 1,
                        value: plPlayerController.danmakuOpacity.value.clamp(0.0, 1.0),
                        divisions: 100,
                        label:
                            '${(plPlayerController.danmakuOpacity * 100).toStringAsFixed(1)}%',
                        onChanged: updateOpacity,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(child: _InlineNum('字体粗细 ', '${DanmakuOptions.danmakuFontWeight + 1}', suffix: '（可能无法精确调节）', decimal: false, onSubmit: (v) => updateFontWeight(v - 1))),
                        resetBtn(theme, 6, () => updateFontWeight(5)),
                      ],
                    ),
                    Padding(
                      padding: sliderPadding,
                      child: Slider(
                        min: 0,
                        max: 8,
                        value: DanmakuOptions.danmakuFontWeight.clamp(0, 8).toDouble(),
                        divisions: 8,
                        label: '${DanmakuOptions.danmakuFontWeight + 1}',
                        onChanged: updateFontWeight,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _InlineNum('描边粗细 ', '${DanmakuOptions.danmakuStrokeWidth}', onSubmit: updateStrokeWidth),
                        resetBtn(theme, 1.5, () => updateStrokeWidth(1.5)),
                      ],
                    ),
                    Padding(
                      padding: sliderPadding,
                      child: Slider(
                        min: 0,
                        max: 5,
                        value: DanmakuOptions.danmakuStrokeWidth.clamp(0.0, 5.0),
                        divisions: 10,
                        label: DanmakuOptions.danmakuStrokeWidth.toString(),
                        onChanged: updateStrokeWidth,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _InlineNum('字体大小 ', (DanmakuOptions.danmakuFontScale * 100).toStringAsFixed(1), suffix: '%', onSubmit: (v) => updateFontSize(v * 0.01, false)),
                        resetBtn(theme, '100.0%', () => updateFontSize(1.0)),
                      ],
                    ),
                    Padding(
                      padding: sliderPadding,
                      child: Slider(
                        min: 0.5,
                        max: 2.5,
                        value: DanmakuOptions.danmakuFontScale.clamp(0.5, 2.5),
                        divisions: 200,
                        label:
                            '${(DanmakuOptions.danmakuFontScale * 100).toStringAsFixed(1)}%',
                        onChanged: updateFontSize,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _InlineNum('全屏字体大小 ', (DanmakuOptions.danmakuFontScaleFS * 100).toStringAsFixed(1), suffix: '%', onSubmit: (v) => updateFontSizeFS(v * 0.01, false)),
                        resetBtn(theme, '120.0%', () => updateFontSizeFS(1.2)),
                      ],
                    ),
                    Padding(
                      padding: sliderPadding,
                      child: Slider(
                        min: 0.5,
                        max: 2.5,
                        value: DanmakuOptions.danmakuFontScaleFS.clamp(0.5, 2.5),
                        divisions: 200,
                        label:
                            '${(DanmakuOptions.danmakuFontScaleFS * 100).toStringAsFixed(1)}%',
                        onChanged: updateFontSizeFS,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _InlineNum('滚动弹幕时长 ', '${DanmakuOptions.danmakuDuration}', suffix: ' 秒', onSubmit: (v) => updateDuration(v, false)),
                        resetBtn(theme, 7.0, () => updateDuration(7.0)),
                      ],
                    ),
                    Padding(
                      padding: sliderPadding,
                      child: Slider(
                        min: 1,
                        max: 50,
                        value: DanmakuOptions.danmakuDuration.clamp(1.0, 50.0),
                        divisions: 49,
                        label: DanmakuOptions.danmakuDuration.toString(),
                        onChanged: updateDuration,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _InlineNum('静态弹幕时长 ', '${DanmakuOptions.danmakuStaticDuration}', suffix: ' 秒', onSubmit: (v) => updateStaticDuration(v, false)),
                        resetBtn(theme, 4.0, () => updateStaticDuration(4.0)),
                      ],
                    ),
                    Padding(
                      padding: sliderPadding,
                      child: Slider(
                        min: 1,
                        max: 50,
                        value: DanmakuOptions.danmakuStaticDuration.clamp(1.0, 50.0),
                        divisions: 49,
                        label: DanmakuOptions.danmakuStaticDuration.toString(),
                        onChanged: updateStaticDuration,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _InlineNum('弹幕行高 ', '${DanmakuOptions.danmakuLineHeight}', onSubmit: (v) => updateLineHeight(v, false)),
                        resetBtn(theme, 1.6, () => updateLineHeight(1.6)),
                      ],
                    ),
                    Padding(
                      padding: sliderPadding,
                      child: Slider(
                        min: 1.0,
                        max: 3.0,
                        value: DanmakuOptions.danmakuLineHeight.clamp(1.0, 3.0),
                        onChanged: updateLineHeight,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _InlineNum('弹幕帧率上限 ', '${DanmakuOptions.danmakuMaxFps}', display: DanmakuOptions.danmakuMaxFps == 0 ? '不限' : '${DanmakuOptions.danmakuMaxFps} fps', decimal: false, onSubmit: updateMaxFps),
                        resetBtn(theme, '不限', () => updateMaxFps(0)),
                      ],
                    ),
                    Padding(
                      padding: sliderPadding,
                      child: Slider(
                        min: 0,
                        max: 60,
                        divisions: 12,
                        value: DanmakuOptions.danmakuMaxFps
                            .clamp(0, 60)
                            .toDouble(),
                        label: DanmakuOptions.danmakuMaxFps == 0
                            ? '不限'
                            : '${DanmakuOptions.danmakuMaxFps} fps',
                        onChanged: updateMaxFps,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    )?.whenComplete(
      () => DanmakuOptions.save(plPlayerController.danmakuOpacity.value),
    );
  }
}

class _InlineNum extends StatefulWidget {
  const _InlineNum(
    this.label,
    this.edit, {
    this.display,
    this.suffix = '',
    this.decimal = true,
    required this.onSubmit,
  });

  final String label;
  final String edit;
  final String? display;
  final String suffix;
  final bool decimal;
  final ValueChanged<double> onSubmit;

  @override
  State<_InlineNum> createState() => _InlineNumState();
}

class _InlineNumState extends State<_InlineNum> {
  bool _editing = false;
  TextEditingController? _controller;
  FocusNode? _focusNode;

  void _startEdit() {
    (_controller ??= TextEditingController())
      ..text = widget.edit
      ..selection = TextSelection(baseOffset: 0, extentOffset: widget.edit.length);
    _focusNode ??= FocusNode()..addListener(_onFocusChange);
    setState(() => _editing = true);
    _focusNode!.requestFocus();
  }

  void _onFocusChange() {
    if (_editing && !(_focusNode?.hasFocus ?? false)) _commit();
  }

  void _commit() {
    if (!_editing) return;
    final text = _controller?.text.trim() ?? '';
    setState(() => _editing = false);
    final v = widget.decimal ? double.tryParse(text) : int.tryParse(text)?.toDouble();
    if (v != null) widget.onSubmit(v);
  }

  @override
  void dispose() {
    _focusNode?.removeListener(_onFocusChange);
    _focusNode?.dispose();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valueWidget = _editing
        ? IntrinsicWidth(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 40),
              child: TextField(
                controller: _controller,
                focusNode: _focusNode,
                autofocus: true,
                keyboardType: widget.decimal
                    ? const TextInputType.numberWithOptions(decimal: true)
                    : TextInputType.number,
                inputFormatters: widget.decimal
                    ? FilteringText.decimal
                    : [FilteringTextInputFormatter.digitsOnly],
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _commit(),
                onTapOutside: (_) => _commit(),
                style: DefaultTextStyle.of(context).style,
                decoration: const InputDecoration(
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  border: UnderlineInputBorder(),
                ),
              ),
            ),
          )
        : GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _startEdit,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: ColorScheme.of(context).primary.withValues(alpha: 0.45),
                  ),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                child: Text(widget.display ?? widget.edit),
              ),
            ),
          );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.label),
        valueWidget,
        if (widget.suffix.isNotEmpty)
          Flexible(child: Text(widget.suffix, overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}

class MSliderTrackShape extends RoundedRectSliderTrackShape {
  const MSliderTrackShape();

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    SliderThemeData? sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    const double trackHeight = 3;
    final double trackLeft = offset.dx;
    final double trackTop =
        offset.dy + (parentBox.size.height - trackHeight) * 0.5;
    final double trackWidth = parentBox.size.width;
    return Rect.fromLTWH(trackLeft, trackTop, trackWidth, trackHeight);
  }
}