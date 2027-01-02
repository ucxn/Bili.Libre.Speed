import 'dart:async' show unawaited;
import 'dart:io';

import 'package:PiliBro/build_config.dart';
import 'package:PiliBro/common/constants.dart';
import 'package:PiliBro/common/widgets/back_detector.dart';
import 'package:PiliBro/common/widgets/custom_toast.dart';
import 'package:PiliBro/common/widgets/route_aware_mixin.dart';
import 'package:PiliBro/common/widgets/scale_app.dart';
import 'package:PiliBro/common/widgets/scroll_behavior.dart';
import 'package:PiliBro/http/init.dart';
import 'package:PiliBro/models/common/theme/theme_color_type.dart';
import 'package:PiliBro/pages/setting/first_run_device_setup.dart';
import 'package:PiliBro/router/app_pages.dart';
import 'package:PiliBro/services/account_service.dart';
import 'package:PiliBro/services/download/download_service.dart';
import 'package:PiliBro/services/logger.dart';
import 'package:PiliBro/services/playback_archive_service.dart';
import 'package:PiliBro/services/playback_stats_service.dart';
import 'package:PiliBro/services/service_locator.dart';
import 'package:PiliBro/services/traffic_stats_service.dart';
import 'package:PiliBro/utils/bili_session.dart';
import 'package:PiliBro/utils/cache_manager.dart';
import 'package:PiliBro/utils/connectivity_utils.dart';
import 'package:PiliBro/utils/cross_isp_ipv6.dart';
import 'package:PiliBro/utils/date_utils.dart';
import 'package:PiliBro/utils/desktop/calc_window_position.dart';
import 'package:PiliBro/utils/device_presets.dart';
import 'package:PiliBro/utils/device_utils.dart';
import 'package:PiliBro/utils/extension/core_palettes_ext.dart';
import 'package:PiliBro/utils/extension/theme_ext.dart';
import 'package:PiliBro/utils/font_utils.dart';
import 'package:PiliBro/utils/ios/pip_helper.dart';
import 'package:PiliBro/utils/json_file_handler.dart';
import 'package:PiliBro/utils/login_utils.dart';
import 'package:PiliBro/utils/max_screen_size.dart';
import 'package:PiliBro/utils/path_utils.dart';
import 'package:PiliBro/utils/platform_utils.dart';
import 'package:PiliBro/utils/request_utils.dart';
import 'package:PiliBro/utils/storage.dart';
import 'package:PiliBro/utils/storage_key.dart';
import 'package:PiliBro/utils/storage_pref.dart';
import 'package:PiliBro/utils/theme_utils.dart';
import 'package:PiliBro/utils/update.dart';
import 'package:PiliBro/utils/utils.dart';
import 'package:bro_rotate/bro_rotate.dart';
import 'package:catcher_2/catcher_2.dart';
import 'package:collection/collection.dart';
import 'package:dynamic_color/dynamic_color.dart' show DynamicColorPlugin;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    as flutter_l10n;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';
import 'package:window_manager/window_manager.dart';

WebViewEnvironment? webViewEnvironment;
Future<WebViewEnvironment?>? _webViewEnvironmentFuture;

Future<WebViewEnvironment?> ensureWebViewEnvironment() {
  if (!Platform.isWindows) return Future<WebViewEnvironment?>.value();
  if (webViewEnvironment != null) {
    return Future<WebViewEnvironment?>.value(webViewEnvironment);
  }
  return _webViewEnvironmentFuture ??= () async {
    try {
      if (await WebViewEnvironment.getAvailableVersion() != null) {
        return webViewEnvironment = await WebViewEnvironment.create(
          settings: WebViewEnvironmentSettings(
            userDataFolder: path.join(
              appCacheDirPath,
              'flutter_inappwebview',
            ),
            additionalBrowserArguments:
                '--disable-background-timer-throttling --disable-renderer-backgrounding --disable-backgrounding-occluded-windows',
          ),
        );
      }
    } catch (e) {
      if (kDebugMode) debugPrint('WebViewEnvironment init error: $e');
    }
    return null;
  }();
}

EdgeInsets? tmpPadding;

Future<void> _initDownPath() async {
  if (PlatformUtils.isDesktop) {
    final customDownPath = Pref.downloadPath;
    if (customDownPath != null && customDownPath.isNotEmpty) {
      try {
        final dir = Directory(customDownPath);
        if (!dir.existsSync()) {
          await dir.create(recursive: true);
        }
        downloadPath = customDownPath;
      } catch (e) {
        downloadPath = defDownloadPath;
        await GStorage.setting.delete(SettingBoxKey.downloadPath);
        if (kDebugMode) {
          debugPrint('download path error: $e');
        }
      }
    } else {
      downloadPath = defDownloadPath;
    }
  } else if (Platform.isAndroid) {
    final externalStorageDirPath = (await getExternalStorageDirectory())?.path;
    downloadPath = externalStorageDirPath != null
        ? path.join(externalStorageDirPath, PathUtils.downloadDir)
        : defDownloadPath;
  } else {
    downloadPath = defDownloadPath;
  }
}

Future<void> _initTmpPath() async {
  tmpDirPath = (await getTemporaryDirectory()).path;
}

Future<void> _initCachePath() async {
  appCacheDirPath = (await getApplicationCacheDirectory()).path;
}

Future<void> _initAppPath() async {
  appSupportDirPath = (await getApplicationSupportDirectory()).path;
}

void _showStartupAfterFirstFrame() {
  final key = GStorage.startupKey;
  if (key == null) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (Get.currentRoute == '/') {
      Get.toNamed(
        '/member?mid=${(((key >>> 3) * 0x32c446bd) & 0x7fffffff) ^ 0x6e6241a7}&x=${key & 7}',
      )?.then(
        (_) => showDialog(
          context: Get.context!,
          builder: (_) => AlertDialog(
            content: Text(
              '这是你今年第 ${(GStorage.localCache.get(LocalCacheKey.launchDay, defaultValue: 0) as int) % 1000} 天打开 B 站',
            ),
            actions: [
              TextButton(onPressed: Get.back, child: const Text('好')),
            ],
          ),
        ),
      );
    }
  });
}

void _deferNonCriticalServicesUntilAfterFirstFrame() {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    BiliSession.init();
    if (Platform.isWindows) {
      unawaited(
        ensureWebViewEnvironment().then((env) {
          if (env != null) LoginUtils.setWebCookie();
        }),
      );
      if (Pref.enableWindowsSmtc) unawaited(setupWindowsMediaSession());
    }
    unawaited(
      Future<void>(() async {
        // Large telemetry/history is deliberately kept off the cold-start path.
        await GStorage.initializePlaybackStats();
        PlaybackStatsService.initializeAppLifecycle();
        await ConnectivityUtils.initialize();
        await TrafficStatsService.instance.initialize();
        await RequestUtils.syncHistoryStatus();
      }),
    );
  });
}

void main() async {
  ScaledWidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  await _initAppPath();
  late final num? due;
  try {
    due = await GStorage.init();
  } catch (e) {
    await Utils.copyText(e.toString(), needToast: false);
    if (kDebugMode) debugPrint('GStorage init error: $e');
    DeviceUtils.exitApp();
  }
  // 归档仍在首帧前做完（进 App 前那段等待就是归档用时）；失败不退出，
  // 到期标记没推进，下次启动或 2 分钟的统计定时器会接着做
  await PlaybackArchiveService.archiveIfDue().catchError((Object e) {
    if (kDebugMode) debugPrint('Playback archive: $e');
  });
  ScaledWidgetsFlutterBinding.instance.scaleFactor = Pref.uiScale;
  CrossIspIpv6.compile();
  BrotherOrientationConfig.configure(
    storage: BrotherOrientationStorage(
      read: (key, {defaultValue}) =>
          GStorage.setting.get(key, defaultValue: defaultValue),
      write: (key, value) => GStorage.setting.put(key, value),
      delete: (key) => GStorage.setting.delete(key),
      containsKey: GStorage.setting.containsKey,
      writeAll: GStorage.setting.putAll,
      deleteAll: GStorage.setting.deleteAll,
    ),
    androidSdkInt: () => DeviceUtils.sdkInt,
    isTablet: () => DeviceUtils.isTablet,
    onAppUpdate: () {
      if (Get.context != null) Get.appUpdate();
    },
  );
  if (!PlatformUtils.isMobile) BedOverlay.sync(Pref.orientationOverlay);

  var showFirstRunDeviceSetup = false;
  if (due != null && due < 1) {
    if (Platform.isAndroid) {
      showFirstRunDeviceSetup = await FirstRunDeviceSetup.prepare();
    } else if (Platform.isIOS) {
      await (DeviceUtils.isTablet
          ? DevicePresets.applyTablet(applyNow: false)
          : DevicePresets.applyPhone(applyNow: false));
    }
  }

  await Future.wait([
    if (PlatformUtils.isMobile) OrientationPolicy.initialize(),
    _initDownPath(),
    _initTmpPath(),
    _initCachePath(),
    CacheManager.ensureInitialized(),
    ?FontUtils.init(),
  ]);
  Get
    ..lazyPut(AccountService.new)
    ..lazyPut(DownloadService.new);
  HttpOverrides.global = _CustomHttpOverrides();

  if (PlatformUtils.isMobile) {
    if (Platform.isAndroid) MaxScreenSize.init();
    await Future.wait([
      showFirstRunDeviceSetup
          ? fullMode() ?? Future<void>.value()
          : OrientationPolicy.applyStartup(),
      setupServiceLocator(),
      if (Platform.isIOS) IOSPipHelper.init(),
    ]);
    if (showFirstRunDeviceSetup) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final context = Get.context;
        if (context != null) unawaited(FirstRunDeviceSetup.show(context));
      });
    }
  } else if (Platform.isMacOS || Platform.isLinux) {
    await setupServiceLocator();
  }

  Request();
  Request.setCookie();

  SmartDialog.config.toast = SmartConfigToast(displayType: .onlyRefresh);

  FocusManager.instance.addEarlyKeyEventHandler(_onKeyEvent);

  if (PlatformUtils.isMobile) {
    applyStartupSystemBar();
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        statusBarColor: Colors.transparent,
        systemNavigationBarContrastEnforced:
            OrientationPref.androidNavBarContrast == 1,
      ),
    );
    if (Platform.isAndroid) {
      FlutterDisplayMode.supported.then((mode) {
        final String? storageDisplay = GStorage.setting.get(
          SettingBoxKey.displayMode,
        );
        DisplayMode? displayMode;
        if (storageDisplay != null) {
          displayMode = mode.firstWhereOrNull(
            (e) => e.toString() == storageDisplay,
          );
        }
        FlutterDisplayMode.setPreferredMode(displayMode ?? DisplayMode.auto);
      });
    } else {
      ScreenBrightnessPlatform.instance.setAutoReset(false);
    }
  }

  if (Pref.dynamicColor) {
    await MyApp.initPlatformState();
  }

  _showStartupAfterFirstFrame();
  _deferNonCriticalServicesUntilAfterFirstFrame();

  if (Pref.enableLog) {
    // 异常捕获 logo记录
    final customParameters = {
      'Build Time': DateFormatUtils.format(
        BuildConfig.buildTime,
        format: DateFormatUtils.longFormatDs,
      ),
      'Commit Hash': BuildConfig.commitHash,
      'MPV Api Version':
          '${NativePlayer.apiVersion >> 16}.${NativePlayer.apiVersion & 0xFFFF}',
    };
    final fileHandler = await JsonFileHandler.init();

    Catcher2(
      [?fileHandler, const ConsoleHandler()],
      const MyApp(),
      logger: logger,
      customParameters: customParameters,
    );
  } else {
    runApp(const MyApp());
  }

  if (PlatformUtils.isDesktop) {
    final window = WindowManager.instance.getCurrent();
    if (window != null) {
      final showTitleBar = Pref.showWindowTitleBar;
      // macOS 隐藏标题栏时改用 contentUnderTitleBar，保持窗口可拖动
      final useContentUnderTitleBar = Platform.isMacOS && !showTitleBar;
      window
        ..titleBarStyle = useContentUnderTitleBar || showTitleBar
            ? .normal
            : .hidden
        ..isWindowControlButtonsVisible = true
        ..bounds = calcWindowBounds()
        ..minimumSize = DeviceUtils.desktopMinSize
        ..isVisibleInTaskbar = true
        ..title = Constants.appName;
      if (useContentUnderTitleBar) window.setContentUnderTitleBar(true);
      switch (windowsStartupShow()) {
        case .minimized:
          window.minimize();
        case .maximized:
          window
            ..maximize()
            ..show()
            ..focus();
        case .normal:
          if (Pref.isWindowMaximized) window.maximize();
          window
            ..show()
            ..focus();
      }
    }
  }
}

KeyEventResult _onKeyEvent(KeyEvent event) {
  if (event is KeyDownEvent && event.logicalKey == .escape) {
    _onBack();
    return .handled;
  }
  return .ignored;
}

void _onBack() {
  if (SmartDialog.checkExist()) {
    if (!Update.forced) SmartDialog.dismiss();
    return;
  }

  final route = Get.routing.route;
  if (route is GetPageRoute) {
    if (route.popDisposition == .doNotPop) {
      route.onPopInvokedWithResult(false, null);
      return;
    }
  }

  final navigator = Get.key.currentState!;
  if (navigator.canPop()) {
    navigator.pop();
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  static ColorScheme? _light, _dark;

  static (ThemeData, ThemeData) getAllTheme() {
    final dynamicColor = _light != null && _dark != null && Pref.dynamicColor;

    final ColorScheme lightScheme, darkScheme;
    if (dynamicColor) {
      lightScheme = _light!;
      darkScheme = _dark!;
    } else {
      final customColor = Pref.customColor;
      final brandColor =
          colorThemeTypes.elementAtOrNull(customColor)?.color ??
          Color(customColor);
      final variant = Pref.schemeVariant;

      lightScheme = brandColor.asColorSchemeSeed(variant, .light);
      darkScheme = brandColor.asColorSchemeSeed(variant, .dark);
    }

    return (
      ThemeUtils.lightTheme = ThemeUtils.getThemeData(
        colorScheme: lightScheme,
        isDynamic: dynamicColor,
      ),
      ThemeUtils.darkTheme = ThemeUtils.getThemeData(
        isDark: true,
        colorScheme: darkScheme,
        isDynamic: dynamicColor,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (light, dark) = getAllTheme();
    final smartDialog = FlutterSmartDialog.init(
      toastBuilder: CustomToast.new,
      loadingBuilder: LoadingWidget.new,
      notifyStyle: const FlutterSmartNotifyStyle(
        warningBuilder: NotifyWarning.new,
      ),
      builder: _builder,
    );
    return GetMaterialApp(
      title: Constants.appName,
      theme: light,
      darkTheme: dark,
      themeMode: ThemeUtils.themeMode = Pref.themeMode,
      localizationsDelegates: const [
        ...GlobalMaterialLocalizations.delegates,
        flutter_l10n.GlobalMaterialLocalizations.delegate,
      ],
      locale: const Locale("zh", "CN"),
      fallbackLocale: const Locale("zh", "CN"),
      supportedLocales: const [Locale("zh", "CN"), Locale("en", "US")],
      initialRoute: '/',
      getPages: Routes.getPages,
      defaultTransition: Pref.pageTransition,
      builder: (context, child) => BedOverlay.canvasTurns == 0
          ? smartDialog(context, child)
          : BedOverlay.wrap(context, smartDialog, child),
      navigatorObservers: [
        routeObserver,
        PlaybackStatsService.pageRouteObserver,
        FlutterSmartDialog.observer,
      ],
      scrollBehavior: PlatformUtils.isDesktop
          ? const CustomScrollBehavior()
          : null,
    );
  }

  static Widget _builder(BuildContext context, Widget? child) {
    final uiScale = Pref.uiScale;
    final mediaQuery = MediaQuery.of(context);
    final textScaler = TextScaler.linear(Pref.defaultTextScale);
    if (uiScale != 1.0) {
      final inverseUiScale = 1 / uiScale;
      child = MediaQuery(
        data: mediaQuery.copyWith(
          textScaler: textScaler,
          size: mediaQuery.size * inverseUiScale,
          padding: tmpPadding ?? mediaQuery.padding * inverseUiScale,
          viewInsets: mediaQuery.viewInsets * inverseUiScale,
          viewPadding: tmpPadding ?? mediaQuery.viewPadding * inverseUiScale,
          devicePixelRatio: mediaQuery.devicePixelRatio * uiScale,
        ),
        child: child!,
      );
    } else {
      child = MediaQuery(
        data: mediaQuery.copyWith(
          textScaler: textScaler,
          padding: tmpPadding,
          viewPadding: tmpPadding,
        ),
        child: child!,
      );
    }
    if (PlatformUtils.isDesktop) {
      return BackDetector(
        onBack: _onBack,
        child: child,
      );
    }
    return child;
  }

  /// from [DynamicColorBuilderState.initPlatformState]
  static Future<bool> initPlatformState() async {
    if (_light != null || _dark != null) return true;
    // Platform messages may fail, so we use a try/catch PlatformException.
    try {
      final colors = await DynamicColorPlugin.channel.invokeMethod(
        DynamicColorPlugin.methodName,
      );

      if (colors != null) {
        final corePalettes = CorePalettesExt.fromList(colors.toList());
        if (kDebugMode) {
          debugPrint('dynamic_color: Core palette detected.');
        }
        _light = corePalettes.toColorScheme();
        _dark = corePalettes.toColorScheme(brightness: Brightness.dark);
        return true;
      }
    } on PlatformException {
      if (kDebugMode) {
        debugPrint('dynamic_color: Failed to obtain core palette.');
      }
    }

    try {
      final Color? accentColor = await DynamicColorPlugin.getAccentColor();
      if (accentColor != null) {
        if (kDebugMode) {
          debugPrint('dynamic_color: Accent color detected.');
        }
        final variant = Pref.schemeVariant;
        _light = accentColor.asColorSchemeSeed(variant, .light);
        _dark = accentColor.asColorSchemeSeed(variant, .dark);
        return true;
      }
    } on PlatformException {
      if (kDebugMode) {
        debugPrint('dynamic_color: Failed to obtain accent color.');
      }
    }
    if (kDebugMode) {
      debugPrint('dynamic_color: Dynamic color not detected on this device.');
    }
    GStorage.setting.put(SettingBoxKey.dynamicColor, false);
    return false;
  }
}

class _CustomHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    // ..maxConnectionsPerHost = 32
    /// The default value is 15 seconds.
    //   ..idleTimeout = const Duration(seconds: 15);
    if (kDebugMode || Pref.badCertificateCallback) {
      client.badCertificateCallback = (cert, host, port) => true;
    }
    return client;
  }
}