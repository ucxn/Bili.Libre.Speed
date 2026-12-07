import 'package:PiliBro/common/widgets/time_picker.dart' as pili;
import 'package:PiliBro/utils/cross_isp_ipv6.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

const String kGreenPAsset = 'assets/images/logo/launcher_p_green.png';

Future<(int, int)?> _pickSharedTimeRange(
  BuildContext context,
  int curStart,
  int curEnd,
) async {
  final sHour = curStart ~/ 60;
  final pickedStart = await pili.showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: sHour, minute: curStart - sHour * 60),
  );
  if (pickedStart == null || !context.mounted) return null;
  final eHour = curEnd ~/ 60;
  final pickedEnd = await pili.showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: eHour, minute: curEnd - eHour * 60),
  );
  if (pickedEnd == null) return null;
  final nextStart = pickedStart.hour * 60 + pickedStart.minute;
  final nextEnd = pickedEnd.hour * 60 + pickedEnd.minute;
  CrossIspIpv6.startMinutes = nextStart;
  CrossIspIpv6.endMinutes = nextEnd;
  CrossIspIpv6.compile();
  await GStorage.setting.putAll({
    SettingBoxKey.avoidCrossIspIpv6Start: nextStart,
    SettingBoxKey.avoidCrossIspIpv6End: nextEnd,
  });
  return (nextStart, nextEnd);
}

Future<(int, int)> _resetSharedTimeRange() async {
  const s = CrossIspIpv6.defaultStartMinutes;
  const e = CrossIspIpv6.defaultEndMinutes;
  CrossIspIpv6.startMinutes = s;
  CrossIspIpv6.endMinutes = e;
  CrossIspIpv6.compile();
  await GStorage.setting.putAll({
    SettingBoxKey.avoidCrossIspIpv6Start: s,
    SettingBoxKey.avoidCrossIspIpv6End: e,
  });
  return (s, e);
}

String _formatTimeRangeLabel(int start, int end) => start == end
    ? '全天生效（${CrossIspIpv6.formatMinutes(start)}）'
    : '${CrossIspIpv6.formatMinutes(start)} - ${CrossIspIpv6.formatMinutes(end)}';

/// 撑爆写法：拦截 PCDN / 异常节点 + 302 跳转探测
Future<void> showPcdnGuardDialog() {
  return SmartDialog.show(
    useSystem: true,
    clickMaskDismiss: true,
    animationType: SmartAnimationType.centerFade_otherSlide,
    builder: (_) => const _PcdnGuardDialog(),
  );
}

/// Flutter 原生全屏弹窗写法：回避跨网 IPv6
Future<void> showCrossIspIpv6Dialog() {
  return SmartDialog.show(
    useSystem: true,
    clickMaskDismiss: true,
    animationType: SmartAnimationType.centerFade_otherSlide,
    builder: (_) => const _CrossIspIpv6Dialog(),
  );
}

Widget _buildProbeScheduleRow({
  required int value,
  required ValueChanged<int> onChanged,
}) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: SizedBox(
      width: double.infinity,
      child: SegmentedButton<int>(
        showSelectedIcon: false,
        style: const ButtonStyle(
          visualDensity: VisualDensity.compact,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        segments: const [
          ButtonSegment<int>(
            value: CrossIspIpv6.probeAllDay,
            label: Text('全天'),
          ),
          ButtonSegment<int>(
            value: CrossIspIpv6.probeTimed,
            label: Text('定时'),
          ),
          ButtonSegment<int>(
            value: CrossIspIpv6.probeOff,
            label: Text('关闭'),
          ),
        ],
        selected: {value},
        onSelectionChanged: (selection) {
          final next = selection.first;
          if (next != value) onChanged(next);
        },
      ),
    ),
  );
}

Widget _buildCircleCheckRow({
  required ColorScheme colorScheme,
  required bool checked,
  required String title,
  required String subtitle,
  required VoidCallback onTap,
}) {
  return ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    leading: Icon(
      checked ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
      size: 22,
      color: checked ? colorScheme.primary : colorScheme.outline,
    ),
    title: Text(title),
    subtitle: Text(
      subtitle,
      style: TextStyle(fontSize: 12, color: colorScheme.outline),
    ),
    onTap: onTap,
  );
}

Widget _buildRightCheckRow({
  required ColorScheme colorScheme,
  required bool checked,
  required String title,
  required String subtitle,
  required VoidCallback onTap,
}) {
  return ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle: Text(
      subtitle,
      style: TextStyle(fontSize: 12, color: colorScheme.outline),
    ),
    trailing: checked
        ? Icon(Icons.check_rounded, size: 20, color: colorScheme.primary)
        : null,
    onTap: onTap,
  );
}

List<Widget> _buildToastModeOptions({
  required ColorScheme colorScheme,
  required int current,
  required ValueChanged<int> onSelect,
}) {
  final subStyle = TextStyle(fontSize: 12, color: colorScheme.outline);
  const options = [
    (CrossIspIpv6.toastOff, '关闭', '静默切换，全部命中兜底时也不提示'),
    (CrossIspIpv6.toastFallbackOnly, '仅全部命中兜底时提醒', '平时静默绕开异常节点，仅所有候选均命中退回原线路时提醒'),
    (CrossIspIpv6.toastAlways, '每次拦截切换都提醒', '只要触发拦截换线或全部命中兜底就弹 Toast 明示'),
  ];
  return [
    for (final (value, title, subtitle) in options)
      ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: Icon(
          current == value
              ? Icons.radio_button_checked
              : Icons.radio_button_unchecked,
          color: current == value ? colorScheme.primary : colorScheme.outline,
        ),
        title: Text(title),
        subtitle: Text(subtitle, style: subStyle),
        onTap: () {
          if (current != value) onSelect(value);
        },
      ),
  ];
}

class _PcdnGuardDialog extends StatefulWidget {
  const _PcdnGuardDialog();

  @override
  State<_PcdnGuardDialog> createState() => _PcdnGuardDialogState();
}

class _PcdnGuardDialogState extends State<_PcdnGuardDialog> {
  bool _blockPcdnDomain = CrossIspIpv6.blockPcdnDomain;
  bool _blockNonStdPort = CrossIspIpv6.blockNonStdPort;
  bool _blockIpHost = CrossIspIpv6.blockIpHost;
  bool _blockMinorIsp = CrossIspIpv6.blockMinorIsp;
  bool _staticFollowTime = CrossIspIpv6.staticFollowTime;
  int _pcdnProbeSchedule = CrossIspIpv6.pcdnProbeSchedule;
  bool _probeUseRedirect = CrossIspIpv6.probeUseRedirect;
  bool _probeTimeoutBlock = CrossIspIpv6.probeTimeoutBlock;
  int _nodeGuardToastMode = CrossIspIpv6.nodeGuardToastMode;
  int _start = CrossIspIpv6.startMinutes;
  int _end = CrossIspIpv6.endMinutes;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    final subStyle = TextStyle(fontSize: 12, color: colorScheme.outline);

    return AlertDialog(
      insetPadding: EdgeInsets.zero,
      shape: const RoundedRectangleBorder(),
      title: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.asset(
              kGreenPAsset,
              width: 26,
              height: 26,
              cacheWidth: 78,
            ),
          ),
          const SizedBox(width: 10),
          const Flexible(child: Text('拦截 PCDN / 异常节点')),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        height: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '静态特征拦截（零网络开销）',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
              _buildRightCheckRow(
                colorScheme: colorScheme,
                checked: _blockPcdnDomain,
                title: '拦截 P/MCDN 域名',
                subtitle: '命中内置 B 站高频 PCDN 子串即跳过，不发网络请求',
                onTap: () {
                  final v = !_blockPcdnDomain;
                  CrossIspIpv6.blockPcdnDomain = v;
                  CrossIspIpv6.compile();
                  CrossIspIpv6.invalidateHostCache();
                  GStorage.setting.put(
                    SettingBoxKey.nodeGuardBlockPcdnDomain,
                    v,
                  );
                  setState(() => _blockPcdnDomain = v);
                },
              ),
              _buildRightCheckRow(
                colorScheme: colorScheme,
                checked: _blockNonStdPort,
                title: '拦截非标准端口',
                subtitle: '跳过 80/443 以外端口的候选节点（如 8082、4483 等）',
                onTap: () {
                  final v = !_blockNonStdPort;
                  CrossIspIpv6.blockNonStdPort = v;
                  CrossIspIpv6.compile();
                  CrossIspIpv6.invalidateHostCache();
                  GStorage.setting.put(
                    SettingBoxKey.nodeGuardBlockNonStdPort,
                    v,
                  );
                  setState(() => _blockNonStdPort = v);
                },
              ),
              _buildRightCheckRow(
                colorScheme: colorScheme,
                checked: _blockIpHost,
                title: '拦截纯 IP 节点',
                subtitle: '跳过主机名为纯 IPv4 / IPv6 地址的候选节点',
                onTap: () {
                  final v = !_blockIpHost;
                  CrossIspIpv6.blockIpHost = v;
                  CrossIspIpv6.compile();
                  CrossIspIpv6.invalidateHostCache();
                  GStorage.setting.put(SettingBoxKey.nodeGuardBlockIpHost, v);
                  setState(() => _blockIpHost = v);
                },
              ),
              _buildRightCheckRow(
                colorScheme: colorScheme,
                checked: _blockMinorIsp,
                title: '拦截小众运营商边缘节点',
                subtitle: '跳过广电(gd)、鹏博士(fx)、华数(wasu)、蓝汛(cc)、首云(se)边缘节点',
                onTap: () {
                  final v = !_blockMinorIsp;
                  CrossIspIpv6.blockMinorIsp = v;
                  CrossIspIpv6.compile();
                  CrossIspIpv6.invalidateHostCache();
                  GStorage.setting.put(SettingBoxKey.nodeGuardBlockMinorIsp, v);
                  setState(() => _blockMinorIsp = v);
                },
              ),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('静态拦截跟随共享时间段'),
                subtitle: Text('关闭为全天生效；开启后搭便车共用同一个单次定时器', style: subStyle),
                trailing: Transform.scale(
                  scale: 0.78,
                  alignment: Alignment.centerRight,
                  child: Switch(
                    value: _staticFollowTime,
                    onChanged: (v) {
                      CrossIspIpv6.staticFollowTime = v;
                      CrossIspIpv6.compile();
                      GStorage.setting.put(
                        SettingBoxKey.nodeGuardStaticFollowTime,
                        v,
                      );
                      setState(() => _staticFollowTime = v);
                    },
                  ),
                ),
                onTap: () {
                  final v = !_staticFollowTime;
                  CrossIspIpv6.staticFollowTime = v;
                  CrossIspIpv6.compile();
                  GStorage.setting.put(
                    SettingBoxKey.nodeGuardStaticFollowTime,
                    v,
                  );
                  setState(() => _staticFollowTime = v);
                },
              ),
              const Divider(height: 16),
              Text(
                '302 跳转探测',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
              Text(
                '检测 302 背后隐藏的异常边缘节点（定时模式跟随共享时间段）',
                style: subStyle,
              ),
              _buildProbeScheduleRow(
                value: _pcdnProbeSchedule,
                onChanged: (v) {
                  CrossIspIpv6.pcdnProbeSchedule = v;
                  CrossIspIpv6.compile();
                  CrossIspIpv6.invalidateHostCache();
                  GStorage.setting.put(SettingBoxKey.nodeGuardProbeSchedule, v);
                  setState(() => _pcdnProbeSchedule = v);
                },
              ),
              if (_pcdnProbeSchedule != CrossIspIpv6.probeOff) ...[
                _buildCircleCheckRow(
                  colorScheme: colorScheme,
                  checked: _probeUseRedirect,
                  title: '放行后改用 302 边缘直链',
                  subtitle: '放行后改用 302 边缘直链起播，省去播放器二次跳转；与跨网IPv6侧原理上只能一致',
                  onTap: () {
                    final v = !_probeUseRedirect;
                    CrossIspIpv6.probeUseRedirect = v;
                    CrossIspIpv6.compile();
                    CrossIspIpv6.invalidateHostCache();
                    GStorage.setting.put(
                      SettingBoxKey.nodeGuardProbeUseRedirect,
                      v,
                    );
                    setState(() => _probeUseRedirect = v);
                  },
                ),
                _buildCircleCheckRow(
                  colorScheme: colorScheme,
                  checked: _probeTimeoutBlock,
                  title: '探测超时（1.2s）跳过该节点',
                  subtitle: '开启时超时视为异常顺延下一候选；关闭时超时直接放行原线路不挡起播；异网IPv6侧也遵循此设置',
                  onTap: () {
                    final v = !_probeTimeoutBlock;
                    CrossIspIpv6.probeTimeoutBlock = v;
                    CrossIspIpv6.invalidateHostCache();
                    GStorage.setting.put(
                      SettingBoxKey.nodeGuardProbeTimeoutBlock,
                      v,
                    );
                    setState(() => _probeTimeoutBlock = v);
                  },
                ),
              ],
              if (_staticFollowTime ||
                  _pcdnProbeSchedule == CrossIspIpv6.probeTimed) ...[
                const Divider(height: 16),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('共享时间段：${_formatTimeRangeLabel(_start, _end)}'),
                  subtitle: Text(
                    '与「回避跨网 IPv6」共用同一时间窗口与单一定时器（起止相同为全天）',
                    style: subStyle,
                  ),
                  trailing: TextButton(
                    onPressed: () async {
                      final (s, e) = await _resetSharedTimeRange();
                      if (!mounted) return;
                      setState(() {
                        _start = s;
                        _end = e;
                      });
                    },
                    child: const Text('17-23'),
                  ),
                  onTap: () async {
                    final picked = await _pickSharedTimeRange(
                      context,
                      _start,
                      _end,
                    );
                    if (picked == null || !mounted) return;
                    setState(() {
                      _start = picked.$1;
                      _end = picked.$2;
                    });
                  },
                ),
              ],
              const Divider(height: 16),
              Text(
                '命中异常节点时提醒',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
              ..._buildToastModeOptions(
                colorScheme: colorScheme,
                current: _nodeGuardToastMode,
                onSelect: (v) {
                  CrossIspIpv6.nodeGuardToastMode = v;
                  GStorage.setting.put(SettingBoxKey.nodeGuardToastMode, v);
                  setState(() => _nodeGuardToastMode = v);
                },
              ),
            ],
          ),
        ),
      ),
      actions: const [
        TextButton(
          onPressed: SmartDialog.dismiss,
          child: Text('关闭'),
        ),
      ],
    );
  }
}

class _CrossIspIpv6Dialog extends StatefulWidget {
  const _CrossIspIpv6Dialog();

  @override
  State<_CrossIspIpv6Dialog> createState() => _CrossIspIpv6DialogState();
}

class _CrossIspIpv6DialogState extends State<_CrossIspIpv6Dialog> {
  bool _enabled = CrossIspIpv6.enabled;
  int _mode = CrossIspIpv6.mode;
  int _matrix = CrossIspIpv6.matrix;
  int _start = CrossIspIpv6.startMinutes;
  int _end = CrossIspIpv6.endMinutes;
  bool _strict = CrossIspIpv6.strictMatch;
  int _toastMode = CrossIspIpv6.toastMode;
  int _ipv6ProbeSchedule = CrossIspIpv6.ipv6ProbeSchedule;
  bool _directHostCache = CrossIspIpv6.directHostCache;
  bool _cacheAudit = CrossIspIpv6.cacheAudit;

  int? _localPrefix = CrossIspIpv6.cachedLocalPrefix;
  late bool _probing = _localPrefix == null;

  @override
  void initState() {
    super.initState();
    if (_probing) {
      CrossIspIpv6.getLocalPrefix(forceRefresh: true).then((p) {
        if (!mounted) return;
        setState(() {
          _localPrefix = p;
          _probing = false;
        });
      });
    }
  }

  Future<void> _refreshLocalPrefix() async {
    if (_probing) return;
    setState(() => _probing = true);
    final p = await CrossIspIpv6.getLocalPrefix(forceRefresh: true);
    if (!mounted) return;
    setState(() {
      _localPrefix = p;
      _probing = false;
    });
  }

  void _toggleMatrixBit(int localIdx, int remoteIdx) {
    final next = _matrix ^ (1 << (localIdx * 3 + remoteIdx));
    CrossIspIpv6.matrix = next;
    CrossIspIpv6.invalidateHostCache();
    GStorage.setting.put(SettingBoxKey.avoidCrossIspIpv6Matrix, next);
    setState(() => _matrix = next);
  }

  Widget _buildCacheToggleRow({
    required ColorScheme colorScheme,
    required String title,
    required String subtitle,
    required bool value,
    required String onLabel,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 14)),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12, color: colorScheme.outline),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              visualDensity: const VisualDensity(horizontal: -2, vertical: -3),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              textStyle: const TextStyle(fontSize: 12),
            ),
            segments: [
              const ButtonSegment<bool>(value: false, label: Text('关闭')),
              ButtonSegment<bool>(value: true, label: Text(onLabel)),
            ],
            selected: {value},
            onSelectionChanged: (s) {
              final next = s.first;
              if (next != value) onChanged(next);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildModeOption({
    required ColorScheme colorScheme,
    required int value,
    required String title,
    required String subtitle,
  }) {
    final selected = _mode == value;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        color: selected ? colorScheme.primary : colorScheme.outline,
      ),
      title: Text(title),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 12, color: colorScheme.outline),
      ),
      onTap: () {
        if (_mode == value) return;
        CrossIspIpv6.mode = value;
        CrossIspIpv6.invalidateHostCache();
        GStorage.setting.put(SettingBoxKey.avoidCrossIspIpv6Mode, value);
        setState(() => _mode = value);
      },
    );
  }

  Widget _buildMatrixTable(ColorScheme colorScheme) {
    const isps = CrossIspIpv6.matrixIsps;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '3×3 运营商拦截矩阵（勾选 = 拦截）',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  Text(
                    '纵行 = 本端宽带　横列 = 对端节点',
                    style: TextStyle(
                      fontSize: 11,
                      color: colorScheme.outline,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () {
                CrossIspIpv6.matrix = CrossIspIpv6.defaultMatrix;
                CrossIspIpv6.invalidateHostCache();
                GStorage.setting.put(
                  SettingBoxKey.avoidCrossIspIpv6Matrix,
                  CrossIspIpv6.defaultMatrix,
                );
                setState(() => _matrix = CrossIspIpv6.defaultMatrix);
              },
              child: const Text('恢复默认'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Table(
          border: TableBorder.all(
            color: colorScheme.outlineVariant,
            width: 0.8,
          ),
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            TableRow(
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.5,
                ),
              ),
              children: [
                CustomPaint(
                  painter: _DiagonalCellPainter(colorScheme.outlineVariant),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 4,
                      horizontal: 6,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Align(
                          alignment: Alignment.topRight,
                          child: Text(
                            '对端 →',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.bottomLeft,
                          child: Text(
                            '↓ 本端',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                for (final isp in isps)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 6,
                      horizontal: 2,
                    ),
                    child: Column(
                      children: [
                        Text(isp.name, style: const TextStyle(fontSize: 13)),
                        Text(
                          isp.prefix.toRadixString(16),
                          style: TextStyle(
                            fontSize: 11,
                            color: colorScheme.outline,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            for (var li = 0; li < isps.length; li++)
              TableRow(
                children: [
                  ColoredBox(
                    color: colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.35,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 6,
                        horizontal: 4,
                      ),
                      child: Column(
                        children: [
                          Text(
                            isps[li].name,
                            style: const TextStyle(fontSize: 13),
                          ),
                          Text(
                            isps[li].prefix.toRadixString(16),
                            style: TextStyle(
                              fontSize: 11,
                              color: colorScheme.outline,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  for (var ri = 0; ri < isps.length; ri++)
                    Center(
                      child: Checkbox(
                        value: ((_matrix >> (li * 3 + ri)) & 1) != 0,
                        visualDensity: VisualDensity.compact,
                        onChanged: (_) => _toggleMatrixBit(li, ri),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    final subStyle = TextStyle(fontSize: 12, color: colorScheme.outline);
    final localStatus = _probing
        ? '正在检测本机 IPv6...'
        : switch (_localPrefix) {
            null => '尚未检测',
            <= 0 => '未检测到公网 IPv6（当前不会触发跨网拦截）',
            final p => CrossIspIpv6.describePrefix(p),
          };

    return Dialog.fullscreen(
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('回避跨网 IPv6', style: TextStyle(fontSize: 22)),
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('启用回避跨网 IPv6'),
                        subtitle: Text(
                          '按 CDN 顺序逐个拦截跨运营商的 /16 前缀，缓解网间结算带来的卡顿',
                          style: subStyle,
                        ),
                        value: _enabled,
                        onChanged: (v) {
                          CrossIspIpv6.enabled = v;
                          CrossIspIpv6.compile();
                          CrossIspIpv6.invalidateHostCache();
                          GStorage.setting.put(
                            SettingBoxKey.avoidCrossIspIpv6Enable,
                            v,
                          );
                          setState(() => _enabled = v);
                        },
                      ),
                      const Divider(height: 16),
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('跨网切换时提醒'),
                        trailing: DropdownButton<int>(
                          value: _toastMode,
                          underline: const SizedBox.shrink(),
                          items: const [
                            DropdownMenuItem<int>(
                              value: CrossIspIpv6.toastOff,
                              child: Text('关闭'),
                            ),
                            DropdownMenuItem<int>(
                              value: CrossIspIpv6.toastFallbackOnly,
                              child: Text('仅兜底时提醒'),
                            ),
                            DropdownMenuItem<int>(
                              value: CrossIspIpv6.toastAlways,
                              child: Text('每次都提醒'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v == null || v == _toastMode) return;
                            CrossIspIpv6.toastMode = v;
                            GStorage.setting.put(
                              SettingBoxKey.avoidCrossIspIpv6ToastMode,
                              v,
                            );
                            setState(() => _toastMode = v);
                          },
                        ),
                      ),
                      const Divider(height: 16),
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('当前本机 IPv6 前缀'),
                        subtitle: Text(localStatus, style: subStyle),
                        trailing: TextButton(
                          onPressed: _probing ? null : _refreshLocalPrefix,
                          child: const Text('刷新'),
                        ),
                      ),
                      const Divider(height: 16),
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '共享生效时间段：${_formatTimeRangeLabel(_start, _end)}',
                        ),
                        subtitle: Text(
                          '点击依次选择开始与结束时间（起止相同为全天生效且不挂定时器；静态拦截与 302 定时探测共用此唯一定时器）',
                          style: subStyle,
                        ),
                        trailing: TextButton(
                          onPressed: () async {
                            final (s, e) = await _resetSharedTimeRange();
                            if (!mounted) return;
                            setState(() {
                              _start = s;
                              _end = e;
                            });
                          },
                          child: const Text('17-23'),
                        ),
                        onTap: () async {
                          final picked = await _pickSharedTimeRange(
                            context,
                            _start,
                            _end,
                          );
                          if (picked == null || !mounted) return;
                          setState(() {
                            _start = picked.$1;
                            _end = picked.$2;
                          });
                        },
                      ),
                      const Divider(height: 16),
                      Text(
                        '302 跳转探测',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        '剥离 302 跳转并复核边缘节点 IPv6 归属（定时模式跟随上方共享时间段）',
                        style: subStyle,
                      ),
                      _buildProbeScheduleRow(
                        value: _ipv6ProbeSchedule,
                        onChanged: (v) {
                          CrossIspIpv6.ipv6ProbeSchedule = v;
                          CrossIspIpv6.compile();
                          CrossIspIpv6.invalidateHostCache();
                          GStorage.setting.put(
                            SettingBoxKey.avoidCrossIspIpv6ProbeSchedule,
                            v,
                          );
                          setState(() => _ipv6ProbeSchedule = v);
                        },
                      ),
                      const SizedBox(height: 4),
                      _buildCacheToggleRow(
                        colorScheme: colorScheme,
                        title: '直连域名进程内免复探',
                        subtitle: '首跳未跳转的直连域名在本次运行期间免去重复 302 探测，降低后续起播延迟',
                        value: _directHostCache,
                        onLabel: '开启',
                        onChanged: (v) {
                          CrossIspIpv6.directHostCache = v;
                          if (!v) CrossIspIpv6.invalidateHostCache();
                          GStorage.setting.put(
                            SettingBoxKey.nodeGuardDirectHostCache,
                            v,
                          );
                          setState(() => _directHostCache = v);
                        },
                      ),
                      _buildCacheToggleRow(
                        colorScheme: colorScheme,
                        title: '缓存后台复核',
                        subtitle:
                            '开启后命中缓存依然零等待起播，同时在后台静默复测直连名单与页内拦截名单，仅在直连翻脸 302 或页内误杀时弹出紫色提示',
                        value: _cacheAudit,
                        onLabel: '复核',
                        onChanged: (v) {
                          CrossIspIpv6.cacheAudit = v;
                          GStorage.setting.put(
                            SettingBoxKey.nodeGuardCacheAudit,
                            v,
                          );
                          setState(() => _cacheAudit = v);
                        },
                      ),
                      const Divider(height: 16),
                      Text(
                        '拦截模式',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      _buildModeOption(
                        colorScheme: colorScheme,
                        value: CrossIspIpv6.modeAll,
                        title: '全部',
                        subtitle: '凡目标 IPv6 的 /16 前缀与本机不同即拦截（默认，覆盖全部运营商）',
                      ),
                      _buildModeOption(
                        colorScheme: colorScheme,
                        value: CrossIspIpv6.modeMatrix,
                        title: '3×3 运营商正交',
                        subtitle: '仅按下方联通、移动、电信 3×3 勾选矩阵拦截',
                      ),
                      if (_mode == CrossIspIpv6.modeMatrix) ...[
                        const SizedBox(height: 8),
                        _buildMatrixTable(colorScheme),
                      ],
                      const Divider(height: 16),
                      Text(
                        '多条 IPv6 判定方式',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          !_strict
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked,
                          color: !_strict
                              ? colorScheme.primary
                              : colorScheme.outline,
                        ),
                        title: const Text('白名单模式（首条优先，默认）'),
                        subtitle: Text(
                          '信任系统最长前缀匹配排序，只看首选 IPv6，同网即放行',
                          style: subStyle,
                        ),
                        onTap: () {
                          if (!_strict) return;
                          CrossIspIpv6.strictMatch = false;
                          CrossIspIpv6.invalidateHostCache();
                          GStorage.setting.put(
                            SettingBoxKey.avoidCrossIspIpv6Strict,
                            false,
                          );
                          setState(() => _strict = false);
                        },
                      ),
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          _strict
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked,
                          color: _strict
                              ? colorScheme.primary
                              : colorScheme.outline,
                        ),
                        title: const Text('黑名单模式（严查全部）'),
                        subtitle: Text(
                          '域名返回的多条 IPv6 中只要混入跨网前缀即拦截',
                          style: subStyle,
                        ),
                        onTap: () {
                          if (_strict) return;
                          CrossIspIpv6.strictMatch = true;
                          CrossIspIpv6.invalidateHostCache();
                          GStorage.setting.put(
                            SettingBoxKey.avoidCrossIspIpv6Strict,
                            true,
                          );
                          setState(() => _strict = true);
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: SmartDialog.dismiss,
                    child: Text('关闭'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DiagonalCellPainter extends CustomPainter {
  const _DiagonalCellPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      Offset.zero,
      Offset(size.width, size.height),
      Paint()
        ..color = color
        ..strokeWidth = 0.8,
    );
  }

  @override
  bool shouldRepaint(_DiagonalCellPainter oldDelegate) =>
      oldDelegate.color != color;
}