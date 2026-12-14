package org.BroTech.gege.pilibro

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import io.flutter.plugin.common.EventChannel
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.sin

internal class GravityRotationMonitor(
    private val context: Context,
    private val readOffset: () -> Int,
    private val readRawDisplayRotation: () -> Int,
) {
    private var sink: EventChannel.EventSink? = null
    private var sensorManager: SensorManager? = null
    private var accelSensor: Sensor? = null
    private var gameRotSensor: Sensor? = null
    private var listener: SensorEventListener? = null
    private var rotMatrix: FloatArray? = null

    private var exitFlatSin2 = 0.25f
    private var enterFlatSin2 = 0.1786062f
    private var tanSector = 0.46630766f
    private var flatMode = 1
    private var flatStepRad = 1.134464f
    private var pauseInBackground = true
    private var accelPeriodUs = 200000
    private var gameRotPeriodUs = 200000
    private var minTotalAccel2 = 1f
    private var minYawProj2 = 0.043227273f
    private var confirmDurationNs = 0L
    private var batchLatencyUs = 0

    private var offset = 0
    private var gravityRaw = -1
    private var lastEmitted = -1
    private var pendingRaw = -1
    private var pendingSinceNs = 0L
    private var flat = false
    private var gameRegistered = false
    private var paused = false
    private var faceDown = false
    private var refYaw = Float.NaN

    companion object {
        private const val DEG_TO_RAD = 0.017453292519943295
        private const val HALF_PI_D = 1.5707963267948966
        private const val HALF_PI_F = 1.5707964f
        private const val PI_F = 3.1415927f
        private const val TWO_PI_F = 6.2831855f

        private fun tiltSin2(rad: Double): Float = when {
            rad <= 0.0 -> 0f
            rad > HALF_PI_D -> 2f
            else -> {
                val s = sin(rad)
                (s * s).toFloat()
            }
        }

        private fun wrapPi(rad: Float): Float = when {
            rad > PI_F -> rad - TWO_PI_F
            rad < -PI_F -> rad + TWO_PI_F
            else -> rad
        }
    }

    private fun applyFields(args: List<*>) {
        val exitRad = (args[11] as Number).toDouble() * DEG_TO_RAD
        exitFlatSin2 = tiltSin2(exitRad)
        enterFlatSin2 = tiltSin2(exitRad - (args[0] as Number).toDouble())
        tanSector = (args[1] as Number).toFloat()
        flatMode = (args[2] as Number).toInt()
        flatStepRad = (args[3] as Number).toFloat()
        pauseInBackground = (args[4] as Number).toInt() != 0
        accelPeriodUs = (args[5] as Number).toInt()
        gameRotPeriodUs = (args[6] as Number).toInt()
        minTotalAccel2 = (args[7] as Number).toFloat()
        minYawProj2 = (args[8] as Number).toFloat()
        confirmDurationNs = (args[9] as Number).toLong()
        batchLatencyUs = (args[10] as Number).toInt()
        if (confirmDurationNs <= 0L) pendingRaw = -1
    }

    fun start(args: Any?, events: EventChannel.EventSink) {
        stop()
        val sm = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
        val accel = sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) ?: return
        applyFields(args as List<*>)
        sensorManager = sm
        accelSensor = accel
        sink = events
        offset = readOffset()
        gravityRaw = -1
        lastEmitted = -1
        pendingRaw = -1
        paused = false
        val l = object : SensorEventListener {
            override fun onSensorChanged(event: SensorEvent) = handleEvent(event)
            override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
        }
        listener = l
        sm.registerListener(l, accel, accelPeriodUs, batchLatencyUs)
        if (flatMode == 2) registerGameRot(sm, l)
    }

    fun updateConfig(args: List<*>) {
        val oldAccel = accelPeriodUs
        val oldGame = gameRotPeriodUs
        val oldBatch = batchLatencyUs
        applyFields(args)
        val sm = sensorManager ?: return
        val l = listener ?: return
        if (paused) return
        val accel = accelSensor
        if (accel != null && (accelPeriodUs != oldAccel || batchLatencyUs != oldBatch)) {
            sm.unregisterListener(l, accel)
            sm.registerListener(l, accel, accelPeriodUs, batchLatencyUs)
        }
        val wantGame = flatMode == 2 || (flatMode == 1 && flat)
        if (!wantGame) {
            unregisterGameRot(sm, l)
        } else if (!gameRegistered || gameRotPeriodUs != oldGame || batchLatencyUs != oldBatch) {
            if (gameRegistered) unregisterGameRot(sm, l)
            registerGameRot(sm, l)
        }
    }

    fun onConfigurationChanged() {
        if (sink != null) offset = readOffset()
    }

    fun onActivityStop() {
        if (sink == null || !pauseInBackground || paused) return
        paused = true
        listener?.let { sensorManager?.unregisterListener(it) }
        gameRegistered = false
        flat = false
        refYaw = Float.NaN
        pendingRaw = -1
    }

    fun onActivityStart() {
        if (sink == null || !paused) return
        val sm = sensorManager ?: return
        val l = listener ?: return
        val accel = accelSensor ?: return
        paused = false
        offset = readOffset()
        refYaw = Float.NaN
        pendingRaw = -1
        sm.registerListener(l, accel, accelPeriodUs, batchLatencyUs)
        if (flatMode == 2) registerGameRot(sm, l)
    }

    fun stop() {
        listener?.let { sensorManager?.unregisterListener(it) }
        listener = null
        sensorManager = null
        accelSensor = null
        sink = null
        flat = false
        gameRegistered = false
        paused = false
        refYaw = Float.NaN
        pendingRaw = -1
    }

    private fun registerGameRot(sm: SensorManager, l: SensorEventListener) {
        val game = gameRotSensor
            ?: sm.getDefaultSensor(Sensor.TYPE_GAME_ROTATION_VECTOR).also { gameRotSensor = it }
            ?: return
        gameRegistered = sm.registerListener(l, game, gameRotPeriodUs, batchLatencyUs)
    }

    private fun unregisterGameRot(sm: SensorManager, l: SensorEventListener) {
        if (!gameRegistered) return
        gameRotSensor?.let { sm.unregisterListener(l, it) }
        gameRegistered = false
        refYaw = Float.NaN
    }

    private fun submitRaw(raw: Int, timestampNs: Long): Boolean {
        if (raw == gravityRaw) {
            pendingRaw = -1
            return false
        }
        if (confirmDurationNs > 0L) {
            if (raw != pendingRaw) {
                pendingRaw = raw
                pendingSinceNs = timestampNs
                return false
            }
            if (timestampNs - pendingSinceNs < confirmDurationNs) return false
            pendingRaw = -1
        }
        gravityRaw = raw
        val normalized = (raw + offset) and 3
        if (normalized != lastEmitted) {
            lastEmitted = normalized
            sink?.success(normalized)
        }
        return true
    }

    private fun handleEvent(event: SensorEvent) {
        val v = event.values
        if (event.sensor.type == Sensor.TYPE_ACCELEROMETER) {
            val x = v[0]
            val y = v[1]
            val z = v[2]
            val xy2 = x * x + y * y
            val total2 = xy2 + z * z
            if (total2 < minTotalAccel2) return
            if (flat) {
                if (xy2 < total2 * exitFlatSin2) return
                flat = false
                refYaw = Float.NaN
                pendingRaw = -1
                if (flatMode == 1) {
                    val sm = sensorManager
                    val l = listener
                    if (sm != null && l != null) unregisterGameRot(sm, l)
                }
            } else if (xy2 < total2 * enterFlatSin2) {
                flat = true
                refYaw = Float.NaN
                pendingRaw = -1
                if (gravityRaw < 0) gravityRaw = readRawDisplayRotation()
                if (flatMode == 1) {
                    val sm = sensorManager
                    val l = listener
                    if (sm != null && l != null) registerGameRot(sm, l)
                }
                return
            }
            val ax = abs(x)
            val ay = abs(y)
            val raw = when {
                ax < ay * tanSector -> if (y > 0f) 0 else 2
                ay < ax * tanSector -> if (x > 0f) 1 else 3
                else -> {
                    pendingRaw = -1
                    return
                }
            }
            submitRaw(raw, event.timestamp)
            return
        }
        if (!flat || flatStepRad <= 0f) return
        val r = rotMatrix ?: FloatArray(9).also { rotMatrix = it }
        SensorManager.getRotationMatrixFromVector(r, v)
        if (r[1] * r[1] + r[4] * r[4] < minYawProj2) return
        val yaw = atan2(r[1], r[4])
        val down = r[8] < 0f
        if (refYaw.isNaN() || down != faceDown) {
            refYaw = yaw
            faceDown = down
            pendingRaw = -1
            return
        }
        var delta = wrapPi(if (down) yaw - refYaw else refYaw - yaw)
        var raw = gravityRaw
        var nextRef = refYaw
        while (delta >= flatStepRad) {
            raw = (raw + 1) and 3
            delta -= HALF_PI_F
            nextRef += if (down) HALF_PI_F else -HALF_PI_F
        }
        while (delta <= -flatStepRad) {
            raw = (raw - 1) and 3
            delta += HALF_PI_F
            nextRef += if (down) -HALF_PI_F else HALF_PI_F
        }
        if (submitRaw(raw, event.timestamp)) {
            refYaw = wrapPi(nextRef)
        }
    }
}