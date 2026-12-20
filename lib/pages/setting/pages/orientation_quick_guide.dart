import 'package:PiliBro/utils/device_presets.dart';
import 'package:brother_orientation/brother_orientation.dart';
import 'package:flutter/material.dart';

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
        onTap: () => _showQuickPresets(context),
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
                '快速配置',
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

  Future<void> _apply(
    BuildContext context,
    Map<String, Object> entries,
  ) async {
    await BrotherOrientationConfig.storage.putAll(entries);
    await OrientationPolicy.compile();
    await OrientationPolicy.restoreApp();
    refresh();
    if (context.mounted) Navigator.pop(context);
  }

  void _showQuickPresets(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetCtx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Text(
                  '小白快速配置（写入当前槽位 ${OrientationPolicy.activePresetSlot + 1}）',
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
                }),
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
                      FullScreenRotationSource.followWindowed.index,
                  OrientationKeys.fullScreenAllowedOrientation:
                      FullScreenAllowedOrientation.all.index,
                  OrientationKeys.gravityFollowSystemLock: true,
                  OrientationKeys.exitOrientationMode:
                      ExitOrientationMode.restoreApp.index,
                  OrientationKeys.manualVirtualLock: false,
                }),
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
                }),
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
                }),
              ),
              ListTile(
                leading: const Icon(Icons.tablet_mac_rounded),
                title: const Text('平板 / 大屏自由横竖屏'),
                subtitle: const Text('应用套用平板预设，宽屏布局自由旋转'),
                onTap: () async {
                  await DevicePresets.applyTablet(
                    slot: OrientationPolicy.activePresetSlot,
                  );
                  refresh();
                  if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}