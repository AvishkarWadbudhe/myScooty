package com.project.avi.myscooty

import android.content.ComponentName
import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val navigationEvents = "myscooty/navigation/events"
    private val navigationMethods = "myscooty/navigation"
    private val bleEvents = "myscooty/ble_service/events"
    private val bleMethods = "myscooty/ble_service"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        EventChannel(messenger, navigationEvents).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    MapsNavListener.sink = events
                    MapsNavListener.replayLast()
                }

                override fun onCancel(arguments: Any?) {
                    MapsNavListener.sink = null
                }
            }
        )

        MethodChannel(messenger, navigationMethods).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasNotificationAccess" -> result.success(hasNotificationAccess())
                "openNotificationAccessSettings" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                        result.success(null)
                    } catch (error: Exception) {
                        result.error("settings", error.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // The foreground BLE service emits on the same event channel that the
        // main isolate listens to, so the UI keeps updating while it owns the
        // GATT link and the GPS ride.
        EventChannel(messenger, bleEvents).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    VidaBleForegroundService.sink = events
                    VidaBleForegroundService.replay()
                }

                override fun onCancel(arguments: Any?) {
                    VidaBleForegroundService.sink = null
                }
            }
        )

        MethodChannel(messenger, bleMethods).setMethodCallHandler { call, result ->
            @Suppress("UNCHECKED_CAST")
            val args = call.arguments as? Map<Any?, Any?>
            when (call.method) {
                "start" -> result.success(
                    VidaBleForegroundService.start(this, args ?: emptyMap<Any?, Any?>())
                )
                "stop" -> {
                    VidaBleForegroundService.stop()
                    result.success(null)
                }
                "stopRide" -> {
                    VidaBleForegroundService.stopRide()
                    result.success(null)
                }
                "status" -> result.success(VidaBleForegroundService.status())
                "storedData" -> result.success(VidaBleForegroundService.storedData(this))
                "replay" -> {
                    VidaBleForegroundService.replay()
                    result.success(null)
                }
                "write" -> result.success(
                    VidaBleForegroundService.write(
                        args?.get("uuid") as? String ?: "",
                        (args?.get("bytes") as? List<*>)?.map { (it as Number).toByte() }
                            ?.toByteArray() ?: ByteArray(0)
                    )
                )
                "setCues" -> {
                    VidaBleForegroundService.setCues(
                        args ?: emptyMap<Any?, Any?>(),
                    )
                    result.success(null)
                }
                "readInfo" -> {
                    VidaBleForegroundService.readInfo()
                    result.success(null)
                }
                "requestStats" -> {
                    VidaBleForegroundService.requestStats()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun hasNotificationAccess(): Boolean {
        val enabled = Settings.Secure.getString(
            contentResolver,
            "enabled_notification_listeners"
        ) ?: return false
        val component = ComponentName(this, MapsNavListener::class.java)
        return enabled.split(':').any { it.equals(component.flattenToString(), true) }
    }
}
