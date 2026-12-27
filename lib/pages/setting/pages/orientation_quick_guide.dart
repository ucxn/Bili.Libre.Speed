import 'package:PiliBro/utils/device_presets.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:bro_rotate/bro_rotate.dart';
import 'package:flutter/material.dart';

enum _WizardDevice { phone, tablet, foldable }

class OrientationQuickGuideCapsule extends StatelessWidget {
  const OrientationQuickGuideCapsule({
    super.key,
    required this.refresh,
  });

  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.tertiaryContainer.withValues(alpha: 0.85),
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => show(context, refresh: refresh),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.auto_fix_high_rounded,
                size: 14,
                color: cs.onTertiaryContainer,
              ),
              const SizedBox(width: 4),
              Text(
                '新手快速配置',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: cs.onTertiaryContainer,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Future<void> _apply(
    BuildContext context,
    Map<String, Object> entries,
    VoidCallback? refresh,
  ) async {
    await OrientationPolicy.prepareCleanPresetSlot(3);
    await BrotherOrientationConfig.storage.putAll(entries);
    await OrientationPolicy.compile();
    await OrientationPolicy.restoreApp();
    await BrotherOrientationConfig.storage.put(
      OrientationSettingsPage.guideDoneKey,
      true,
    );
    if (context.mounted) Navigator.pop(context);
    refresh?.call();
  }

  static Widget _entryCard(
    ColorScheme cs, {
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) => Material(
    color: cs.surfaceContainerLow,
    shape: RoundedRectangleBorder(
      borderRadius: const BorderRadius.all(Radius.circular(14)),
      side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.7)),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 28, color: cs.primary),
            const SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 3),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  static void showPhoneWizard(BuildContext context, [VoidCallback? refresh]) =>
      _showWizard(context, device: _WizardDevice.phone, refresh: refresh);

  static void showTabletWizard(BuildContext context, [VoidCallback? refresh]) =>
      _showWizard(context, device: _WizardDevice.tablet, refresh: refresh);

  static void showFoldableWizard(
    BuildContext context, [
    VoidCallback? refresh,
  ]) => _showWizard(context, device: _WizardDevice.foldable, refresh: refresh);

  static void _showWizard(
    BuildContext context, {
    required _WizardDevice device,
    VoidCallback? refresh,
  }) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _OrientationWizardSheet(
        device: device,
        refresh: refresh,
        onSkip: () => _showQuickPresets(context, refresh),
      ),
    );
  }

  static Widget firstRun(BuildContext context, VoidCallback done) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          _entryCard(
            cs,
            icon: Icons.smartphone_rounded,
            title: '我是手机',
            onTap: () => showPhoneWizard(context, done),
          ),
          _entryCard(
            cs,
            icon: Icons.tablet_mac_rounded,
            title: '我是平板',
            onTap: () => showTabletWizard(context, done),
          ),
          _entryCard(
            cs,
            icon: Icons.devices_fold_rounded,
            title: '我是折叠屏',
            onTap: () => showFoldableWizard(context, done),
          ),
          TextButton(
            onPressed: () async {
              await BrotherOrientationConfig.storage.putAll({
                OrientationKeys.orientationPolicyMode:
                    OrientationPolicyMode.simple.index,
                OrientationSettingsPage.guideDoneKey: true,
              });
              await OrientationPolicy.compile();
              done();
              if (context.mounted) _showQuickPresets(context, done);
            },
            child: const Text('我是小白，只需要简单功能'),
          ),
        ],
      ),
    );
  }

  static void show(
    BuildContext context, {
    required VoidCallback refresh,
  }) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetCtx) {
        final cs = Theme.of(sheetCtx).colorScheme;
        void openWizard(_WizardDevice device) {
          Navigator.pop(sheetCtx);
          _showWizard(context, device: device, refresh: refresh);
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '选择你的设备',
                  style: Theme.of(sheetCtx).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _entryCard(
                        cs,
                        icon: Icons.smartphone_rounded,
                        title: '我是手机',
                        onTap: () => openWizard(_WizardDevice.phone),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _entryCard(
                        cs,
                        icon: Icons.tablet_mac_rounded,
                        title: '我是平板',
                        onTap: () => openWizard(_WizardDevice.tablet),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _entryCard(
                        cs,
                        icon: Icons.devices_fold_rounded,
                        title: '折叠屏模式',
                        onTap: () => openWizard(_WizardDevice.foldable),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _entryCard(
                        cs,
                        icon: Icons.auto_fix_high_rounded,
                        title: '我什么都不懂',
                        subtitle: '系统自动看着办吧',
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          _showQuickPresets(context, refresh);
                        },),
                    ),
                  ],),
              ],),
          ),
        );
      },);}

  static void _showQuickPresets(
    BuildContext context,
    VoidCallback? refresh,
  ) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetCtx) => SizedBox.expand(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: Text(
                    '快速简易配置',
                    style: Theme.of(sheetCtx).textTheme.titleMedium,
                  ),
                ),
              ListTile(
                leading: const Icon(Icons.screen_lock_portrait_rounded),
                title: const Text('永远竖屏，绝不自动转'),
                subtitle: const Text('平时和视频页全程竖屏，只有手动点全屏按钮才横屏'),
                onTap: () => _apply(sheetCtx, {
                  OrientationKeys.orientationPolicyMode:
                      OrientationPolicyMode.simple.index,
                  OrientationKeys.appInitialOrientation:
                      AppInitialOrientation.portraitUp.index,
                  OrientationKeys.appRotationMode:
                      AppRotationMode.lockInitial.index,
                  OrientationKeys.windowedPlayerRotationMode:
                      WindowedPlayerRotationMode.keepCurrent.index,
                  OrientationKeys.orientationFullscreenTrigger:
                      OrientationFullscreenTrigger.off.index,
                  OrientationKeys.fullScreenMode: FullScreenMode.auto.index,
                  OrientationKeys.fullScreenRotationSource:
                      FullScreenRotationSource.keepCurrent.index,
                  OrientationKeys.fullScreenAllowedOrientation:
                      FullScreenAllowedOrientation.entryAxis.index,
                  OrientationKeys.exitOrientationMode:
                      ExitOrientationMode.restoreApp.index,
                  OrientationKeys.manualVirtualLock: false,
                }, refresh),
              ),
              ListTile(
                leading: const Icon(Icons.screen_rotation_rounded),
                title: const Text('横拿自动全屏（遵守系统旋转锁）'),
                subtitle: const Text('系统没锁竖屏时横拿自动进全屏、竖拿自动退回'),
                onTap: () => _apply(sheetCtx, {
                  OrientationKeys.orientationPolicyMode:
                      OrientationPolicyMode.simple.index,
                  OrientationKeys.appInitialOrientation:
                      AppInitialOrientation.portraitUp.index,
                  OrientationKeys.appRotationMode:
                      AppRotationMode.lockInitial.index,
                  OrientationKeys.windowedPlayerRotationMode:
                      WindowedPlayerRotationMode.followSystem.index,
                  OrientationKeys.orientationFullscreenTrigger:
                      OrientationFullscreenTrigger.both.index,
                  OrientationKeys.orientationTriggerSource:
                      OrientationTriggerSource.system.index,
                  OrientationKeys.fullScreenMode: FullScreenMode.auto.index,
                  OrientationKeys.fullScreenRotationSource:
                      FullScreenRotationSource.followSystem.index,
                  OrientationKeys.fullScreenAllowedOrientation:
                      OrientationPref.android14Plus
                      ? FullScreenAllowedOrientation.entryAxis.index
                      : FullScreenAllowedOrientation.all.index,
                  OrientationKeys.gravityFollowSystemLock: true,
                  OrientationKeys.exitOrientationMode:
                      ExitOrientationMode.restoreApp.index,
                  OrientationKeys.manualVirtualLock: false,
                }, refresh),
              ),
              ListTile(
                leading: const Icon(Icons.bolt_rounded),
                title: const Text('无视系统旋转锁，横拿必全屏'),
                subtitle: const Text('就算手机开了竖屏锁定，看视频横过来也自动全屏'),
                onTap: () => _apply(sheetCtx, {
                  OrientationKeys.orientationPolicyMode:
                      OrientationPolicyMode.simple.index,
                  OrientationKeys.appInitialOrientation:
                      AppInitialOrientation.portraitUp.index,
                  OrientationKeys.appRotationMode:
                      AppRotationMode.lockInitial.index,
                  OrientationKeys.windowedPlayerRotationMode:
                      WindowedPlayerRotationMode.alwaysAuto.index,
                  OrientationKeys.orientationFullscreenTrigger:
                      OrientationFullscreenTrigger.both.index,
                  OrientationKeys.orientationTriggerSource:
                      OrientationTriggerSource.appGravity.index,
                  OrientationKeys.fullScreenMode: FullScreenMode.auto.index,
                  OrientationKeys.fullScreenRotationSource:
                      FullScreenRotationSource.alwaysAuto.index,
                  OrientationKeys.fullScreenAllowedOrientation:
                      FullScreenAllowedOrientation.all.index,
                  OrientationKeys.gravityFollowSystemLock: false,
                  OrientationKeys.angleDegrees: 45,
                  OrientationKeys.exitOrientationMode:
                      ExitOrientationMode.restoreApp.index,
                  OrientationKeys.manualVirtualLock: false,
                }, refresh),
              ),
              ListTile(
                leading: const Icon(Icons.bedtime_rounded),
                title: const Text('躺床防误转（开启应用内虚拟锁）'),
                subtitle: const Text('彻底屏蔽重力误触，躺着看视频不乱晃'),
                onTap: () => _apply(sheetCtx, {
                  OrientationKeys.orientationPolicyMode:
                      OrientationPolicyMode.simple.index,
                  OrientationKeys.appInitialOrientation:
                      AppInitialOrientation.portraitUp.index,
                  OrientationKeys.appRotationMode:
                      AppRotationMode.lockInitial.index,
                  OrientationKeys.windowedPlayerRotationMode:
                      WindowedPlayerRotationMode.keepCurrent.index,
                  OrientationKeys.orientationFullscreenTrigger:
                      OrientationFullscreenTrigger.off.index,
                  OrientationKeys.fullScreenMode: FullScreenMode.auto.index,
                  OrientationKeys.fullScreenRotationSource:
                      FullScreenRotationSource.keepCurrent.index,
                  OrientationKeys.fullScreenAllowedOrientation:
                      FullScreenAllowedOrientation.entryExact.index,
                  OrientationKeys.exitOrientationMode:
                      ExitOrientationMode.restoreApp.index,
                  OrientationKeys.manualVirtualLock: true,
                }, refresh),
              ),
              ListTile(
                leading: const Icon(Icons.tablet_mac_rounded),
                title: const Text('平板 / 大屏自由横竖屏'),
                subtitle: const Text('应用套用平板预设，宽屏布局自由旋转'),
                onTap: () async {
                  await DevicePresets.applyTablet(slot: 3);
                  await BrotherOrientationConfig.storage.put(
                    OrientationSettingsPage.guideDoneKey,
                    true,
                  );
                  if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                  refresh?.call();
                },
              ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OrientationWizardSheet extends StatefulWidget {
  const _OrientationWizardSheet({
    required this.device,
    this.refresh,
    required this.onSkip,
  });

  final _WizardDevice device;
  final VoidCallback? refresh;
  final VoidCallback onSkip;

  @override
  State<_OrientationWizardSheet> createState() =>
      _OrientationWizardSheetState();
}

class _OrientationWizardSheetState extends State<_OrientationWizardSheet> {
  final _scroll = ScrollController();
  final _ans = <int, int>{};

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool get _phoneAutoExit =>
      _ans[3] == 0 || (_ans[3] == 2 && (_ans[2] ?? 0) != 0);

  bool get _phoneAskManualExit => _phoneAutoExit && _ans[8] == 1;

  bool get _phoneNeedsPowerPref =>
      OrientationPref.android14Plus && ((_ans[2] ?? 0) != 0 || _phoneAutoExit);

  bool get _phoneUsesGravity =>
      ((_ans[2] ?? 0) != 0 || _phoneAutoExit) &&
      (!OrientationPref.android14Plus || _ans[6] == 1);

  List<(int, String, List<String>)> get _questions => switch (widget.device) {
    _WizardDevice.phone => [
      (
        1,
        '刷首页、看评论时，屏幕要不要跟着转？',
        const ['永远竖着，别转', '跟着系统旋转锁（锁了就不转）', '不管系统锁，跟着重力转'],
      ),
      if (_ans.containsKey(1))
        (
          2,
          '看视频时把手机横过来，要自动进全屏吗？',
          const ['不要，我自己点全屏', '要，但系统锁了竖屏就别进', '要，无论如何，永远横转自动全屏'],
        ),
      if (_ans.containsKey(2))
        (
          3,
          '全屏看完把手机竖回来，要自动退出全屏吗？',
          const ['要', '不要，我自己点返回', '随便'],
        ),
      if (_ans.containsKey(3))
        (
          8,
          '你希望播完视频以后自动退出全屏（回评论页）吗？',
          const ['要，播完自动退出', '不要，继续留在全屏'],
        ),
      if (_ans.containsKey(8) && _phoneAskManualExit)
        (
          4,
          '自己点按钮进的全屏，手歪一下就退，介意吗？',
          const [
            '不介意，竖了就退',
            '介意，横回去再竖一次才退（躺着看防误触）',
            '点按钮进的，永远我自己退',
            '不知道',
          ],
        ),
      if (_ans.containsKey(8) && (!_phoneAskManualExit || _ans.containsKey(4)))
        (
          5,
          '横屏时手机左右倒过来拿，画面要跟着翻吗？（充电线碍手最有感）',
          const ['固定一边（始终左横）', '进去是哪边就锁哪边', '跟着左右翻，倒过来也行', '无所谓'],
        ),
      if (_ans.containsKey(5) && _phoneNeedsPowerPref)
        (
          6,
          '转屏你更看重哪个？',
          const [
            '省电优先',
            '手感优先',
            '差不多',
          ],
        ),
      if (_ans.containsKey(5) &&
          (!_phoneNeedsPowerPref || _ans.containsKey(6)) &&
          _phoneUsesGravity)
        (
          7,
          '平时看视频是什么姿势？',
          const ['坐着或站着为主（45°）', '经常半躺（55°）', '躺平侧躺，尽量防误触（65°）', '差不多（45°）'],
        ),
    ],
    _WizardDevice.tablet => [
      (
        1,
        '平时拿平板刷首页，希望怎么转？',
        const ['跟着系统旋转锁自由转', '不管系统锁，四向自由转', '锁在横屏，只左右 180° 互翻'],
      ),
      if (_ans.containsKey(1))
        (
          2,
          '点全屏时，要不要按视频横竖强行掰转屏幕？',
          const ['不掰转，保持当前朝向', '按视频方向自动切横竖', '随便'],
        ),
      if (_ans.containsKey(2))
        (
          3,
          '全屏看视频期间，转动平板要跟着转吗？',
          const ['跟着系统旋转锁自由转', '锁住当前方向不乱转', '不知道'],
        ),
      if (_ans.containsKey(3))
        (
          4,
          '平板需要横拿自动全屏、竖拿自动退吗？',
          const ['不需要，手动点全屏最稳', '需要，跟着系统旋转锁自动进出', '按一般通常习惯'],
        ),
    ],
    _WizardDevice.foldable => [
      (
        1,
        '平时展开内屏或用外屏刷首页，屏幕怎么转？',
        const ['跟着系统旋转锁走', '不管系统锁，随时自由转', '永远竖着，别转'],
      ),
      if (_ans.containsKey(1))
        (
          2,
          '点全屏时怎么适配折叠屏比例？',
          const ['按屏幕与视频比例自适应', '保持当前朝向不强行掰转', '强制横屏', '不知道'],
        ),
      if (_ans.containsKey(2))
        (
          3,
          '横拿设备要自动进出全屏吗？',
          const ['不需要，展开本来就够宽', '需要，遵守系统旋转锁'],
        ),
      if (_ans.containsKey(3))
        (
          4,
          '全屏时左右倒过来拿，画面要翻吗？（充电线碍手最有感）',
          const ['固定一边（始终左横）', '进去是哪边就锁哪边', '跟着左右翻，倒过来也行', '无所谓'],
        ),
    ],
  };

  void _pick(int id, int value) {
    setState(() {
      _ans[id] = value;
      if (widget.device == _WizardDevice.phone) {
        if (!_phoneAskManualExit) _ans.remove(4);
        if (!_phoneNeedsPowerPref) _ans.remove(6);
        if (!_phoneUsesGravity) _ans.remove(7);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _submit() async {
    switch (widget.device) {
      case _WizardDevice.phone:
        await DevicePresets.applyPhone(applyNow: false, slot: 3);
        await _applyPhoneOverrides();
      case _WizardDevice.tablet:
        await DevicePresets.applyTablet(applyNow: false, slot: 3);
        await _applyTabletOverrides();
      case _WizardDevice.foldable:
        await DevicePresets.applyFoldable(applyNow: false, slot: 3);
        await _applyFoldableOverrides();
    }
    await OrientationPolicy.compile();
    await OrientationPolicy.restoreApp();
    await BrotherOrientationConfig.storage.put(
      OrientationSettingsPage.guideDoneKey,
      true,
    );
    if (mounted) Navigator.pop(context);
    widget.refresh?.call();
  }

  Future<void> _applyPhoneOverrides() async {
    await GStorage.setting.put(SettingBoxKey.enableAutoExit, _ans[8] != 1);
    final q1 = _ans[1] ?? 0;
    final q2 = _ans[2] ?? 1;
    final q4 = _ans[4] ?? 0;
    final q5 = _ans[5] ?? 2;
    final angle = switch (_ans[7]) {
      1 => 55,
      2 => 65,
      _ => 45,
    };
    final exitCauses = q4 == 2
        ? FullscreenEntryCauseMask.playbackAuto |
              FullscreenEntryCauseMask.orientation
        : FullscreenEntryCauseMask.all;
    final manualConf = q4 == 1 ? 1 : 0;

    if (OrientationPref.android14Plus) {
      final enterSignal = _ans[6] == 1
          ? BrotherOrientationSignalMask.appGravity
          : (q2 == 1
                ? BrotherOrientationSignalMask.window
                : BrotherOrientationSignalMask.proposedSystem);
      final exitSignal = _ans[6] == 1
          ? BrotherOrientationSignalMask.appGravity
          : BrotherOrientationSignalMask.proposedSystem;
      final appRuntime = switch (q1) {
        0 => BrotherRuntimeMode.locked,
        1 => BrotherRuntimeMode.followSystemAllowed,
        _ => BrotherRuntimeMode.alwaysAutoAllowed,
      };
      await BrotherOrientationConfig.storage.putAll({
        OrientationKeys.brotherAppPhase: OrientationPref.brotherAppPhase
            .copyWith(
              enterAction: q1 == 0
                  ? BrotherDirectionAction.portraitUp
                  : BrotherDirectionAction.keepCurrent,
              resumeAction: q1 == 0
                  ? BrotherDirectionAction.portraitUp
                  : BrotherDirectionAction.keepCurrent,
              runtimeMode: appRuntime,
              allowedBasis: BrotherAllowedBasis.fixed,
              allowedMask: q1 == 0
                  ? OrientationMask.portraitUp
                  : OrientationMask.all,
              gravityFollowSystemLock: q1 != 2,
            )
            .toStorage(),
        OrientationKeys.brotherWindowedPhase: OrientationPref
            .brotherWindowedPhase
            .copyWith(
              enterAction: q1 == 0
                  ? BrotherDirectionAction.portraitUp
                  : BrotherDirectionAction.keepCurrent,
              resumeAction: q1 == 0
                  ? BrotherDirectionAction.portraitUp
                  : BrotherDirectionAction.keepCurrent,
              runtimeMode:
                  enterSignal == BrotherOrientationSignalMask.window
                  ? BrotherRuntimeMode.followSystemAllowed
                  : appRuntime,
              allowedBasis: BrotherAllowedBasis.fixed,
              allowedMask:
                  (q1 == 0 && enterSignal != BrotherOrientationSignalMask.window)
                  ? OrientationMask.portraitUp
                  : OrientationMask.all,
              gravityFollowSystemLock: q2 != 2,
              angleDegrees: angle,
            )
            .toStorage(),
        OrientationKeys.brotherFullscreenPhase: OrientationPref
            .brotherFullscreenPhase
            .copyWith(
              enterAction: q5 == 0
                  ? BrotherDirectionAction.landscapeLeft
                  : BrotherDirectionAction.video,
              runtimeMode: (q5 == 0 || q5 == 1)
                  ? BrotherRuntimeMode.locked
                  : BrotherRuntimeMode.alwaysAutoAllowed,
              allowedBasis: (q5 == 0 || q5 == 1)
                  ? BrotherAllowedBasis.entryExact
                  : BrotherAllowedBasis.entryAxis,
              allowedMask: OrientationMask.all,
              gravityFollowSystemLock: q2 != 2,
              angleDegrees: angle,
            )
            .toStorage(),
        OrientationKeys.brotherFullscreenEnterOverrideMask: q5 == 0
            ? 0
            : FullscreenEntryCauseMask.orientation,
        OrientationKeys.brotherFullscreenOrientationEnter:
            BrotherDirectionAction.triggerDirection.index,
        OrientationKeys.brotherLandscapeEnter: q2 != 0,
        OrientationKeys.brotherPortraitExit: _phoneAutoExit,
        OrientationKeys.brotherEnterSignalMask: enterSignal,
        OrientationKeys.brotherExitSignalMask: exitSignal,
        OrientationKeys.brotherManualExitSignalMask: exitSignal,
        OrientationKeys.brotherEnterSignalRequired: 1,
        OrientationKeys.brotherExitSignalRequired: 1,
        OrientationKeys.brotherManualExitSignalRequired: 1,
        OrientationKeys.brotherAutoExitCauses: exitCauses,
        OrientationKeys.brotherManualExitConfirmations: manualConf,
      });
    } else {
      await BrotherOrientationConfig.storage.putAll({
        OrientationKeys.advancedAppInitialOrientation:
            AppInitialOrientation.portraitUp.index,
        OrientationKeys.advancedAppRotationMode: switch (q1) {
          0 => AppRotationMode.lockInitial.index,
          1 => AppRotationMode.followSystem.index,
          _ => AppRotationMode.alwaysAuto.index,
        },
        OrientationKeys.advancedWindowedPlayerRotationMode: switch (q1) {
          0 => WindowedPlayerRotationMode.keepCurrent.index,
          1 => WindowedPlayerRotationMode.followSystem.index,
          _ => WindowedPlayerRotationMode.alwaysAuto.index,
        },
        OrientationKeys.advancedLandscapeEnter: q2 != 0,
        OrientationKeys.advancedPortraitExit: _phoneAutoExit,
        OrientationKeys.advancedEnterTriggerSource:
            OrientationTriggerSource.appGravity.index,
        OrientationKeys.advancedExitTriggerSource:
            OrientationTriggerSource.appGravity.index,
        OrientationKeys.advancedGravityFollowSystemLock: q2 != 2,
        OrientationKeys.advancedAngleDegrees: angle,
        OrientationKeys.advancedManualEntryOrientation: q5 == 0
            ? EntryOrientationPolicy.landscapeLeft.index
            : EntryOrientationPolicy.video.index,
        OrientationKeys.advancedAutoEntryOrientation: q5 == 0
            ? EntryOrientationPolicy.landscapeLeft.index
            : EntryOrientationPolicy.video.index,
        OrientationKeys.advancedOrientationEntryOrientation: q5 == 0
            ? EntryOrientationPolicy.landscapeLeft.index
            : EntryOrientationPolicy.triggerDirection.index,
        OrientationKeys.advancedFullScreenRotationSource: (q5 == 0 || q5 == 1)
            ? FullScreenRotationSource.keepCurrent.index
            : FullScreenRotationSource.alwaysAuto.index,
        OrientationKeys.advancedFullScreenAllowedOrientation:
            (q5 == 0 || q5 == 1)
            ? FullScreenAllowedOrientation.entryExact.index
            : FullScreenAllowedOrientation.entryAxis.index,
        OrientationKeys.advancedAutoExitCauses: exitCauses,
        OrientationKeys.advancedManualExitConfirmations: manualConf,
      });
    }
  }

  Future<void> _applyTabletOverrides() async {
    final q1 = _ans[1] ?? 0;
    final q2 = _ans[2] ?? 0;
    final q3 = _ans[3] ?? 0;
    final q4 = _ans[4] ?? 0;
    await BrotherOrientationConfig.storage.putAll({
      OrientationKeys.advancedAppInitialOrientation: q1 == 2
          ? AppInitialOrientation.landscape.index
          : AppInitialOrientation.system.index,
      OrientationKeys.advancedAppRotationMode: switch (q1) {
        1 => AppRotationMode.alwaysAuto.index,
        2 => AppRotationMode.lockInitial.index,
        _ => AppRotationMode.followSystem.index,
      },
      OrientationKeys.advancedWindowedPlayerRotationMode: switch (q1) {
        1 => WindowedPlayerRotationMode.alwaysAuto.index,
        2 => WindowedPlayerRotationMode.keepCurrent.index,
        _ => WindowedPlayerRotationMode.followSystem.index,
      },
      OrientationKeys.advancedManualEntryOrientation: q2 == 1
          ? EntryOrientationPolicy.video.index
          : EntryOrientationPolicy.keepCurrent.index,
      OrientationKeys.advancedAutoEntryOrientation: q2 == 1
          ? EntryOrientationPolicy.video.index
          : EntryOrientationPolicy.keepCurrent.index,
      OrientationKeys.advancedFullScreenRotationSource: q3 == 1
          ? FullScreenRotationSource.keepCurrent.index
          : FullScreenRotationSource.followSystem.index,
      OrientationKeys.advancedFullScreenAllowedOrientation: q3 == 1
          ? FullScreenAllowedOrientation.entryExact.index
          : FullScreenAllowedOrientation.all.index,
      OrientationKeys.advancedLandscapeEnter: q4 == 1,
      OrientationKeys.advancedPortraitExit: q4 == 1,
    });
  }

  Future<void> _applyFoldableOverrides() async {
    final q1 = _ans[1] ?? 0;
    final q2 = _ans[2] ?? 0;
    final q3 = _ans[3] ?? 0;
    final q4 = _ans[4] ?? 2;
    final appRuntime = switch (q1) {
      1 => BrotherRuntimeMode.alwaysAutoAllowed,
      2 => BrotherRuntimeMode.locked,
      _ => BrotherRuntimeMode.followSystemAllowed,
    };
    await BrotherOrientationConfig.storage.putAll({
      OrientationKeys.brotherAppPhase: OrientationPref.brotherAppPhase
          .copyWith(
            enterAction: q1 == 2
                ? BrotherDirectionAction.portraitUp
                : BrotherDirectionAction.keepCurrent,
            resumeAction: q1 == 2
                ? BrotherDirectionAction.portraitUp
                : BrotherDirectionAction.keepCurrent,
            runtimeMode: appRuntime,
            allowedBasis: BrotherAllowedBasis.fixed,
            allowedMask: q1 == 2
                ? OrientationMask.portraitUp
                : OrientationMask.all,
            gravityFollowSystemLock: q1 != 1,
          )
          .toStorage(),
      OrientationKeys.brotherWindowedPhase: OrientationPref.brotherWindowedPhase
          .copyWith(
            enterAction: q1 == 2
                ? BrotherDirectionAction.portraitUp
                : BrotherDirectionAction.keepCurrent,
            resumeAction: q1 == 2
                ? BrotherDirectionAction.portraitUp
                : BrotherDirectionAction.keepCurrent,
            runtimeMode: q3 == 1
                ? BrotherRuntimeMode.followSystemAllowed
                : appRuntime,
            allowedBasis: BrotherAllowedBasis.fixed,
            allowedMask: (q1 == 2 && q3 != 1)
                ? OrientationMask.portraitUp
                : OrientationMask.all,
            gravityFollowSystemLock: true,
          )
          .toStorage(),
      OrientationKeys.brotherFullscreenPhase: OrientationPref
          .brotherFullscreenPhase
          .copyWith(
            enterAction: q4 == 0
                ? BrotherDirectionAction.landscapeLeft
                : switch (q2) {
                    1 => BrotherDirectionAction.keepCurrent,
                    2 => BrotherDirectionAction.landscape,
                    _ => BrotherDirectionAction.ratio,
                  },
            runtimeMode: (q4 == 0 || q4 == 1)
                ? BrotherRuntimeMode.locked
                : BrotherRuntimeMode.alwaysAutoAllowed,
            allowedBasis: (q4 == 0 || q4 == 1)
                ? BrotherAllowedBasis.entryExact
                : BrotherAllowedBasis.entryAxis,
            allowedMask: OrientationMask.all,
          )
          .toStorage(),
      OrientationKeys.brotherFullscreenEnterOverrideMask: q4 == 0
          ? 0
          : FullscreenEntryCauseMask.orientation,
      OrientationKeys.brotherFullscreenOrientationEnter:
          BrotherDirectionAction.triggerDirection.index,
      OrientationKeys.brotherEnterSignalMask: q3 == 1
          ? BrotherOrientationSignalMask.window
          : (OrientationPref.android14Plus
                ? BrotherOrientationSignalMask.proposedSystem
                : BrotherOrientationSignalMask.window),
      OrientationKeys.brotherExitSignalMask: OrientationPref.android14Plus
          ? BrotherOrientationSignalMask.proposedSystem
          : BrotherOrientationSignalMask.appGravity,
      OrientationKeys.brotherManualExitSignalMask: OrientationPref.android14Plus
          ? BrotherOrientationSignalMask.proposedSystem
          : BrotherOrientationSignalMask.appGravity,
      OrientationKeys.brotherLandscapeEnter: q3 == 1,
      OrientationKeys.brotherPortraitExit: q3 == 1,
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final questions = _questions;
    final done = _ans.containsKey(questions.last.$1);
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.82,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      switch (widget.device) {
                        _WizardDevice.phone => '手机旋转向导',
                        _WizardDevice.tablet => '平板旋转向导',
                        _WizardDevice.foldable => '折叠屏旋转向导',
                      },
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                      widget.onSkip();
                    },
                    child: const Text('跳过'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                itemCount: questions.length,
                itemBuilder: (_, i) {
                  final (id, title, options) = questions[i];
                  final selected = _ans[id];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerLow,
                        border: Border.all(
                          color: selected == null
                              ? cs.primary.withValues(alpha: 0.55)
                              : cs.outlineVariant.withValues(alpha: 0.65),
                          width: selected == null ? 1.2 : 1,
                        ),
                        borderRadius: const BorderRadius.all(
                          Radius.circular(12),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '${i + 1}. $title',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (var j = 0; j < options.length; j++)
                                  ChoiceChip(
                                    label: Text(options[j]),
                                    selected: selected == j,
                                    onSelected: (_) => _pick(id, j),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: done ? _submit : null,
                  child: const Text('完成并应用（部分将在重启后生效）'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}