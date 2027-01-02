package org.BroTech.gege.pilibro

import android.annotation.TargetApi
import android.app.UiModeManager
import android.content.Context
import android.content.ComponentName
import android.content.BroadcastReceiver
import android.content.ClipData
import android.content.Intent
import android.content.IntentFilter
import androidx.core.content.FileProvider
import java.io.File
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.BitmapFactory
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.telephony.SubscriptionManager
import android.telephony.TelephonyManager
import android.os.Bundle
import android.view.WindowManager.LayoutParams
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.android.TransparencyMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

class MainActivity : AudioServiceActivity() {
    private var defaultDataSubReceiver: BroadcastReceiver? = null
    private var lastDefaultDataSubId = -1
    private var localNetworkResult: MethodChannel.Result? = null

    companion object {
        private const val LOCAL_NETWORK = "android.permission.ACCESS_LOCAL_NETWORK"
        private const val LOCAL_NETWORK_REQUEST = 17371
        // Class.getPackageName() is missing on older Android: calling it
        // there throws NoSuchMethodError, so take the prefix of the class name.
        private val CLASS_PACKAGE = MainActivity::class.java.name.substringBeforeLast('.')
    }

    // 开了直通到底，Flutter 画面要透明才露得出下面的视频层
    override fun getTransparencyMode(): TransparencyMode =
        if (NativeVideoHost.enabled(this)) TransparencyMode.transparent else super.getTransparencyMode()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        NativeVideoHost(this, flutterEngine.dartExecutor.binaryMessenger)
        // Android 17 (API 37) blocks local-network traffic until ACCESS_LOCAL_NETWORK
        // is granted; it is asked for only when the router page opens.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pilibro/local_network")
            .setMethodCallHandler { _, result ->
                if (Build.VERSION.SDK_INT < 37 ||
                    checkSelfPermission(LOCAL_NETWORK) == PackageManager.PERMISSION_GRANTED
                ) {
                    result.success(true)
                } else {
                    localNetworkResult?.success(false)
                    localNetworkResult = result
                    requestPermissions(arrayOf(LOCAL_NETWORK), LOCAL_NETWORK_REQUEST)
                }
            }


        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "pilibro/default_data_sub")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    stopDefaultDataSub()
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
                    lastDefaultDataSubId = SubscriptionManager.getDefaultDataSubscriptionId()
                    defaultDataSubReceiver = object : BroadcastReceiver() {
                        @android.annotation.SuppressLint("NewApi")
                        override fun onReceive(context: Context, intent: Intent) {
                            if (isInitialStickyBroadcast) return
                            val subId = SubscriptionManager.getDefaultDataSubscriptionId()
                            if (subId == SubscriptionManager.INVALID_SUBSCRIPTION_ID || subId == lastDefaultDataSubId) return
                            lastDefaultDataSubId = subId
                            events.success(subId)
                        }
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        registerReceiver(
                            defaultDataSubReceiver,
                            IntentFilter("android.intent.action.ACTION_DEFAULT_DATA_SUBSCRIPTION_CHANGED"),
                            Context.RECEIVER_EXPORTED,
                        )
                    } else {
                        @Suppress("UnspecifiedRegisterReceiverFlag")
                        registerReceiver(
                            defaultDataSubReceiver,
                            IntentFilter("android.intent.action.ACTION_DEFAULT_DATA_SUBSCRIPTION_CHANGED"),
                        )
                    }
                }

                override fun onCancel(arguments: Any?) = stopDefaultDataSub()
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pilibro/desktop_icon")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getCurrentBuiltInIcon" -> {
                        val fileNames = call.argument<List<String>>("fileNames") ?: emptyList()
                        result.success(currentBuiltInLauncherIcon(fileNames))
                    }
                    "setBuiltInIcon" -> {
                        val fileName = call.argument<String>("fileName")
                        result.success(setBuiltInLauncherIcon(fileName))
                    }
                    "setCustomDesktopIcon" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        if (bytes == null) {
                            result.error("INVALID_ICON", "Missing icon bytes", null)
                            return@setMethodCallHandler
                        }
                        Thread {
                            try {
                                val status = setCustomDesktopIcon(bytes)
                                runOnUiThread { result.success(status) }
                            } catch (e: Throwable) {
                                runOnUiThread {
                                    result.error(
                                        "ICON_ERROR",
                                        e.message ?: e.javaClass.simpleName,
                                        null,
                                    )
                                }
                            }
                        }.start()
                    }
                    else -> result.notImplemented()
                }
            }

        PlaybackBridge(applicationContext, flutterEngine.dartExecutor.binaryMessenger)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pilibro/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "firstRunHints" -> result.success(firstRunDeviceHints())
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrEmpty()) {
                            result.error("INVALID_PATH", "Missing APK path", null)
                            return@setMethodCallHandler
                        }
                        try {
                            installApk(path)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("INSTALLER_ERROR", e.message, null)
                        }
                    }
                    "openExternalApp" -> {
                        val pkg = call.argument<String>("package")
                        val url = call.argument<String>("url")
                        if (pkg.isNullOrEmpty() || url.isNullOrEmpty()) {
                            result.success(false)
                        } else {
                            try {
                                startActivity(
                                    Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                                        setPackage(pkg)
                                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                    },
                                )
                                result.success(true)
                            } catch (_: Throwable) {
                                result.success(false)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Suppress("DEPRECATION")
    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != LOCAL_NETWORK_REQUEST) return
        localNetworkResult?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        localNetworkResult = null
    }

    private fun stopDefaultDataSub() {
        defaultDataSubReceiver?.let { unregisterReceiver(it) }
        defaultDataSubReceiver = null
    }

    @Suppress("DEPRECATION")
    private fun firstRunDeviceHints(): Map<String, Boolean> {
        val pm = packageManager
        val hasTelephony = pm.hasSystemFeature(PackageManager.FEATURE_TELEPHONY)
        val telephonyManager =
            getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
        val voiceCapable = hasTelephony && telephonyManager?.let {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM) {
                it.isDeviceVoiceCapable
            } else {
                it.isVoiceCapable
            }
        } == true
        val telephonyCalling =
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                pm.hasSystemFeature(PackageManager.FEATURE_TELEPHONY_CALLING)
        val televisionUiMode =
            (getSystemService(Context.UI_MODE_SERVICE) as UiModeManager)
                .currentModeType == Configuration.UI_MODE_TYPE_TELEVISION

        return mapOf(
            "leanback" to pm.hasSystemFeature(PackageManager.FEATURE_LEANBACK),
            "televisionUiMode" to televisionUiMode,
            "touchscreen" to pm.hasSystemFeature(PackageManager.FEATURE_TOUCHSCREEN),
            "hingeAngle" to (
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
                    pm.hasSystemFeature(PackageManager.FEATURE_SENSOR_HINGE_ANGLE)
                ),
            "telephony" to hasTelephony,
            "telephonyCalling" to telephonyCalling,
            "voiceCapable" to voiceCapable,
        )
    }


    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (AndroidHelper.isFoldable) {
            AndroidHelper.ToDart.onConfigurationChanged?.run()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            window.attributes.layoutInDisplayCutoutMode =
                LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
    }

    override fun onDestroy() {
        stopDefaultDataSub()
        if (isFinishing) {
            stopService(Intent(this, com.ryanheise.audioservice.AudioService::class.java))
        }
        super.onDestroy()
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        AndroidHelper.ToDart.onUserLeaveHint?.run()
    }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration?) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        AndroidHelper.isPipMode = isInPictureInPictureMode
    }

    // The entry name is derived from the file name: a released launcher_*
    // file must never be deleted or renamed, or users who chose it lose
    // their launcher entry on update. Replacing its content is safe.
    private fun desktopIconComponent(fileName: String): ComponentName {
        val digest = MessageDigest.getInstance("SHA-256")
            .digest(fileName.toByteArray(Charsets.UTF_8))
        val id = digest.take(12).joinToString("") {
            "%02x".format(it.toInt() and 0xff)
        }
        return ComponentName(packageName, "$CLASS_PACKAGE.DesktopIcon_$id")
    }

    private val defaultComponent
        get() = ComponentName(packageName, "$CLASS_PACKAGE.DesktopIconDefault")

    @Suppress("DEPRECATION")
    private fun desktopIconComponents(): List<ComponentName> {
        val launcherIntent = Intent(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_LAUNCHER)
            .setPackage(packageName)
        val classPrefix = "$CLASS_PACKAGE.DesktopIcon_"
        return packageManager
            .queryIntentActivities(
                launcherIntent,
                PackageManager.MATCH_DISABLED_COMPONENTS,
            )
            .mapNotNull { info ->
                val name = info.activityInfo?.name ?: return@mapNotNull null
                if (name.startsWith(classPrefix)) {
                    ComponentName(packageName, name)
                } else {
                    null
                }
            }
            .distinct()
    }

    private fun currentBuiltInLauncherIcon(fileNames: List<String>): String? {
        if (
            packageManager.getComponentEnabledSetting(defaultComponent) !=
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        ) {
            return null
        }

        val namesByComponent = fileNames.associateBy {
            desktopIconComponent(it).className
        }
        val launcherIntent = Intent(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_LAUNCHER)
            .setPackage(packageName)
        @Suppress("DEPRECATION")
        val activities = packageManager.queryIntentActivities(
            launcherIntent,
            PackageManager.MATCH_DISABLED_COMPONENTS,
        )
        return activities.firstOrNull { info ->
            val name = info.activityInfo?.name ?: return@firstOrNull false
            if (name !in namesByComponent) return@firstOrNull false
            packageManager.getComponentEnabledSetting(
                ComponentName(packageName, name),
            ) == PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        }?.activityInfo?.name?.let(namesByComponent::get)
    }

    private fun setBuiltInLauncherIcon(fileName: String?): Boolean {
        val aliases = desktopIconComponents()
        val target = fileName?.let(::desktopIconComponent)
        if (target != null && target !in aliases) {
            return false
        }

        // Android 13 adds the batch API and its ComponentEnabledSetting type.
        // Do not even construct that type on older Android releases.
        val enabled = target ?: defaultComponent
        val others = (aliases + defaultComponent).filter { it != enabled }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Android13IconApi.apply(packageManager, enabled, others)
        } else {
            // Older Android applies each change separately: enable the new
            // launcher first, then disable the old entries so none disappear
            // in between.
            packageManager.setComponentEnabledSetting(
                enabled,
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                PackageManager.DONT_KILL_APP,
            )
            others.forEach {
                packageManager.setComponentEnabledSetting(
                    it,
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                    PackageManager.DONT_KILL_APP,
                )
            }
        }
        return true
    }

    private fun installApk(path: String) {
        val apkFile = File(path)
        val uri = FileProvider.getUriForFile(this, "$packageName.installer", apkFile)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            clipData = ClipData.newUri(contentResolver, "APK", uri)
        }
        startActivity(intent)
    }

    private fun setCustomDesktopIcon(bytes: ByteArray): Int {
        val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
            ?: return 0
        val shortcutIntent = Intent(this, MainActivity::class.java).apply {
            action = Intent.ACTION_MAIN
        }

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            @Suppress("DEPRECATION")
            sendBroadcast(Intent("com.android.launcher.action.INSTALL_SHORTCUT").apply {
                putExtra(Intent.EXTRA_SHORTCUT_NAME, "PiliBro·哥哥")
                putExtra(Intent.EXTRA_SHORTCUT_ICON, bitmap)
                putExtra(Intent.EXTRA_SHORTCUT_INTENT, shortcutIntent)
            })
            return 1
        }

        val manager = getSystemService(ShortcutManager::class.java) ?: return 0
        if (!manager.isRequestPinShortcutSupported) return 0

        val shortcut = ShortcutInfo.Builder(this, "custom_desktop_icon")
            .setShortLabel("PiliBro·哥哥")
            .setIcon(Icon.createWithAdaptiveBitmap(bitmap))
            .setIntent(shortcutIntent)
            .build()

        val pinned = manager.pinnedShortcuts.any {
            it.id == "custom_desktop_icon"
        }
        return if (pinned) {
            if (manager.updateShortcuts(listOf(shortcut))) 2 else 0
        } else if (manager.requestPinShortcut(shortcut, null)) {
            1
        } else {
            0
        }
    }
}


// Keep Android 13-only types out of MainActivity's class verification path.
// The implementation stays in this source file and is called only by the
// SDK >= 33 branch above.
@TargetApi(33)
private object Android13IconApi {
    fun apply(
        packageManager: PackageManager,
        enabled: ComponentName,
        disabled: List<ComponentName>,
    ) {
        packageManager.setComponentEnabledSettings(
            (listOf(enabled) + disabled).map { component ->
                PackageManager.ComponentEnabledSetting(
                    component,
                    if (component == enabled) {
                        PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                    } else {
                        PackageManager.COMPONENT_ENABLED_STATE_DISABLED
                    },
                    PackageManager.DONT_KILL_APP,
                )
            },
        )
    }
}