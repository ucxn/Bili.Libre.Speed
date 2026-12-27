import 'dart:io' show Platform;

import 'package:PiliBro/common/widgets/custom_icon.dart';
import 'package:PiliBro/models/common/reply/reply_sort_type.dart';
import 'package:PiliBro/pages/setting/models/model.dart';
import 'package:PiliBro/pages/setting/widgets/select_dialog.dart';
import 'package:PiliBro/pages/setting/widgets/slider_dialog.dart';
import 'package:PiliBro/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart' hide RefreshIndicator;

List<SettingsModel> get replySettings => [
  SwitchModel(
    title: '显示视频评论',
    leading: const Icon(MdiIcons.commentTextOutline),
    setKey: SettingBoxKey.showVideoReply,
    defaultVal: Pref.showVideoReply,
  ),
  SwitchModel(
    title: '显示番剧评论',
    leading: const Icon(MdiIcons.commentTextOutline),
    setKey: SettingBoxKey.showBangumiReply,
    defaultVal: Pref.showBangumiReply,
  ),
  NormalModel(
    title: '评论折叠行数',
    subtitle: '0行为不折叠',
    leading: const Icon(Icons.compress),
    getTrailing: (theme) => Text(
      '${ReplyItemGrpc.replyLengthLimit}行',
      style: theme.textTheme.titleSmall,
    ),
    onTap: _showReplyLengthDialog,
  ),
  SwitchModel(
    title: '记录评论',
    leading: const Icon(Icons.message_outlined),
    setKey: SettingBoxKey.saveReply,
    defaultVal: Pref.saveReply,
    needReboot: true,
  ),
  SwitchModel(
    title: '发评反诈',
    subtitle: '发送评论后检查评论是否可见',
    leading: const Icon(CustomIcons.shield_reply),
    setKey: SettingBoxKey.enableCommAntifraud,
    defaultVal: Pref.enableCommAntifraud,
  ),
  if (Platform.isAndroid)
    SwitchModel(
      title: '使用「哔哩发评反诈」检查评论',
      subtitle: '若未安装该应用，可能会导致上一开关失效；但哥哥科技版已经缓解该问题！',
      leading: const Icon(
        FontAwesomeIcons.b,
        size: 22,
      ),
      setKey: SettingBoxKey.biliSendCommAntifraud,
      defaultVal: Pref.biliSendCommAntifraud,
    ),
  NormalModel(
    title: '线程式评论折叠阈值',
    getSubtitle: () => '当前：「${Pref.foldDepth}」，0为不折叠',
    leading: const Icon(Icons.compress),
    onTap: _showReplyDepthDialog,
  ),
  SplitModel(
    normalModel: NormalModel.split(
      title: '自动树状显示楼中楼',
      getSubtitle: () =>
          '评论数在 ${Pref.autoReplyTreeMin}~${Pref.autoReplyTreeMax} 条时自动按树状展开，点击左侧改范围',
      leading: const Icon(Icons.account_tree_outlined),
    ),
    switchModel: SwitchModel.split(
      defaultVal: Pref.autoReplyTree,
      setKey: SettingBoxKey.autoReplyTree,
      onTap: _showAutoReplyTreeDialog,
    ),
  ),
  SwitchModel(
    title: '评论区搜索关键词',
    subtitle: '展示评论区搜索关键词',
    leading: const Icon(Icons.search_outlined),
    setKey: SettingBoxKey.enableWordRe,
    defaultVal: Pref.enableWordRe,
    onChanged: (value) => ReplyItemGrpc.enableWordRe = value,
  ),
  SwitchModel(
    title: '默认展示评论区',
    subtitle: '在视频详情页默认切换至评论区页（仅Tab型布局）',
    leading: const Icon(Icons.mode_comment_outlined),
    setKey: SettingBoxKey.defaultShowComment,
    defaultVal: Pref.defaultShowComment,
  ),
  SwitchModel(
    title: '评论区显示视频大小和码率',
    leading: const Icon(Icons.data_usage),
    setKey: SettingBoxKey.replyStreamInfo,
    defaultVal: Pref.replyStreamInfo,
  ),
  NormalModel(
    title: '评论展示',
    leading: const Icon(Icons.whatshot_outlined),
    getSubtitle: () => '当前优先展示「${Pref.replySortType.desc}」',
    onTap: _showReplySortDialog,
  ),
  NormalModel(
    title: '楼中楼评论展示',
    leading: const Icon(Icons.subdirectory_arrow_right_outlined),
    getSubtitle: () => '当前优先展示「${Pref.reply2SortType.reply2Title}」',
    onTap: _showReply2SortDialog,
  ),
];

void _showReplyLengthDialog(BuildContext context, VoidCallback setState) {
  String replyLengthLimit = ReplyItemGrpc.replyLengthLimit.toString();
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('评论折叠行数'),
      content: TextFormField(
        autofocus: true,
        initialValue: replyLengthLimit,
        keyboardType: TextInputType.number,
        onChanged: (value) => replyLengthLimit = value,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(suffixText: '行'),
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
              final val = int.parse(replyLengthLimit);
              Get.back();
              ReplyItemGrpc.replyLengthLimit = val == 0 ? null : val;
              await GStorage.setting.put(SettingBoxKey.replyLengthLimit, val);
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

Future<void> _showReplySortDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<ReplySortType>(
    context: context,
    builder: (context) => SelectDialog<ReplySortType>(
      title: '评论展示',
      value: Pref.replySortType,
      values: ReplySortType.values.take(2).map((e) => (e, e.desc)).toList(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(SettingBoxKey.replySortType, res.index);
    setState();
  }
}

Future<void> _showReply2SortDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<ReplySortType>(
    context: context,
    builder: (context) => SelectDialog<ReplySortType>(
      title: '评论楼中楼展示',
      value: Pref.reply2SortType,
      values: ReplySortType.values
          .take(2)
          .map((e) => (e, e.reply2Title))
          .toList(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(SettingBoxKey.reply2SortType, res.index);
    setState();
  }
}

Future<void> _showReplyDepthDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      title: const Text('线程式评论折叠阈值'),
      min: 0,
      max: 18,
      divisions: 19,
      precise: 0,
      value: Pref.foldDepth.toDouble(),
    ),
  );
  if (res != null) {
    GStorage.setting.put(SettingBoxKey.foldDepth, res.toInt());
    setState();
  }
}

Future<void> _showAutoReplyTreeDialog(BuildContext context) async {
  var minStr = Pref.autoReplyTreeMin.toString();
  var maxStr = Pref.autoReplyTreeMax.toString();
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('自动树状显示评论数范围'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            initialValue: minStr,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: '最少评论数（默认 10）'),
            onChanged: (v) => minStr = v,
          ),
          TextFormField(
            initialValue: maxStr,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: '最多评论数（默认 40）',
              helperText: '单页 20 条，超过 20 条会自动翻页拉完再建树',
              helperMaxLines: 2,
            ),
            onChanged: (v) => maxStr = v,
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
          onPressed: () => Get.back(result: true),
          child: const Text('确定'),
        ),
      ],
    ),
  );
  if (ok != true) return;
  final minVal = int.tryParse(minStr);
  final maxVal = int.tryParse(maxStr);
  if (minVal == null || maxVal == null) {
    SmartDialog.showToast('请输入有效数字');
    return;
  }
  await GStorage.setting.putAll({
    SettingBoxKey.autoReplyTreeMin: minVal,
    SettingBoxKey.autoReplyTreeMax: maxVal,
  });
}