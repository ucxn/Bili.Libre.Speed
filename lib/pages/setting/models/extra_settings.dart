import 'dart:io' show Platform, Directory;

import 'package:PiliBro/common/widgets/custom_icon.dart';
import 'package:PiliBro/common/widgets/dialog/simple_dialog_option.dart';
import 'package:PiliBro/common/widgets/flutter/refresh_indicator.dart'
    show RefreshIndicator, displacement, refreshDragExtent;
import 'package:PiliBro/common/widgets/gesture/horizontal_drag_gesture_recognizer.dart'
    show deviceTouchSlop, touchSlopH;
import 'package:PiliBro/common/widgets/image_grid/image_grid_view.dart'
    show ImageGridView, ImageModel;
import 'package:PiliBro/http/fav.dart';
import 'package:PiliBro/http/loading_state.dart';
import 'package:PiliBro/models/common/sponsor_block/skip_type.dart';
import 'package:PiliBro/pages/common/slide/common_slide_page.dart';
import 'package:PiliBro/pages/home/controller.dart';
import 'package:PiliBro/pages/setting/models/model.dart';
import 'package:PiliBro/pages/setting/widgets/select_dialog.dart';
import 'package:PiliBro/pages/setting/widgets/slider_dialog.dart';
import 'package:PiliBro/services/download/download_service.dart';
import 'package:PiliBro/utils/accounts.dart';
import 'package:PiliBro/utils/android/bindings.g.dart';
import 'package:PiliBro/utils/desktop/window_controller.dart';
import 'package:PiliBro/utils/extension/num_ext.dart';
import 'package:PiliBro/utils/feed_back.dart';
import 'package:PiliBro/utils/filtering_text.dart';
import 'package:PiliBro/utils/image_utils.dart';
import 'package:PiliBro/utils/path_utils.dart';
import 'package:PiliBro/utils/platform_utils.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:PiliBro/utils/utils.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart' hide RefreshIndicator;

List<SettingsModel> get extraSettings => [
  if (PlatformUtils.isDesktop) ...[
    NormalModel(
      title: '退出时行为',
      getSubtitle: () =>
          '关闭窗口时收到托盘、后台继续播放或彻底退出，当前：「${_exitBehaviorLabels[Pref.exitBehavior]}」',
      leading: const Icon(Icons.exit_to_app),
      onTap: _showExitBehaviorDialog,
    ), // 故意不和显示托盘图标联动，原子化设置，一件事情管一样。我不是说启发式没有意义，启发式有意义，但是我的意思是说不擅自修改设置或者迎合小白用户。也就是不做额外的防呆。
    NormalModel(
      title: '缓存路径',
      getSubtitle: () => downloadPath,
      leading: const Icon(Icons.storage),
      onTap: _showDownPathDialog,
    ),
  ] else if (Platform.isAndroid)
    SwitchModel(
      title: '允许三方APP访问私有存储',
      subtitle: '允许三方APP（例如MT管理器）通过访问外部存储的方式访问私有存储下的文件',
      leading: const Icon(Icons.storage),
      setKey: SettingBoxKey.enableDocProvider,
      defaultVal: Pref.enableDocProvider,
      onChanged: AndroidHelper.updateDocProvider,
    ),
  SplitModel(
    normalModel: const NormalModel.split(
      title: '空降助手',
      subtitle: '点击配置，建议保留持久ID并备份',
      leading: Icon(CustomIcons.shield_play_arrow),
    ),
    switchModel: SwitchModel.split(
      defaultVal: Pref.enableSponsorBlock,
      setKey: SettingBoxKey.enableSponsorBlock,
      onTap: (context) => Get.toNamed('/sponsorBlock'),
    ),
  ),
  NormalModel(
    title: '使用新版三连方案',
    leading: const Icon(Icons.thumb_up_outlined),
    getSubtitle: () =>
        '当前: ${switch (Pref.tripleMode) { 0 => '默认', 1 => '改进', _ => '回退' }} · 不是分别触发，依然是正宗的一键三连',
    onTap: _showTripleModeDialog,
  ),
  PopupModel<SkipType>(
    title: '番剧头尾跳过类型',
    leading: const Icon(MdiIcons.debugStepOver),
    value: () => Pref.pgcSkipType,
    items: SkipType.values,
    onSelected: (value, setState) => GStorage.setting
        .put(SettingBoxKey.pgcSkipType, value.index)
        .whenComplete(setState),
  ),
  SwitchModel(
    title: '禁用 SSL 证书验证',
    subtitle: '谨慎开启，禁用可能会受到 MitM 攻击',
    leading: const Icon(Icons.security),
    needReboot: true,
    setKey: SettingBoxKey.badCertificateCallback,
    defaultVal: Pref.badCertificateCallback,
  ),
  SwitchModel(
    title: '使用外部浏览器打开链接',
    leading: const Icon(Icons.open_in_browser),
    setKey: SettingBoxKey.openInBrowser,
    defaultVal: Pref.openInBrowser,
  ),
  NormalModel(
    title: 'WebView User-Agent',
    leading: const Icon(Icons.language_outlined),
    getSubtitle: () => switch (Pref.webviewUaType) {
      1 => 'Bili',
      2 => '自定义',
      3 => 'BiliApp',
      4 => '哔哩网页版',
      _ => '浏览器',
    },
    onTap: _showWebviewUaDialog,
  ),
  NormalModel(
    title: '横向滑动阈值',
    getSubtitle: () => '当前:「${Pref.touchSlopH}」，系统默认值: $deviceTouchSlop',
    onTap: _showTouchSlopDialog,
    leading: const Icon(Icons.pan_tool_alt_outlined),
  ),
  NormalModel(
    title: '刷新指示器高度',
    leading: const Icon(Icons.height),
    getSubtitle: () =>
        '当前指示器高度: ${Pref.refreshDisplacement}, 刷新滑动距离: $refreshDragExtent',
    onTap: _showRefreshDialog,
  ),
  SwitchModel(
    title: '显示热门推荐',
    subtitle: '热门页面显示每周必看等推荐内容入口',
    leading: const Icon(Icons.local_fire_department_outlined),
    setKey: SettingBoxKey.showHotRcmd,
    defaultVal: Pref.showHotRcmd,
    needReboot: true,
  ),
  SwitchModel(
    title: '搜索建议',
    leading: const Icon(Icons.search),
    setKey: SettingBoxKey.searchSuggestion,
    defaultVal: Pref.searchSuggestion,
  ),
  SwitchModel(
    title: '记录搜索历史',
    leading: const Icon(Icons.history),
    setKey: SettingBoxKey.recordSearchHistory,
    defaultVal: Pref.recordSearchHistory,
  ),
  SwitchModel(
    title: '预览 Live Photo',
    subtitle: '开启则以视频形式预览 Live Photo，否则预览静态图片',
    leading: const Icon(Icons.image_outlined),
    setKey: SettingBoxKey.enableLivePhoto,
    defaultVal: Pref.enableLivePhoto,
    onChanged: (value) => ImageModel.enableLivePhoto = value,
  ),
  SwitchModel(
    title: '侧滑关闭二级页面',
    leading: const Icon(CustomIcons.touch_app_rotate_270),
    setKey: SettingBoxKey.slideDismissReplyPage,
    defaultVal: Pref.slideDismissReplyPage,
    onChanged: (value) => CommonSlideMixin.slideDismissReplyPage = value,
  ),
  SwitchModel(
    title: '展示追番时间表',
    leading: const Icon(MdiIcons.chartTimelineVariantShimmer),
    setKey: SettingBoxKey.showPgcTimeline,
    defaultVal: Pref.showPgcTimeline,
    needReboot: true,
  ),
  SwitchModel(
    title: '静默下载图片',
    subtitle: '不显示下载 Loading 弹窗',
    leading: const Icon(Icons.download_for_offline_outlined),
    setKey: SettingBoxKey.silentDownImg,
    defaultVal: Pref.silentDownImg,
    onChanged: (value) => ImageUtils.silentDownImg = value,
  ),
  SwitchModel(
    title: '长按/右键显示图片菜单',
    leading: const Icon(Icons.menu),
    setKey: SettingBoxKey.enableImgMenu,
    defaultVal: Pref.enableImgMenu,
    onChanged: (value) => ImageGridView.enableImgMenu = value,
  ),
  SwitchModel(
    setKey: SettingBoxKey.feedBackEnable,
    defaultVal: Pref.feedBackEnable,
    onChanged: (value) {
      enableFeedback = value;
      feedBack();
    },
    leading: const Icon(Icons.vibration_outlined),
    title: '震动反馈',
    subtitle: '请确定手机设置中已开启震动反馈',
  ),
  SwitchModel(
    title: '大家都在搜',
    subtitle: '是否展示「大家都在搜」',
    leading: const Icon(Icons.data_thresholding_outlined),
    setKey: SettingBoxKey.enableHotKey,
    defaultVal: Pref.enableTrending,
  ),
  SwitchModel(
    title: '搜索发现',
    subtitle: '是否展示「搜索发现」',
    leading: const Icon(Icons.search_outlined),
    setKey: SettingBoxKey.enableSearchRcmd,
    defaultVal: Pref.enableSearchRcmd,
  ),
  SwitchModel(
    title: '搜索默认词',
    subtitle: '是否展示搜索框默认词',
    leading: const Icon(Icons.whatshot_outlined),
    setKey: SettingBoxKey.enableSearchWord,
    defaultVal: Pref.enableSearchWord,
    onChanged: (val) {
      try {
        final controller = Get.find<HomeController>()..enableSearchWord = val;
        if (val) {
          controller.querySearchDefault();
        } else {
          controller.defaultSearch.value = '';
        }
      } catch (_) {}
    },
  ),
  SwitchModel(
    title: '快速收藏',
    subtitle: '点击设置默认收藏夹\n点按收藏至默认，长按选择文件夹',
    leading: const Icon(Icons.bookmark_add_outlined),
    setKey: SettingBoxKey.enableQuickFav,
    onTap: _showFavDialog,
    defaultVal: Pref.enableQuickFav,
  ),
  SwitchModel(
    title: '启用AI总结',
    subtitle: '视频详情页开启AI总结',
    leading: const Icon(Icons.engineering_outlined),
    setKey: SettingBoxKey.enableAi,
    defaultVal: Pref.enableAi,
  ),
  SwitchModel(
    title: '消息页禁用"收到的赞"功能',
    subtitle: '禁止打开入口，减少低熵通知提醒打扰',
    leading: const Icon(Icons.beach_access_outlined),
    setKey: SettingBoxKey.disableLikeMsg,
    defaultVal: Pref.disableLikeMsg,
  ),
  SwitchModel(
    title: '启用HTTP/2',
    leading: const Icon(Icons.swap_horizontal_circle_outlined),
    setKey: SettingBoxKey.enableHttp2,
    defaultVal: Pref.enableHttp2,
    needReboot: true,
  ),
  const NormalModel(
    title: '连接重试次数',
    subtitle: '为0时禁用',
    leading: Icon(Icons.repeat),
    onTap: _showReplyCountDialog,
  ),
  const NormalModel(
    title: '连接重试间隔',
    subtitle: '实际间隔 = 间隔 * 第x次重试',
    leading: Icon(Icons.more_time_outlined),
    onTap: _showReplyDelayDialog,
  ),
  SplitModel(
    normalModel: const NormalModel.split(
      title: '设置代理',
      subtitle: '设置代理 host:port',
      leading: Icon(Icons.airplane_ticket_outlined),
    ),
    switchModel: SwitchModel.split(
      defaultVal: Pref.enableSystemProxy,
      setKey: SettingBoxKey.enableSystemProxy,
      onTap: _showProxyDialog,
    ),
  ),
  NormalModel(
    title: '最大缓存大小',
    getSubtitle: () => '当前最大缓存大小: 「${Pref.maxCacheSize.formatSize}」',
    leading: const Icon(Icons.delete_outlined),
    onTap: _showCacheDialog,
  ),
  NormalModel(
    title: '检查更新',
    getSubtitle: () =>
        '当前: ${switch (Pref.autoUpdateFreq) { 0.0 => '开发', 0.25 => '经常', 1.0 => '正常', 3.0 => '更少', 5.0 => '极少', _ => '仅重大' }} · 每 10n 次启动时检查一次是否有新版本',
    leading: const Icon(Icons.system_update_alt),
    onTap: _showAutoUpdateDialog,
  ),
];

void _showDownPathDialog(BuildContext context, VoidCallback setState) {
  showDialog(
    context: context,
    builder: (context) => SimpleDialog(
      clipBehavior: Clip.hardEdge,
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        DialogOption(
          onPressed: () {
            Get.back();
            PathUtils.openDir(downloadPath);
          },
          child: const Text('打开'),
        ),
        DialogOption(
          onPressed: () {
            Get.back();
            Utils.copyText(downloadPath);
          },
          child: const Text('复制', style: TextStyle(fontSize: 14)),
        ),
        DialogOption(
          onPressed: () {
            Get.back();
            final defPath = defDownloadPath;
            if (downloadPath == defPath) return;
            downloadPath = defPath;
            setState();
            Get.find<DownloadService>().initDownloadList();
            GStorage.setting.delete(SettingBoxKey.downloadPath);
          },
          child: const Text('重置', style: TextStyle(fontSize: 14)),
        ),
        DialogOption(
          onPressed: () async {
            Get.back();
            final path = await FilePicker.getDirectoryPath(
              initialDirectory: Directory(downloadPath).existsSync()
                  ? downloadPath
                  : null,
            );
            if (path == null || path == downloadPath) return;
            downloadPath = path;
            setState();
            Get.find<DownloadService>().initDownloadList();
            GStorage.setting.put(SettingBoxKey.downloadPath, path);
          },
          child: const Text('设置新路径', style: TextStyle(fontSize: 14)),
        ),
      ],
    ),
  );
}

void _showTouchSlopDialog(BuildContext context, VoidCallback setState) {
  String initialValue = Pref.touchSlopH.toString();
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('横向滑动阈值'),
      content: TextFormField(
        autofocus: true,
        initialValue: initialValue,
        keyboardType: const .numberWithOptions(decimal: true),
        onChanged: (value) => initialValue = value,
        inputFormatters: FilteringText.decimal,
      ),
      actions: [
        TextButton(
          onPressed: Get.back,
          child: Text(
            '取消',
            style: TextStyle(color: ColorScheme.of(context).outline),
          ),
        ),
        TextButton(
          onPressed: () async {
            try {
              final val = double.parse(initialValue);
              Get.back();
              touchSlopH = val;
              await GStorage.setting.put(SettingBoxKey.touchSlopH, val);
              setState();
            } catch (e) {
              SmartDialog.showToast(e.toString());
            }
          },
          child: const Text('确定'),
        ),
      ],
    ),
  );
}

Future<void> _showRefreshDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      title: const Text('刷新指示器高度'),
      min: 10.0,
      max: 100.0,
      divisions: 9,
      value: Pref.refreshDisplacement,
    ),
  );
  if (res != null) {
    displacement = res;
    await GStorage.setting.put(SettingBoxKey.refreshDisplacement, res);
    if (WidgetsBinding.instance.rootElement case final context?) {
      context.visitChildElements(_visitor);
    }
    setState();
  }
}

void _visitor(Element context) {
  if (!context.mounted) return;
  if (context.widget is RefreshIndicator) {
    context.markNeedsBuild();
  } else {
    context.visitChildren(_visitor);
  }
}

Future<void> _showFavDialog(BuildContext context) async {
  if (Accounts.main.isLogin) {
    final res = await FavHttp.allFavFolders(Accounts.main.mid);
    if (res case Success(:final response)) {
      final list = response.list;
      if (list == null || list.isEmpty) {
        return;
      }
      final quickFavId = Pref.quickFavId;
      if (!context.mounted) return;
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          clipBehavior: Clip.hardEdge,
          title: const Text('选择默认收藏夹'),
          contentPadding: const EdgeInsets.only(top: 5, bottom: 18),
          content: SingleChildScrollView(
            child: RadioGroup(
              onChanged: (value) {
                Get.back();
                GStorage.setting.put(SettingBoxKey.quickFavId, value);
                SmartDialog.showToast('设置成功');
              },
              groupValue: quickFavId,
              child: Column(
                children: list
                    .map(
                      (item) => RadioListTile(
                        toggleable: true,
                        dense: true,
                        title: Text(item.title),
                        value: item.id,
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        ),
      );
    } else {
      res.toast();
    }
  }
}

Future<void> _showReplyCountDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      title: const Text('连接重试次数'),
      min: 0,
      max: 8,
      divisions: 8,
      precise: 0,
      value: Pref.retryCount.toDouble(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(SettingBoxKey.retryCount, res.toInt());
    setState();
    SmartDialog.showToast('重启生效');
  }
}

Future<void> _showReplyDelayDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      title: const Text('连接重试间隔'),
      min: 0,
      max: 1000,
      divisions: 10,
      precise: 0,
      value: Pref.retryDelay.toDouble(),
      suffix: 'ms',
    ),
  );
  if (res != null) {
    await GStorage.setting.put(SettingBoxKey.retryDelay, res.toInt());
    setState();
    SmartDialog.showToast('重启生效');
  }
}

void _showProxyDialog(BuildContext context) {
  String systemProxyHost = Pref.systemProxyHost;
  String systemProxyPort = Pref.systemProxyPort;

  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('设置代理'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 6),
          TextFormField(
            initialValue: systemProxyHost,
            decoration: const InputDecoration(
              isDense: true,
              labelText: '请输入Host，使用 . 分隔符',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(6)),
              ),
            ),
            onChanged: (e) => systemProxyHost = e,
          ),
          const SizedBox(height: 10),
          TextFormField(
            initialValue: systemProxyPort,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              isDense: true,
              labelText: '请输入Port',
              border: OutlineInputBorder(borderRadius: .all(.circular(6))),
            ),
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (e) => systemProxyPort = e,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: Get.back,
          child: Text(
            '取消',
            style: TextStyle(color: ColorScheme.of(context).outline),
          ),
        ),
        TextButton(
          onPressed: () {
            Get.back();
            GStorage.setting.put(
              SettingBoxKey.systemProxyHost,
              systemProxyHost,
            );
            GStorage.setting.put(
              SettingBoxKey.systemProxyPort,
              systemProxyPort,
            );
          },
          child: const Text('确认'),
        ),
      ],
    ),
  );
}

void _showCacheDialog(BuildContext context, VoidCallback setState) {
  String valueStr = '';
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('最大缓存大小'),
      content: TextField(
        maxLength: 6,
        autofocus: true,
        onChanged: (value) => valueStr = value,
        keyboardType: TextInputType.number,
        inputFormatters: FilteringText.decimal,
        decoration: const InputDecoration(suffixText: 'MB'),
      ),
      actions: [
        TextButton(
          onPressed: Get.back,
          child: Text(
            '取消',
            style: TextStyle(color: ColorScheme.of(context).outline),
          ),
        ),
        TextButton(
          onPressed: () async {
            try {
              final val = num.parse(valueStr);
              Get.back();
              await GStorage.setting.put(
                SettingBoxKey.maxCacheSize,
                val * (1 << 20),
              );
              setState();
            } catch (e) {
              SmartDialog.showToast(e.toString());
            }
          },
          child: const Text('确定'),
        ),
      ],
    ),
  );
}

Future<void> _showAutoUpdateDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final freq = await showDialog<double>(
    context: context,
    builder: (context) => SelectDialog<double>(
      title: '检查更新',
      value: Pref.autoUpdateFreq,
      values: const [
        (0.0, '开发'),
        (0.25, '经常'),
        (1.0, '正常'),
        (3.0, '更少'),
        (5.0, '极少'),
        (10.0, '仅重大'),
      ],
    ),
  );
  if (freq == null) return;
  await GStorage.setting.put(SettingBoxKey.autoUpdateFreq, freq);
  setState();
}

Future<void> _showTripleModeDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final mode = await showDialog<int>(
    context: context,
    builder: (context) => SelectDialog<int>(
      title: '使用新版三连方案',
      value: Pref.tripleMode,
      values: const [
        (0, '默认'),
        (1, '改进'),
        (2, '回退'),
      ],
    ),
  );
  if (mode == null) return;
  await GStorage.setting.put(SettingBoxKey.tripleMode, mode);
  setState();
}

Future<void> _showWebviewUaDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final type = await showDialog<int>(
    context: context,
    builder: (context) => SelectDialog<int>(
      title: 'WebView User-Agent',
      value: Pref.webviewUaType,
      values: const [
        (0, '浏览器'),
        (1, 'Bili'),
        (2, '自定义'),
        (3, 'BiliApp'),
        (4, '哔哩网页版'),
      ],
    ),
  );
  if (type == null || !context.mounted) return;

  if (type != 2) {
    await GStorage.setting.put(SettingBoxKey.webviewUaType, type);
    setState();
    return;
  }

  var custom = Pref.webviewUaCustom;
  final value = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('自定义 User-Agent'),
      content: TextFormField(
        autofocus: true,
        initialValue: custom,
        minLines: 1,
        maxLines: 4,
        onChanged: (value) => custom = value,
      ),
      actions: [
        TextButton(
          onPressed: Get.back,
          child: Text(
            '取消',
            style: TextStyle(color: ColorScheme.of(context).outline),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(custom.trim()),
          child: const Text('保存'),
        ),
      ],
    ),
  );
  if (value == null || value.isEmpty) return;

  await Future.wait([
    GStorage.setting.put(SettingBoxKey.webviewUaCustom, value),
    GStorage.setting.put(SettingBoxKey.webviewUaType, type),
  ]);
  setState();
}

const _exitBehaviorLabels = [
  '收到托盘并暂停播放',
  '收到托盘并继续播放',
  '彻底关闭应用程序',
];

Future<void> _showExitBehaviorDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final value = await showDialog<int>(
    context: context,
    builder: (context) => SelectDialog<int>(
      title: '退出时行为',
      value: Pref.exitBehavior,
      values: const [
        (0, '收到托盘并暂停播放'),
        (1, '收到托盘并继续播放'),
        (2, '彻底关闭应用程序'),
      ],
    ),
  );
  if (value == null) return;
  await GStorage.setting.put(SettingBoxKey.exitBehavior, value);
  WindowController.instance.exitBehavior = value;
  setState();
}