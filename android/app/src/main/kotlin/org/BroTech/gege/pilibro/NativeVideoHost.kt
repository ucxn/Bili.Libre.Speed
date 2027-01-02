package org.BroTech.gege.pilibro

import android.app.Activity
import android.content.Context
import android.os.Build
import android.view.Surface
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.widget.FrameLayout
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** 视频 SurfaceView 垫在透明的 Flutter 画面下面：解码器直写，系统图层直接上屏。 */
class NativeVideoHost(private val activity: Activity, messenger: BinaryMessenger) :
    SurfaceHolder.Callback {
    private val channel = MethodChannel(messenger, "org.brotech.pilibro/win_video_host")
    private var view: SurfaceView? = null
    private var ref = 0L
    private var fps = 0f
    private var hidden = false

    private val helper by lazy {
        Class.forName("com.alexmercerind.mediakitandroidhelper.MediaKitAndroidHelper")
    }
    private val newRef by lazy {
        helper.getDeclaredMethod("newGlobalObjectRef", Any::class.java).apply { isAccessible = true }
    }
    private val deleteRef by lazy {
        helper.getDeclaredMethod("deleteGlobalObjectRef", java.lang.Long.TYPE).apply { isAccessible = true }
    }

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setRect" -> {
                    val (x, y, w, h, flip) = call.arguments as List<Int>
                    place(x, y, w, h)
                    view?.scaleX = if (flip and 1 != 0) -1f else 1f
                    view?.scaleY = if (flip and 2 != 0) -1f else 1f
                    if (hidden) {
                        hidden = false
                        if (fps > 0f) applyFrameRate(fps)
                    }
                }
                // 挪出屏幕而不是设为不可见，Surface 不销毁，解码器不用重开；但清掉帧率投票避免拽着 LTPO 刷新率
                "hide" -> view?.let {
                    place(-it.width - 10000, 0, it.width, it.height)
                    if (!hidden) {
                        hidden = true
                        if (fps > 0f) applyFrameRate(0f)
                    }
                }
                "attach" -> attach()
                "frameRate" -> {
                    fps = (call.arguments as Double).toFloat()
                    if (!hidden && fps > 0f) applyFrameRate(fps)
                }
                "detach" -> detach()
                "enable" -> prefs(activity).edit().putBoolean(KEY, call.arguments as Boolean).apply()
            }
            result.success(null)
        }
    }

    private fun attach() {
        detach()
        view = SurfaceView(activity).also {
            it.holder.addCallback(this)
            activity.addContentView(it, FrameLayout.LayoutParams(1, 1))
        }
    }

    private fun detach() {
        view?.let { (it.parent as FrameLayout).removeView(it) }
        view = null
        fps = 0f
        hidden = false
    }

    // 告诉系统这一层的帧率，LTPO 屏幕跟着降下来；传 0f 清空投票，Surface 销毁后自动失效
    private fun applyFrameRate(rate: Float) {
        val surface = view?.holder?.surface ?: return
        if (!surface.isValid) return
        val compat = if (rate > 0f) {
            Surface.FRAME_RATE_COMPATIBILITY_FIXED_SOURCE
        } else {
            Surface.FRAME_RATE_COMPATIBILITY_DEFAULT
        }
        if (Build.VERSION.SDK_INT >= 31) {
            surface.setFrameRate(rate, compat, Surface.CHANGE_FRAME_RATE_ALWAYS)
        } else if (Build.VERSION.SDK_INT >= 30) {
            surface.setFrameRate(rate, compat)
        }
    }

    private fun place(x: Int, y: Int, w: Int, h: Int) {
        view?.layoutParams = FrameLayout.LayoutParams(w, h).apply {
            leftMargin = x
            topMargin = y
        }
    }

    override fun surfaceCreated(holder: SurfaceHolder) {
        ref = newRef.invoke(null, holder.surface) as Long
        channel.invokeMethod("surface", ref)
        if (!hidden && fps > 0f) applyFrameRate(fps)
    }

    override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {}

    override fun surfaceDestroyed(holder: SurfaceHolder) {
        channel.invokeMethod("surface", 0L)
        val old = ref
        // mpv 异步解绑，引用晚一点再放
        android.os.Handler(activity.mainLooper).postDelayed({ deleteRef.invoke(null, old) }, 5000)
    }

    companion object {
        private const val KEY = "on"

        private fun prefs(context: Context) =
            context.getSharedPreferences("native_video", Context.MODE_PRIVATE)

        fun enabled(context: Context) = prefs(context).getBoolean(KEY, false)
    }
}