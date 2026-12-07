import 'package:PiliBro/common/widgets/time_picker.dart' as pili;
import 'package:PiliBro/utils/cross_isp_ipv6.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

Future<void> showCrossIspIpv6Dialog() {
  return SmartDialog.show(
    useSystem: true,
    clickMaskDismiss: true,
    animationType: SmartAnimationType.centerFade_otherSlide,
    builder: (_) => const _CrossIspIpv6Dialog(),
  );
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
  bool _showToast = CrossIspIpv6.showToast;
  bool _blockPcdnDomain = CrossIspIpv6.blockPcdnDomain;
  bool _blockNonStdPort = CrossIspIpv6.blockNonStdPort;
  bool _blockIpHost = CrossIspIpv6.blockIpHost;
  int _redirectProbeMode = CrossIspIpv6.redirectProbeMode;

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

  Future<void> _pickTimeRange() async {
    final sHour = _start ~/ 60;
    final pickedStart = await pili.showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: sHour, minute: _start - sHour * 60),
    );
    if (pickedStart == null || !mounted) return;
    final eHour = _end ~/ 60;
    final pickedEnd = await pili.showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: eHour, minute: _end - eHour * 60),
    );
    if (pickedEnd == null || !mounted) return;
    final nextStart = pickedStart.hour * 60 + pickedStart.minute;
    final nextEnd = pickedEnd.hour * 60 + pickedEnd.minute;
    CrossIspIpv6.startMinutes = nextStart;
    CrossIspIpv6.endMinutes = nextEnd;
    await GStorage.setting.put(SettingBoxKey.avoidCrossIspIpv6Start, nextStart);
    await GStorage.setting.put(SettingBoxKey.avoidCrossIspIpv6End, nextEnd);
    if (!mounted) return;
    setState(() {
      _start = nextStart;
      _end = nextEnd;
    });
  }

  Future<void> _resetTimeRange() async {
    CrossIspIpv6.startMinutes = CrossIspIpv6.defaultStartMinutes;
    CrossIspIpv6.endMinutes = CrossIspIpv6.defaultEndMinutes;
    await GStorage.setting.put(
      SettingBoxKey.avoidCrossIspIpv6Start,
      CrossIspIpv6.defaultStartMinutes,
    );
    await GStorage.setting.put(
      SettingBoxKey.avoidCrossIspIpv6End,
      CrossIspIpv6.defaultEndMinutes,
    );
    if (!mounted) return;
    setState(() {
      _start = CrossIspIpv6.defaultStartMinutes;
      _end = CrossIspIpv6.defaultEndMinutes;
    });
  }

  void _toggleMatrixBit(int localIdx, int remoteIdx) {
    final next = _matrix ^ (1 << (localIdx * 3 + remoteIdx));
    CrossIspIpv6.matrix = next;
    CrossIspIpv6.invalidateHostCache();
    GStorage.setting.put(SettingBoxKey.avoidCrossIspIpv6Matrix, next);
    setState(() => _matrix = next);
  }

  Widget _buildProbeOption({
    required ColorScheme colorScheme,
    required int value,
    required String title,
    required String subtitle,
  }) {
    final selected = _redirectProbeMode == value;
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
        if (_redirectProbeMode == value) return;
        CrossIspIpv6.redirectProbeMode = value;
        CrossIspIpv6.invalidateHostCache();
        GStorage.setting.put(SettingBoxKey.nodeGuardRedirectProbe, value);
        setState(() => _redirectProbeMode = value);
      },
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
    final isps = CrossIspIpv6.matrixIsps;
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
    final localStatus = _probing
        ? '正在检测本机 IPv6...'
        : switch (_localPrefix) {
            null => '尚未检测',
            <= 0 => '未检测到公网 IPv6（当前不会触发拦截）',
            final p => CrossIspIpv6.describePrefix(p),
          };
    final timeLabel = _start == _end
        ? '全天生效（${CrossIspIpv6.formatMinutes(_start)}）'
        : '${CrossIspIpv6.formatMinutes(_start)} - ${CrossIspIpv6.formatMinutes(_end)}';

    return AlertDialog(
      insetPadding: EdgeInsets.zero,
      shape: const RoundedRectangleBorder(),
      title: const Text('节点拦截与回避跨网IPv6'),
      content: SizedBox(
        width: double.maxFinite,
        height: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '静态节点拦截（全天生效，零网络开销）',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('拦截 PCDN / MCDN 域名'),
                subtitle: Text(
                  '命中内置 B 站高频 PCDN 子串即跳过，不走网络探测',
                  style: TextStyle(fontSize: 12, color: colorScheme.outline),
                ),
                value: _blockPcdnDomain,
                onChanged: (v) {
                  CrossIspIpv6.blockPcdnDomain = v;
                  CrossIspIpv6.invalidateHostCache();
                  GStorage.setting.put(
                    SettingBoxKey.nodeGuardBlockPcdnDomain,
                    v,
                  );
                  setState(() => _blockPcdnDomain = v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('拦截非标准端口'),
                subtitle: Text(
                  '跳过 80 / 443 以外端口的候选节点（如 8082、4483 等）',
                  style: TextStyle(fontSize: 12, color: colorScheme.outline),
                ),
                value: _blockNonStdPort,
                onChanged: (v) {
                  CrossIspIpv6.blockNonStdPort = v;
                  CrossIspIpv6.invalidateHostCache();
                  GStorage.setting.put(
                    SettingBoxKey.nodeGuardBlockNonStdPort,
                    v,
                  );
                  setState(() => _blockNonStdPort = v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('拦截纯 IP 节点'),
                subtitle: Text(
                  '跳过主机名为纯 IPv4 / IPv6 地址的候选节点',
                  style: TextStyle(fontSize: 12, color: colorScheme.outline),
                ),
                value: _blockIpHost,
                onChanged: (v) {
                  CrossIspIpv6.blockIpHost = v;
                  CrossIspIpv6.invalidateHostCache();
                  GStorage.setting.put(
                    SettingBoxKey.nodeGuardBlockIpHost,
                    v,
                  );
                  setState(() => _blockIpHost = v);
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
              _buildProbeOption(
                colorScheme: colorScheme,
                value: CrossIspIpv6.probeOff,
                title: '关闭',
                subtitle: '不发探测请求，零额外延迟（仅拦截首跳可见的异常节点）',
              ),
              _buildProbeOption(
                colorScheme: colorScheme,
                value: CrossIspIpv6.probeKeepOriginal,
                title: '探测并保留原链接（推荐）',
                subtitle: '拦截 302 隐藏的 PCDN / 跨网边缘，放行后仍用原调度链接起播',
              ),
              _buildProbeOption(
                colorScheme: colorScheme,
                value: CrossIspIpv6.probeUseRedirect,
                title: '探测并直连 302 边缘节点',
                subtitle: '放行后改用 302 边缘直链起播，省去播放器重复跳转',
              ),
              const Divider(height: 16),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('启用回避跨网IPv6'),
                subtitle: Text(
                  '按CDN顺序逐个拦截跨运营商的/16，缓解网间结算带来的卡顿',
                  style: TextStyle(fontSize: 12, color: colorScheme.outline),
                ),
                value: _enabled,
                onChanged: (v) {
                  CrossIspIpv6.enabled = v;
                  CrossIspIpv6.invalidateHostCache();
                  GStorage.setting.put(
                    SettingBoxKey.avoidCrossIspIpv6Enable,
                    v,
                  );
                  setState(() => _enabled = v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('切换时提醒'),
                subtitle: Text(
                  '控制节点拦截与跨网 IPv6 切换 toast 是否明示',
                  style: TextStyle(fontSize: 12, color: colorScheme.outline),
                ),
                value: _showToast,
                onChanged: (v) {
                  CrossIspIpv6.showToast = v;
                  GStorage.setting.put(SettingBoxKey.avoidCrossIspIpv6Toast, v);
                  setState(() => _showToast = v);
                },
              ),
              const Divider(height: 16),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('当前本机 IPv6 前缀'),
                subtitle: Text(
                  localStatus,
                  style: TextStyle(fontSize: 12, color: colorScheme.outline),
                ),
                trailing: TextButton(
                  onPressed: _probing ? null : _refreshLocalPrefix,
                  child: const Text('刷新'),
                ),
              ),
              const Divider(height: 16),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('生效时间段：$timeLabel'),
                subtitle: Text(
                  '点击依次选择开始与结束时间（起止相同为全天生效，不读系统时钟）',
                  style: TextStyle(fontSize: 12, color: colorScheme.outline),
                ),
                trailing: TextButton(
                  onPressed: _resetTimeRange,
                  child: const Text('17-23'),
                ),
                onTap: _pickTimeRange,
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
                  color: !_strict ? colorScheme.primary : colorScheme.outline,
                ),
                title: const Text('白名单模式（首条优先，默认）'),
                subtitle: Text(
                  '信任系统最长前缀匹配排序，只看首选 IPv6，同网即放行',
                  style: TextStyle(fontSize: 12, color: colorScheme.outline),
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
                  color: _strict ? colorScheme.primary : colorScheme.outline,
                ),
                title: const Text('黑名单模式（严查全部）'),
                subtitle: Text(
                  '域名返回的多条 IPv6 中只要混入跨网前缀即拦截',
                  style: TextStyle(fontSize: 12, color: colorScheme.outline),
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
              const Divider(height: 24),
              Text(
                '说明：起播前按当前 CDN 顺序依次执行静态节点检查（全天生效、不走网络）、跨网 IPv6 检查（独立按时间段生效）及可选的 302 跳转探测；命中拦截或探测超时则顺延至列表内下一个候选，全部命中时兜底保留原首顺位线路。',
                style: TextStyle(fontSize: 12, color: colorScheme.outline),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: SmartDialog.dismiss,
          child: const Text('关闭'),
        ),
      ],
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
