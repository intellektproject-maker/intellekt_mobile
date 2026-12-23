package com.example.intellekt_mobile

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel

/**
 * Sends the phone's tilt (gravity x/y, about -1..1) to Flutter for the
 * parallax backgrounds. The sensor only runs while a screen is listening,
 * needs no permission, and sends nothing on a phone without the sensor.
 */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "intellekt/tilt")
            .setStreamHandler(object : EventChannel.StreamHandler, SensorEventListener {
                private var manager: SensorManager? = null
                private var sink: EventChannel.EventSink? = null
                private var last = 0L

                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    sink = events
                    val sm = getSystemService(Context.SENSOR_SERVICE) as? SensorManager
                    val sensor = sm?.getDefaultSensor(Sensor.TYPE_GRAVITY)
                        ?: sm?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
                    if (sm == null || sensor == null) {
                        events?.endOfStream()
                        return
                    }
                    manager = sm
                    sm.registerListener(this, sensor, SensorManager.SENSOR_DELAY_GAME)
                }

                override fun onCancel(arguments: Any?) {
                    manager?.unregisterListener(this)
                    manager = null
                    sink = null
                }

                override fun onSensorChanged(event: SensorEvent) {
                    val now = System.nanoTime()
                    if (now - last < 33_000_000L) return // about 30 updates a second
                    last = now
                    val g = SensorManager.GRAVITY_EARTH
                    sink?.success(doubleArrayOf((event.values[0] / g).toDouble(), (event.values[1] / g).toDouble()))
                }

                override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
            })
    }
}
