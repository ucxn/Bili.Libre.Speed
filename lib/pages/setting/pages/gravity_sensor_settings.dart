import 'dart:math' as math;

import 'package:PiliBro/common/widgets/flutter/list_tile.dart';
import 'package:PiliBro/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliBro/common/widgets/view_safe_area.dart';
import 'package:PiliBro/pages/setting/widgets/select_dialog.dart';
import 'package:PiliBro/plugin/pl_player/utils/orientation_platform.dart';
import 'package:PiliBro/utils/gravity_sensor_config.dart';
import 'package:material_ui/material_ui.dart' hide ListTile;

const _degToRad = math.pi / 180.0;
const _radToDeg = 180.0 / math.pi;

const _flatModeLabels = <int, String>{
  0: '关闭（平放保持原方向）',
  1: '仅平放懒启（推荐，省电）',
  2: '监听期间常驻（无预热延迟，持续耗陀螺仪电）',
};

String _fmt(double v) {
  if (!v.isFinite) return v.toString();
  final s = double.parse(v.toStringAsPrecision(7)).toString();
  final trimmed = s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  return trimmed == '-0' ? '0' : trimmed;
}

Future<double?> showGravityNumberDialog(
  BuildContext context, {
  required String title,
  required double value,
  required double sliderMin,
  required double sliderMax,
  int? divisions,
  int sliderDecimals = 0,
  bool integer = false,
  String suffix = '',
  String? hint,
}) => showDialog<double>(
  context: context,
  builder: (_) => _GravityNumberDialog(
    title: title,
    value: value,
    sliderMin: sliderMin,
    sliderMax: sliderMax,
    divisions: divisions,
    sliderDecimals: sliderDecimals,
    integer: integer,
    suffix: suffix,
    hint: hint,
  ),
);

class _GravityNumberDialog extends StatefulWidget {
  const _GravityNumberDialog({
    required this.title,
    required this.value,
    required this.sliderMin,
    required this.sliderMax,
    required this.divisions,
    required this.sliderDecimals,
    required this.integer,
    required this.suffix,
    required this.hint,
  });

  final String title;
  final double value;
  final double sliderMin;
  final double sliderMax;
  final int? divisions;
  final int sliderDecimals;
  final bool integer;
  final String suffix;
  final String? hint;

  @override
  State<_GravityNumberDialog> createState() => _GravityNumberDialogState();
}

class _GravityNumberDialogState extends State<_GravityNumberDialog> {
  late double _value;
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _value = widget.value;
    _controller = TextEditingController(
      text: widget.integer ? widget.value.round().toString() : _fmt(widget.value),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _confirm() {
    final text = _controller.text.trim();
    final parsed = widget.integer
        ? int.tryParse(text)?.toDouble()
        : double.tryParse(text);
    if (parsed == null) return;
    Navigator.pop(context, parsed);
  }

  @override
  Widget build(BuildContext context) {
    final outline = Theme.of(context).colorScheme.outline;
    final sliderVal = _value.isFinite
        ? _value.clamp(widget.sliderMin, widget.sliderMax)
        : widget.sliderMin;
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Slider(
            value: sliderVal,
            min: widget.sliderMin,
            max: widget.sliderMax,
            divisions: widget.divisions,
            label: '${sliderVal.toStringAsFixed(widget.sliderDecimals)}${widget.suffix}',
            onChanged: (v) {
              final rounded = double.parse(v.toStringAsFixed(widget.sliderDecimals));
              setState(() {
                _value = rounded;
                _controller.text = widget.integer
                    ? rounded.round().toString()
                    : _fmt(rounded);
              });
            },
          ),
          TextField(
            controller: _controller,
            keyboardType: TextInputType.numberWithOptions(
              signed: true,
              decimal: !widget.integer,
            ),
            decoration: InputDecoration(
              labelText: '手动输入（不做范围校验）',
              suffixText: widget.suffix.isEmpty ? null : widget.suffix,
              isDense: true,
            ),
            onChanged: (text) {
              final parsed = double.tryParse(text.trim());
              if (parsed != null) setState(() => _value = parsed);
            },
            onSubmitted: (_) => _confirm(),
          ),
          if (widget.hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                widget.hint!,
                style: TextStyle(fontSize: 12, color: outline),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: Navigator.of(context).pop,
          child: Text('取消', style: TextStyle(color: outline)),
        ),
        TextButton(onPressed: _confirm, child: const Text('确定')),
      ],
    );
  }
}

class GravitySensorSettingsPage extends StatefulWidget {
  const GravitySensorSettingsPage({super.key});

  @override
  State<GravitySensorSettingsPage> createState() =>
      _GravitySensorSettingsPageState();
}

class _GravitySensorSettingsPageState extends State<GravitySensorSettingsPage> {
  Future<void> _save(int index, num rawValue) async {
    await GravitySensorConfig.setAt(index, rawValue);
    OrientationPlatform.syncLiveGravityConfig();
    if (mounted) setState(() {});
  }

  Future<void> _editNumber({
    required int index,
    required String title,
    required double current,
    required double min,
    required double max,
    int? divisions,
    int decimals = 0,
    required String suffix,
    required String hint,
    required num Function(double v) toRaw,
  }) async {
    final res = await showGravityNumberDialog(
      context,
      title: title,
      value: current,
      sliderMin: min,
      sliderMax: max,
      divisions: divisions,
      sliderDecimals: decimals,
      suffix: suffix,
      hint: hint,
    );
    if (res != null) await _save(index, toRaw(res));
  }

  Widget _tile(String title, String subtitle, VoidCallback onTap) => ListTile(
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_right),
    onTap: onTap,
  );

  @override
  Widget build(BuildContext context) {
    final c = GravitySensorConfig.raw;
    final flatHystDeg = c[GravitySensorConfig.flatHystRad].toDouble() * _radToDeg;
    final sectorDeg = math.atan(c[GravitySensorConfig.tanSector].toDouble()) * _radToDeg;
    final flatMode = c[GravitySensorConfig.flatMode].toInt();
    final flatStepDeg = c[GravitySensorConfig.flatStepRad].toDouble() * _radToDeg;
    final pauseBg = c[GravitySensorConfig.pauseInBackground].toInt() != 0;
    final accelMs = c[GravitySensorConfig.accelPeriodUs].toDouble() * 0.001;
    final gameMs = c[GravitySensorConfig.gameRotPeriodUs].toDouble() * 0.001;
    final minAccel2 = c[GravitySensorConfig.minTotalAccel2].toDouble();
    final minAccel = minAccel2 < 0 ? -math.sqrt(-minAccel2) : math.sqrt(minAccel2);
    final minYaw2 = c[GravitySensorConfig.minYawProj2].toDouble();
    final minYawDeg = (minYaw2 < 0
            ? -math.asin(math.sqrt(-minYaw2).clamp(0.0, 1.0))
            : math.asin(math.sqrt(minYaw2).clamp(0.0, 1.0))) *
        _radToDeg;
    final confirmMs = c[GravitySensorConfig.confirmDurationNs].toDouble() * 1e-6;
    final batchMs = c[GravitySensorConfig.batchLatencyUs].toDouble() * 0.001;

    return SimpleScaffold(
      appBar: AppBar(
        title: const Text('APP 重力传感器高级参数'),
        actions: [
          TextButton(
            onPressed: () async {
              await GravitySensorConfig.reset();
              OrientationPlatform.syncLiveGravityConfig();
              if (mounted) setState(() {});
            },
            child: const Text('恢复默认'),
          ),
        ],
      ),
      body: ViewSafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 64),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                '全局共用（含简单、高级及哥哥科技模式的三个生命周期），不随预设槽位切换；保存时直接换算为底层单位落盘。仅在启用 APP 重力监听时读取并生效。',
              ),
            ),
            _tile(
              '平放进入滞回',
              '${_fmt(flatHystDeg)}°',
              () => _editNumber(
                index: GravitySensorConfig.flatHystRad,
                title: '平放进入滞回',
                current: flatHystDeg,
                min: 0,
                max: 30,
                divisions: 30,
                suffix: '°',
                hint: '建议 0°–30°（默认 5°）。抬起后需放平到「抬起角减滞回」以下才进入平放区；设 0° 卡临界角会频繁开关陀螺仪。底层直接存为弧度。',
                toRaw: (v) => v * _degToRad,
              ),
            ),
            _tile(
              '倾斜四方向捕获半角',
              '${_fmt(sectorDeg)}°',
              () => _editNumber(
                index: GravitySensorConfig.tanSector,
                title: '倾斜四方向捕获半角',
                current: sectorDeg,
                min: 5,
                max: 44,
                divisions: 39,
                suffix: '°',
                hint: '建议 5°–44°（默认 25°）。落入各正轴正负半角内即切换，死区为 90°−2×半角；≥ 45° 时相邻 90° 方向会重叠，重叠区优先判为竖屏。底层直接存为 tan 值。',
                toRaw: (v) => math.tan(v * _degToRad),
              ),
            ),
            _tile(
              '平放融合传感器模式',
              _flatModeLabels[flatMode] ?? flatMode.toString(),
              () async {
                final res = await showDialog<int>(
                  context: context,
                  builder: (_) => SelectDialog<int>(
                    title: '平放融合传感器模式',
                    value: flatMode,
                    values: _flatModeLabels.entries
                        .map((e) => (e.key, e.value))
                        .toList(growable: false),
                  ),
                );
                if (res != null) await _save(GravitySensorConfig.flatMode, res);
              },
            ),
            _tile(
              '平放转动切换角',
              '${_fmt(flatStepDeg)}°',
              () => _editNumber(
                index: GravitySensorConfig.flatStepRad,
                title: '平放转动切换角',
                current: flatStepDeg,
                min: 46,
                max: 85,
                divisions: 39,
                suffix: '°',
                hint: '建议 46°–85°（默认 65°）。平放相对基准转够该角度切到下一方向，回切滞回为 2×切换角−90°；≤ 45° 会反向滞回，≤ 0° 停用平放步进。底层直接存为弧度。',
                toRaw: (v) => v * _degToRad,
              ),
            ),
            SwitchListTile(
              title: const Text('切后台自动暂停重力监听'),
              subtitle: const Text('在 Activity onStop 注销、onStart 恢复，避免后台挂音频服务时传感器常开；不影响分屏与画中画'),
              value: pauseBg,
              onChanged: (v) => _save(GravitySensorConfig.pauseInBackground, v ? 1 : 0),
            ),
            _tile(
              '加速度计采样间隔',
              '${_fmt(accelMs)} ms',
              () => _editNumber(
                index: GravitySensorConfig.accelPeriodUs,
                title: '加速度计采样间隔',
                current: accelMs,
                min: 20,
                max: 1000,
                divisions: 98,
                suffix: ' ms',
                hint: '建议 20–1000 ms（默认 200 ms）。底层直接存为微秒；0 对应系统最快档位（SENSOR_DELAY_FASTEST），实际频率受硬件驱动约束。',
                toRaw: (v) => (v * 1000.0).round(),
              ),
            ),
            _tile(
              '平放融合传感器采样间隔',
              '${_fmt(gameMs)} ms',
              () => _editNumber(
                index: GravitySensorConfig.gameRotPeriodUs,
                title: '平放融合传感器采样间隔',
                current: gameMs,
                min: 20,
                max: 1000,
                divisions: 98,
                suffix: ' ms',
                hint: '建议 20–1000 ms（默认 200 ms），仅 TYPE_GAME_ROTATION_VECTOR 注册时生效。底层直接存为微秒。',
                toRaw: (v) => (v * 1000.0).round(),
              ),
            ),
            _tile(
              '失重忽略阈值',
              '${_fmt(minAccel)} m/s²',
              () => _editNumber(
                index: GravitySensorConfig.minTotalAccel2,
                title: '失重忽略阈值',
                current: minAccel,
                min: 0,
                max: 6,
                divisions: 60,
                decimals: 1,
                suffix: ' m/s²',
                hint: '建议 0–6 m/s²（默认 1 m/s²，静止重力约 9.81）。三轴合加速度低于此值时丢弃该帧，≤ 0 关闭。底层直接存为带符号平方值。',
                toRaw: (v) => v * v.abs(),
              ),
            ),
            _tile(
              '平放奇异区屏蔽角',
              '${_fmt(minYawDeg)}°',
              () => _editNumber(
                index: GravitySensorConfig.minYawProj2,
                title: '平放奇异区屏蔽角',
                current: minYawDeg,
                min: 0,
                max: 30,
                divisions: 30,
                suffix: '°',
                hint: '建议 0°–30°（默认 12°）。机身顶部接近垂直指天或指地时跳过偏航角计算，仅抬起角拉到约 80°–90° 才可能触发。底层直接存为带符号 sin²。',
                toRaw: (v) {
                  final s = math.sin(v * _degToRad);
                  return s * s.abs();
                },
              ),
            ),
            _tile(
              '切换确认持续时间',
              confirmMs == 0 ? '关闭（0 ms）' : '${_fmt(confirmMs)} ms',
              () => _editNumber(
                index: GravitySensorConfig.confirmDurationNs,
                title: '切换确认持续时间',
                current: confirmMs,
                min: 0,
                max: 1000,
                divisions: 50,
                suffix: ' ms',
                hint: '建议 0–1000 ms（默认 0 ms 即立即切换）。目标方向需连续保持够久才上报，复用传感器事件时间戳，不额外读系统时钟；≤ 0 关闭。底层直接存为纳秒。',
                toRaw: (v) => (v * 1000000.0).round(),
              ),
            ),
            _tile(
              '传感器批处理延迟',
              batchMs == 0 ? '实时（0 ms）' : '${_fmt(batchMs)} ms',
              () => _editNumber(
                index: GravitySensorConfig.batchLatencyUs,
                title: '传感器批处理延迟',
                current: batchMs,
                min: 0,
                max: 2000,
                divisions: 40,
                suffix: ' ms',
                hint: '建议 0–2000 ms（默认 0 ms）。透传系统 registerListener 最大上报延迟，调大允许传感器中枢攒包唤醒以省电，但会增加旋转延迟。底层直接存为微秒。',
                toRaw: (v) => (v * 1000.0).round(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}