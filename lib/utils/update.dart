import 'dart:ffi';
import 'dart:io' show Directory, File, Platform, Process, ProcessStartMode;
import 'dart:isolate' show Isolate;

import 'package:PiliBro/build_config.dart';
import 'package:PiliBro/common/constants.dart';
import 'package:PiliBro/http/api.dart';
import 'package:PiliBro/http/browser_ua.dart';
import 'package:PiliBro/http/init.dart';
import 'package:PiliBro/http/member.dart';
import 'package:PiliBro/pages/setting/pc_check.dart';
import 'package:PiliBro/services/brotech_scripts.dart';
import 'package:PiliBro/services/daily_checkin.dart';
import 'package:PiliBro/utils/accounts.dart';
import 'package:PiliBro/utils/accounts/account.dart';
import 'package:PiliBro/utils/android/android_helper.dart';
import 'package:PiliBro/utils/page_utils.dart';
import 'package:PiliBro/utils/share_utils.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:crypto/crypto.dart' show sha256;
import 'package:device_info_plus/device_info_plus.dart';
import 'package:dio/dio.dart';
import 'package:ffi/ffi.dart' show StringUtf16Pointer, Utf16, Utf16Pointer, calloc;
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

Future<String> _sha256File(String path) async =>
    (await sha256.bind(File(path).openRead()).first).toString();

Future<String> _computeFileSha256(String path) =>
    Isolate.run(() => _sha256File(path));

abstract final class Update {
  static bool forced = false;

  static const _deviceChannel = MethodChannel('pilibro/device');

  static const List<({String label, String prefix})> _mirrors = [
    (label: 'HiWiki 加速', prefix: 'https://gh.idayer.com/'),
    (label: 'GH-Proxy 加速', prefix: 'https://gh-proxy.com/'),
    (label: 'GHProxy.net 加速', prefix: 'https://ghproxy.net/'),
    (label: 'GHFast 加速', prefix: 'https://ghfast.top/'),
    (label: '直连 GitHub', prefix: ''),
  ];

  static const Set<String> _mainlandProvinces = {
    '北京', '天津', '河北', '山西', '内蒙古', '辽宁', '吉林', '黑龙江',
    '上海', '江苏', '浙江', '安徽', '福建', '江西', '山东', '河南',
    '湖北', '湖南', '广东', '广西', '海南', '重庆', '四川', '贵州',
    '云南', '西藏', '陕西', '甘肃', '青海', '宁夏', '新疆', '中国大陆'};

  static final _nonMainlandUtc8Tz = RegExp(
    r'\b(?:HKT|SGT|MYT|PHT|AWST|WITA|ULAT|IRKT|BNT)\b|'
    r'hong\s*kong|macau|macao|taipei|taiwan|singapore|malaysia|kuala\s*lumpur|'
    r'manila|philippines|perth|australia|makassar|ulaanbaatar|irkutsk|brunei|'
    r'香港|澳门|澳門|台北|臺北|台湾|臺灣|新加坡|马来西亚|馬來西亞|吉隆坡|马尼拉|菲律宾|菲律賓|珀斯|澳大利亚|澳洲|乌兰巴托|烏蘭巴托|伊尔库茨克|文莱',
    caseSensitive: false,
  );

  static ({bool systemVpn, bool appVpn}) _readAndroidVpn() {
    if (!Platform.isAndroid) return (systemVpn: false, appVpn: false);
    final flags = PiliAndroidHelper.vpnFlags();
    return (systemVpn: flags & 2 != 0, appVpn: flags & 1 != 0);
  }

  static Abi? _winAbi;

  static Abi _windowsAbi() {
    if (_winAbi != null) return _winAbi!;
    try {
      final k32 = DynamicLibrary.open('kernel32.dll');
      final getCurrentProcess = k32.lookupFunction<IntPtr Function(), int Function()>(
        'GetCurrentProcess',
      );
      final isWow64Process2 = k32.lookupFunction<
        Int32 Function(IntPtr, Pointer<Uint16>, Pointer<Uint16>),
        int Function(int, Pointer<Uint16>, Pointer<Uint16>)
      >('IsWow64Process2');
      final pProc = calloc<Uint16>();
      final pNative = calloc<Uint16>();
      try {
        if (isWow64Process2(getCurrentProcess(), pProc, pNative) != 0) {
          return _winAbi = switch (pNative.value) {
            0xAA64 => Abi.windowsArm64,
            0x8664 => Abi.windowsX64,
            0x014C => Abi.windowsIA32,
            _ => Abi.current(),
          };
        }
      } finally {
        calloc
          ..free(pNative)
          ..free(pProc);
      }
    } catch (_) {}
    return _winAbi = Abi.current();
  }

  static bool _hasWindowsSystemProxy() {
    try {
      final advapi32 = DynamicLibrary.open('advapi32.dll');
      final regGetValueW = advapi32.lookupFunction<
        Int32 Function(
          IntPtr,
          Pointer<Utf16>,
          Pointer<Utf16>,
          Uint32,
          Pointer<Uint32>,
          Pointer<Void>,
          Pointer<Uint32>,
        ),
        int Function(
          int,
          Pointer<Utf16>,
          Pointer<Utf16>,
          int,
          Pointer<Uint32>,
          Pointer<Void>,
          Pointer<Uint32>,
        )
      >('RegGetValueW');

      // HKEY_CURRENT_USER = ((HKEY)(ULONG_PTR)((LONG)0x80000001))
      const hkeyCurrentUser = -0x7fffffff;
      const rrfRtRegSz = 0x00000002;
      const rrfRtRegDword = 0x00000010;
      final subKey =
          r'Software\Microsoft\Windows\CurrentVersion\Internet Settings'
              .toNativeUtf16();
      final sizePtr = calloc<Uint32>();
      try {
        bool hasNonEmptyRegSz(String valueName) {
          final namePtr = valueName.toNativeUtf16();
          final buf = calloc<Uint16>(512);
          try {
            sizePtr.value = 1024;
            final status = regGetValueW(
              hkeyCurrentUser,
              subKey,
              namePtr,
              rrfRtRegSz,
              nullptr,
              buf.cast(),
              sizePtr,
            );
            return status == 0 && buf.cast<Utf16>().toDartString().trim().isNotEmpty;
          } finally {
            calloc
              ..free(buf)
              ..free(namePtr);
          }
        }

        final enableName = 'ProxyEnable'.toNativeUtf16();
        final enableVal = calloc<Uint32>();
        var proxyEnabled = false;
        try {
          sizePtr.value = 4;
          final status = regGetValueW(
            hkeyCurrentUser,
            subKey,
            enableName,
            rrfRtRegDword,
            nullptr,
            enableVal.cast(),
            sizePtr,
          );
          proxyEnabled = status == 0 && enableVal.value != 0;
        } finally {
          calloc
            ..free(enableVal)
            ..free(enableName);
        }

        if (proxyEnabled && hasNonEmptyRegSz('ProxyServer')) return true;
        return hasNonEmptyRegSz('AutoConfigURL');
      } finally {
        calloc
          ..free(sizePtr)
          ..free(subKey);
      }
    } catch (_) {
      return false;
    }
  }

  /// 仅用于桌面端决策是否把更新交给走系统代理的浏览器；软件自身不走该代理、也不修改任何设置。
  static Future<bool> _hasDesktopSystemProxy() async {
    if (Platform.isWindows) {
      return _hasWindowsSystemProxy();
    }
    if (Platform.isMacOS) {
      try {
        final res = await Process.run(
          'scutil',
          const ['--proxy'],
        ).timeout(const Duration(seconds: 2));
        if (res.exitCode == 0) {
          final out = res.stdout.toString();
          return RegExp(
            r'(?:HTTP|HTTPS|SOCKS|ProxyAutoConfig)Enable\s*:\s*1',
          ).hasMatch(out);
        }
      } catch (_) {}
      return false;
    }
    if (Platform.isLinux) {
      const keys = [
        'https_proxy',
        'HTTPS_PROXY',
        'http_proxy',
        'HTTP_PROXY',
        'all_proxy',
        'ALL_PROXY',
      ];
      return keys.any((k) => (Platform.environment[k]?.trim().isNotEmpty) ?? false);
    }
    return false;
  }

  /// 仅在更新弹窗准备弹出时调用一次：优先读已登录主账号主页的 IP 属地判断是否中国大陆，
  /// 未登录或接口超时/失败时回退到设备 UTC+8 时区判断。
  static Future<bool> _isMainlandChina() async {
    try {
      final account = Accounts.main;
      if (account.isLogin && account.mid > 0) {
        final res = await MemberHttp.space(mid: account.mid)
            .timeout(const Duration(seconds: 3));
        final tags = res.dataOrNull?.card?.spaceTag;
        if (tags != null) {
          for (final tag in tags) {
            if (tag.type == 'location' && tag.title != null) {
              final loc =
                  tag.title!.replaceFirst(RegExp(r'^IP属地[：:]\s*'), '').trim();
              if (loc.isNotEmpty && loc != '未知') {
                // 漢口特別市直连
                return !const ['漢口', '汉口', '江岸', '江汉', '硚口', '武汉', '武漢'].any(loc.contains) &&
                    _mainlandProvinces.any(loc.startsWith);
              }
            }
          }
        }
      }
    } catch (_) {}
    final now = DateTime.now();
    if (now.timeZoneOffset != const Duration(hours: 8)) return false;
    return !_nonMainlandUtc8Tz.hasMatch(now.timeZoneName);
  }

  static Future<bool> _canReachGoogle() async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 2),
        receiveTimeout: const Duration(seconds: 2),
      ),
    );
    try {
      final res = await dio.head<void>('https://www.google.com/generate_204');
      return res.statusCode == 204;
    } catch (_) {
      return false;
    } finally {
      dio.close();
    }
  }

  static int _lastSlotMs = 0;

  static double _parseVer(String s) {
    var n = 0.0, div = 1.0, dot = false;
    for (var i = 0; i < s.length; i++) {
      final c = s.codeUnitAt(i);
      if (c > 47 && c < 58) {
        if (dot) {
          div *= 10;
          n += (c - 48) / div;
        } else {
          n = n * 10 + (c - 48);
        }
      } else if (c == 46) {
        dot = true;
      } else if (n > 0 || dot) {
        break;
      }
    }
    return n;
  }

  static void onLaunch([bool isLaunch = true]) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (!isLaunch && !(nowMs - _lastSlotMs > 10000000)) return;
    _lastSlotMs = nowMs;
    final cache = GStorage.localCache;
    final n = BroTechScripts.list.length + 1;
    var slot = cache.get(LocalCacheKey.launchSlot, defaultValue: 1) as int;
    final retry = slot & 65536 != 0;
    slot &= ~65536;
    final now = DateTime.now().subtract(const Duration(hours: 4));
    final today = now.year * 10000 + now.month * 100 + now.day;
    final stamp = cache.get(LocalCacheKey.launchDay, defaultValue: 0) as int;
    final last = stamp ~/ 1000;
    if (today != last) {
      slot %= n;
      final year = last ~/ 10000;
      final day = now.year > year
          ? 1
          : stamp - last * 1000 + (today > last ? 1 : 0);
      DailyCheckin.onNewDay(day, () {
        if (now.year > year && stamp != 0) {
          cache.put(LocalCacheKey.launchYears, {
            ...?cache.get(LocalCacheKey.launchYears) as Map?,
            '$year': stamp - last * 1000,
          });
        }
        cache.put(LocalCacheKey.launchDay, today * 1000 + day);
      });
    }
    if (Platform.isWindows && cache.get(LocalCacheKey.pcChecked) == null) {
      cache.put(LocalCacheKey.pcChecked, true);
      GStorage.setting.put(SettingBoxKey.autoPlayEnable, true);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => PcCheck.onFirstLaunch(),
      );
    }
    cache.put(LocalCacheKey.launchSlot, slot + 1);
    final bucket = today != last ? slot : slot % n;
    final ignore = cache.get(LocalCacheKey.updateIgnore);
    if (bucket == 0 || retry || (ignore is Map && ignore['temporary'] == false)) {
      checkUpdate(true, false, retry);
    }
    if (bucket != 0 && slot & 16 == 0) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => BroTechScripts.refresh(bucket - 1),
      );
    }
  }

  // 检查更新
  static Future<void> checkUpdate([
    bool isAuto = true,
    bool includePrerelease = false,
    bool isRetry = false,
  ]) async {
    if (kDebugMode) return;
    SmartDialog.dismiss();
    try {
      final options = Options(
        headers: {'user-agent': BrowserUa.mob},
        extra: {'account': const NoAccount()},
      );
      dynamic data;
      List? releases;
      var fromProxy = false;
      if (!includePrerelease) {
        // 带 Latest 标签的正式版；没有（比如只剩预发布）时 GitHub 返回 404，退回列表第一项
        final latest = await Request().get('${Api.latestApp}/latest', options: options);
        if (latest.data is Map && latest.data['tag_name'] != null) {
          data = latest.data;
        } else if (isAuto && !isRetry) {
          final cache = GStorage.localCache;
          cache.put(
            LocalCacheKey.launchSlot,
            (cache.get(LocalCacheKey.launchSlot, defaultValue: 1) as int) |
                65536,
          );
        }
      }
      if (data == null) {
        final res = await Request().get(Api.latestApp, options: options);
        if (res.data is List && res.data.isNotEmpty) {
          data = (releases = res.data as List)[0];
        }
        if (data == null && !includePrerelease) {
          final proxy = await Request().get(
            'https://gh-proxy.com/${Api.latestApp}/latest',
            options: options,
          );
          if (proxy.data is Map && proxy.data['tag_name'] != null) {
            data = proxy.data;
            fromProxy = true;
          }
        }
        if (data == null) {
          if (!isAuto) {
            SmartDialog.showToast('检查更新失败，GitHub接口未返回数据，请检查网络');
          }
          return;
        }
      }
      final version = (data['tag_name'] ?? data['target_commitish']).toString();
      final updateIgnore = GStorage.localCache.get(LocalCacheKey.updateIgnore);
      if (isAuto && updateIgnore is Map) {
        final ignoredVersion = updateIgnore['version']?.toString();
        if (updateIgnore['temporary'] == true || ignoredVersion == version) {
          return;
        }
        GStorage.localCache.delete(LocalCacheKey.updateIgnore);
      }
      if (BuildConfig.commitHash == data['target_commitish']) {
        if (!isAuto) {
          SmartDialog.showToast('已是最新版本');
        }
      } else {
        var isMajor = false;
        var isForced = false;
        if (isAuto) {
          final nowMs = DateTime.now().millisecondsSinceEpoch;
          final rawBody = '${data['body']}';
          final ctlStart = rawBody.lastIndexOf('<!--PB:');
          var hit = false;
          if (ctlStart > -1) {
            final p = rawBody
                .substring(ctlStart + 7, rawBody.indexOf('-->', ctlStart + 7))
                .split(',');
            final mode = int.parse(p[2]);
            if (mode != 0) {
              final hours = int.parse(p[0]);
              final minTag = p[1].trim();
              hit = (hours == 0 && minTag == '0') ||
                  (hours > 0 &&
                      nowMs - BuildConfig.buildTime * 1000 > hours * 3600000);
              if (!hit && minTag != '0' && !fromProxy) {
                final listData =
                    releases ??
                    (await Request().get(Api.latestApp, options: options)).data;
                if (listData is List) {
                  hit = true;
                  for (final item in listData) {
                    final tag = item['tag_name'];
                    if (tag == BuildConfig.rawVersionName) {
                      hit = false;
                      break;
                    }
                    if (tag == minTag) break;
                  }
                }
              }
              if (hit) {
                if (mode == -1) {
                  await GStorage.localCache.put(
                    LocalCacheKey.updateIgnore,
                    {
                      'version': version,
                      'temporary': false,
                    },
                  );
                  return;
                }
                isForced = mode == 9;
                isMajor = mode > 1;
              }
            }
          }
          if (!hit) {
            final score =
                (_parseVer(version) - _parseVer(BuildConfig.versionName)).abs() *
                    650 +
                (nowMs - BuildConfig.buildTime * 1000) * 1.1574074074074073e-8;
            final f = Pref.autoUpdateFreq;
            if (!(score > 15 * f)) return;
            isMajor = score > 50 * f;
          }
        }
        final androidAbi = Platform.isAndroid
            ? (await DeviceInfoPlugin().androidInfo).supportedAbis.first
            : null;
        final initialVpn = _readAndroidVpn();
        // 系统开着 VPN/代理但本软件自身不走代理时，默认勾选「浏览器更新」直连 GitHub
        var browserUpdate = fromProxy ||
            (Platform.isAndroid
                ? (initialVpn.systemVpn && !initialVpn.appVpn)
                : await _hasDesktopSystemProxy());
        // 虚拟国外：应用走 VPN、IP 属地/时区非大陆、或直连可通 Google 均视为国外，联动始终保持直连 GitHub
        final isOverseas = (Platform.isAndroid && initialVpn.appVpn) ||
            !(await _isMainlandChina()) ||
            (!browserUpdate && await _canReachGoogle());
        String pickMirror(bool viaBrowser) =>
            (isOverseas || viaBrowser) ? '' : _mirrors.first.prefix;
        var mirrorPrefix = pickMirror(browserUpdate);

        forced = isForced;
        SmartDialog.show(
          useSystem: true,
          clickMaskDismiss: !isMajor,
          backType: isForced ? SmartBackType.block : SmartBackType.normal,
          onDismiss: isForced ? () => forced = false : null,
          animationType: SmartAnimationType.centerFade_otherSlide,
          builder: (context) {
            final colorScheme = ColorScheme.of(context);
            return StatefulBuilder(
              builder: (context, setDialogState) {
                Widget downloadBtn(String text, {String? ext, String? targetAbi}) =>
                    TextButton(
                      autofocus: ext == null && targetAbi == null,
                      onPressed: () => onDownload(
                        data,
                        ext: ext,
                        targetAbi: targetAbi ?? androidAbi,
                        mirrorPrefix: mirrorPrefix,
                        inApp: !browserUpdate,
                        fromProxy: fromProxy,
                      ),
                      child: Text(text),
                    );
                final body = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${data['tag_name']}${data['prerelease'] == true ? '（预发布）' : ''}',
                                  style: const TextStyle(fontSize: 20),
                                ),
                                const SizedBox(height: 8),
                                // 发布正文从设备徽标那块 HTML 起是给网页看的，只留前面的说明
                                Text(
                                  '${data['body']}'
                                      .split('<div align="center">')
                                      .first
                                      .replaceAll('<!--PB_EXTRA_7K9X', '')
                                      .replaceAll('PB_EXTRA_7K9X-->', '')
                                      .trim(),
                                ),
                                TextButton(
                                  onPressed: () => PageUtils.launchURL(
                                    '${Constants.sourceCodeUrl}/compare/${BuildConfig.rawVersionName}..$version',
                                  ),
                                  child: Text(
                                    "点此查看完整更新(即commit)内容",
                                    style: TextStyle(color: colorScheme.primary),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            DropdownButton<String>(
                              value: mirrorPrefix,
                              isDense: true,
                              underline: const SizedBox.shrink(),
                              style: TextStyle(
                                fontSize: 13,
                                color: isOverseas && mirrorPrefix.isEmpty
                                    ? colorScheme.outline
                                    : colorScheme.onSurface,
                              ),
                              iconEnabledColor:
                                  isOverseas && mirrorPrefix.isEmpty
                                  ? colorScheme.outline
                                  : null,
                              items: [
                                for (final m in _mirrors)
                                  DropdownMenuItem(
                                    value: m.prefix,
                                    child: Text(m.label),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  setDialogState(() => mirrorPrefix = v);
                                }
                              },
                            ),
                            InkWell(
                              borderRadius: BorderRadius.circular(4),
                              onTap: () => setDialogState(() {
                                browserUpdate = !browserUpdate;
                                mirrorPrefix = pickMirror(browserUpdate);
                              }),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: Checkbox(
                                      value: browserUpdate,
                                      onChanged: (v) => setDialogState(() {
                                        browserUpdate = v ?? false;
                                        mirrorPrefix = pickMirror(browserUpdate);
                                      }),
                                      materialTapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '用浏览器打开',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: colorScheme.onSurface,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                final actions = <Widget>[
                    if (isAuto && !isForced)
                      TextButton(
                        onPressed: () async {
                          await GStorage.localCache.put(
                            LocalCacheKey.updateIgnore,
                            {
                              'version': version,
                              'temporary': false,
                            },
                          );
                          SmartDialog.dismiss();
                        },
                        child: Text(
                          '忽略本版',
                          style: TextStyle(color: colorScheme.outline),
                        ),
                      ),
                    TextButton(
                      onPressed: () async {
                        await GStorage.localCache.put(
                          LocalCacheKey.updateIgnore,
                          {
                            'version': version,
                            'temporary': true,
                          },
                        );
                        SmartDialog.dismiss();
                      },
                      child: Text(
                        '忽略几天',
                        style: TextStyle(color: colorScheme.outline),
                      ),
                    ),
                    // 发行仓：x64 有 rar 和 exe，WoA (ARM64) 只有 exe，32 位只有 7z
                    if (Platform.isWindows) ...[
                      if (_windowsAbi() == Abi.windowsIA32)
                        downloadBtn('7z', ext: '7z')
                      else if (_windowsAbi() == Abi.windowsArm64)
                        downloadBtn('exe', ext: 'exe')
                      else ...[
                        downloadBtn('rar', ext: 'rar'),
                        downloadBtn('exe', ext: 'exe'),
                      ],
                    ] else if (Platform.isLinux) ...[
                      downloadBtn('rpm', ext: 'rpm'),
                      downloadBtn('deb', ext: 'deb'),
                      downloadBtn('tar.xz', ext: 'tar.xz'),
                    ] else if (androidAbi == 'arm64-v8a') ...[
                      downloadBtn('手机版（装完更省空间）', targetAbi: 'arm64-full'),
                      downloadBtn('平板版（下载过程省流）'),
                    ] else
                      downloadBtn('更新'),
                ];
                return isMajor
                    ? Dialog.fullscreen(
                        child: SafeArea(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  '🎉 发现新版本 ',
                                  style: TextStyle(fontSize: 22),
                                ),
                                const SizedBox(height: 16),
                                Expanded(child: body),
                                const SizedBox(height: 12),
                                OverflowBar(
                                  alignment: MainAxisAlignment.end,
                                  spacing: 8,
                                  children: actions,
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    : AlertDialog(
                        title: const Text('🎉 发现新版本 '),
                        content: SizedBox(height: 310, child: body),
                        actions: actions,
                      );
              },
            );
          },
        );
      }
    } catch (e) {
      if (kDebugMode) debugPrint('failed to check update: $e');
    }
  }

  static Future<({String url, String name, String? sha256})> _resolveAsset(
    Map data, {
    String? ext,
    String? targetAbi,
  }) async {
    final String plat;
    final String? arch;
    if (Platform.isAndroid) {
      plat =
          targetAbi ?? (await DeviceInfoPlugin().androidInfo).supportedAbis.first;
      arch = null;
    } else {
      final abi = Platform.isWindows ? _windowsAbi() : Abi.current();
      plat = abi == Abi.windowsArm64 ? 'WoA' : Platform.operatingSystem;
      arch = switch (abi) {
        Abi.windowsX64 => '_x64',
        Abi.windowsArm64 => '_aarch64',
        Abi.windowsIA32 => '_x86',
        Abi.linuxX64 => '_amd64',
        Abi.linuxArm64 => '_arm64',
        _ => null,
      };
    }
    final assets = data['assets'];
    if (assets is List && assets.isNotEmpty) {
      for (final i in assets) {
        final String name = i['name'];
        if (name.contains(plat) &&
            (arch == null || name.contains(arch)) &&
            (ext == null || ext.isEmpty || name.endsWith(ext))) {
          final rawDigest = i['digest']?.toString();
          final expected = rawDigest != null && rawDigest.startsWith('sha256:')
              ? rawDigest.substring(7).toLowerCase()
              : null;
          return (
            url: i['browser_download_url'] as String,
            name: name,
            sha256: expected,
          );
        }
      }
    }
    throw UnsupportedError('platform not found: $plat');
  }

  // 下载适用于当前系统的安装包
  static Future<void> onDownload(
    Map data, {
    String? ext,
    String? targetAbi,
    String mirrorPrefix = '',
    bool inApp = false,
    bool fromProxy = false,
  }) async {
    final cache = GStorage.localCache;
    cache.put(
      LocalCacheKey.launchSlot,
      (cache.get(LocalCacheKey.launchSlot, defaultValue: 1) as int) | 65536,
    );
    SmartDialog.dismiss();
    try {
      final asset = await _resolveAsset(data, ext: ext, targetAbi: targetAbi);
      if (fromProxy &&
          !asset.url.startsWith('${Constants.sourceCodeUrl}/releases/download/')) {
        throw StateError('untrusted download url');
      }
      final targetUrl =
          mirrorPrefix.isEmpty ? asset.url : '$mirrorPrefix${asset.url}';
      if (!inApp) {
        PageUtils.launchURL(targetUrl);
        return;
      }
      final sha256 = fromProxy ? null : asset.sha256;
      await _downloadAndInstall(
        rawUrl: asset.url,
        // 无官方 SHA-256 时禁止应用内走镜像源，直接切回直连 GitHub
        mirrorPrefix: sha256 == null ? '' : mirrorPrefix,
        fileName: asset.name,
        expectedSha256: sha256,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('download error: $e');
      PageUtils.launchURL('${Constants.sourceCodeUrl}/releases/latest');
    }
  }

  static Future<String> _resolveSavePath(String fileName) async {
    if (Platform.isAndroid) {
      final tmp = await getTemporaryDirectory();
      final dir = Directory('${tmp.path}/installer');
      if (!dir.existsSync()) await dir.create(recursive: true);
      return '${dir.path}/update.apk';
    }
    final isExeInstaller = Platform.isWindows && fileName.endsWith('.exe');
    final baseDir = isExeInstaller || Platform.isIOS
        ? await getTemporaryDirectory()
        : (await getDownloadsDirectory())!;
    final dir = isExeInstaller || Platform.isIOS
        ? Directory('${baseDir.path}/installer')
        : baseDir;
    if (!dir.existsSync()) await dir.create(recursive: true);
    return '${dir.path}${Platform.pathSeparator}$fileName';
  }

  static Future<void> _openDownloadedFile(String savePath) async {
    if (Platform.isAndroid) {
      await _deviceChannel.invokeMethod('installApk', {'path': savePath});
    } else if (Platform.isWindows) {
      if (savePath.toLowerCase().endsWith('.exe')) {
        await Process.start(savePath, const [], mode: ProcessStartMode.detached);
      } else {
        await Process.start(
          'explorer.exe',
          ['/select,', savePath],
          mode: ProcessStartMode.detached,
        );
      }
    } else if (Platform.isMacOS) {
      await Process.start('open', [savePath], mode: ProcessStartMode.detached);
    } else if (Platform.isLinux) {
      await Process.start(
        'xdg-open',
        [savePath],
        mode: ProcessStartMode.detached,
      );
    } else if (Platform.isIOS) {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(savePath)],
          sharePositionOrigin: await ShareUtils.sharePositionOrigin,
        ),
      );
    }
  }

  static Future<void> _downloadAndInstall({
    required String rawUrl,
    required String mirrorPrefix,
    required String fileName,
    String? expectedSha256,
  }) async {
    final savePath = await _resolveSavePath(fileName);
    final file = File(savePath);
    if (file.existsSync()) {
      await file.delete();
    }

    final cancelToken = CancelToken();
    final progress = ValueNotifier<({int received, int total, String stage})>((
      received: 0,
      total: -1,
      stage: mirrorPrefix.isEmpty ? '正在直连下载...' : '正在通过加速源下载...',
    ));

    SmartDialog.show(
      backType: SmartBackType.block,
      clickMaskDismiss: false,
      builder: (_) => AlertDialog(
        title: const Text('下载更新'),
        content: ValueListenableBuilder(
          valueListenable: progress,
          builder: (_, p, _) {
            final hasTotal = p.total > 0;
            final ratio =
                hasTotal ? (p.received / p.total).clamp(0.0, 1.0) : null;
            final recMiB = (p.received / 0x100000).toStringAsFixed(1);
            final totMiB =
                hasTotal ? (p.total / 0x100000).toStringAsFixed(1) : '?';
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.stage),
                const SizedBox(height: 12),
                LinearProgressIndicator(value: ratio),
                const SizedBox(height: 8),
                Text(
                  hasTotal
                      ? '$recMiB / $totMiB MiB (${(ratio! * 100).round()}%)'
                      : '$recMiB MiB',
                ),
              ],
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () {
              cancelToken.cancel();
              SmartDialog.dismiss();
            },
            child: const Text('取消'),
          ),
        ],
      ),
    );

    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(minutes: 10),
        headers: {'user-agent': BrowserUa.mob},
      ),
    );

    Future<void> fetchAndVerify(String url) async {
      await dio.download(
        url,
        savePath,
        cancelToken: cancelToken,
        onReceiveProgress: (r, t) {
          progress.value = (
            received: r,
            total: t,
            stage: progress.value.stage,
          );
        },
      );
      if (expectedSha256 != null) {
        progress.value = (
          received: progress.value.received,
          total: -1,
          stage: '正在校验 SHA-256...',
        );
        final actual = await _computeFileSha256(savePath);
        if (actual != expectedSha256) {
          if (file.existsSync()) await file.delete();
          throw StateError('SHA-256 mismatch');
        }
        final cache = GStorage.localCache;
        cache.put(
          LocalCacheKey.launchSlot,
          (cache.get(LocalCacheKey.launchSlot, defaultValue: 1) as int) &
              ~65536,
        );
      }
    }

    try {
      if (mirrorPrefix.isNotEmpty) {
        try {
          await fetchAndVerify('$mirrorPrefix$rawUrl');
        } catch (e) {
          if (cancelToken.isCancelled) rethrow;
          progress.value = (
            received: 0,
            total: -1,
            stage: e is StateError
                ? '加速源校验未通过，自动回退直连 GitHub...'
                : '加速源失败，自动回退直连 GitHub...',
          );
          await fetchAndVerify(rawUrl);
        }
      } else {
        await fetchAndVerify(rawUrl);
      }

      SmartDialog.dismiss();
    } catch (e) {
      SmartDialog.dismiss();
      if (!cancelToken.isCancelled) {
        if (e is StateError) {
          SmartDialog.showToast('安装包 SHA-256 校验失败，已中止安装');
        } else {
          SmartDialog.showToast('应用内下载失败，已改用浏览器打开');
          PageUtils.launchURL(rawUrl);
        }
      }
      return;
    } finally {
      dio.close();
      progress.dispose();
    }

    try {
      await _openDownloadedFile(savePath);
    } catch (e) {
      SmartDialog.showToast('拉起安装失败：$e');
    }
  }
}