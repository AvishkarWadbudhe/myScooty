package com.project.avi.myscooty

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.EventChannel
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * Owns the GATT link to one Vida TCU and the phone's GPS while the scooter is
 * connected. Rides and the parked spot are written to the same preferences the
 * Flutter UI reads, so a 60 km ride is kept with the screen off or the app in
 * the background.
 *
 * Lifecycle: started when a scooter connects. On a lost link it retries once;
 * if that attempt also fails it stops itself. There is no infinite reconnect
 * loop and no service left running with no scooter attached.
 */
class VidaBleForegroundService : Service(), LocationListener {

    companion object {
        private const val PREFS = "FlutterSharedPreferences"
        private const val PREFIX = "flutter."
        private const val CHANNEL_ID = "myscooty_ble_link"
        private const val NOTIFICATION_ID = 8701
        private const val ACTION_START = "com.project.avi.myscooty.BLE_START"
        private const val ACTION_STOP = "com.project.avi.myscooty.BLE_STOP"
        private const val CCCD = "00002902-0000-1000-8000-00805f9b34fb"

        private val mainHandler = Handler(Looper.getMainLooper())

        /** Set by MainActivity while the Flutter event channel is listening. */
        @Volatile
        var sink: EventChannel.EventSink? = null

        @Volatile
        var instance: VidaBleForegroundService? = null

        private fun emit(event: Map<String, Any?>) {
            val target = sink ?: return
            mainHandler.post {
                try {
                    target.success(event)
                } catch (_: Exception) {
                    // The engine may have gone away between the post and here.
                }
            }
        }

        private fun has(context: Context, permission: String) =
            ContextCompat.checkSelfPermission(context, permission) ==
                PackageManager.PERMISSION_GRANTED

        fun start(context: Context, args: Map<*, *>): Boolean {
            val id = args["deviceId"] as? String
            if (id.isNullOrEmpty()) return false
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                !has(context, Manifest.permission.BLUETOOTH_CONNECT)
            ) return false
            if (!has(context, Manifest.permission.ACCESS_FINE_LOCATION) &&
                !has(context, Manifest.permission.ACCESS_COARSE_LOCATION)
            ) return false
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                !has(context, Manifest.permission.POST_NOTIFICATIONS)
            ) return false
            val intent = Intent(context, VidaBleForegroundService::class.java).apply {
                action = ACTION_START
                putExtra("deviceId", id)
                putExtra("deviceName", args["deviceName"] as? String ?: "Scooter")
                putExtra("startPlace", args["startPlace"] as? String)
            }
            return try {
                ContextCompat.startForegroundService(context, intent)
                true
            } catch (_: Exception) {
                false
            }
        }

        fun stop() {
            instance?.stopSelf()
        }

        fun stopRide() {
            instance?.finishRide()
        }

        fun status(): Map<String, Any?> {
            val service = instance
            return mapOf(
                "running" to (service != null),
                "phase" to (service?.phase ?: "idle"),
                "deviceName" to service?.deviceName,
                "retryUsed" to (service?.retryUsed ?: false),
            )
        }

        /// Reads directly from the preference file so rides saved by the
        /// service are visible even when the Flutter SharedPreferences cache is
        /// stale. Values are returned as JSON strings for Dart to decode.
        fun storedData(context: Context): Map<String, Any?> {
            val preferences = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            return mapOf(
                "rides" to (preferences.getString(PREFIX + "rides", null) ?: "[]"),
                "parkedSpot" to preferences.getString(PREFIX + "parked_spot", null),
            )
        }

        fun replay() {
            instance?.replay()
        }

        fun write(uuid: String, bytes: ByteArray): Boolean {
            val service = instance ?: return false
            service.write(uuid, bytes)
            return true
        }

        fun setCues(args: Map<*, *>) {
            instance?.setCues(args)
        }

        fun readInfo() {
            instance?.readInfo()
        }

        fun requestStats() {
            instance?.requestStats()
        }
    }

    private lateinit var prefs: SharedPreferences
    private var bluetooth: BluetoothAdapter? = null
    private var locationManager: LocationManager? = null

    @Volatile
    private var gatt: BluetoothGatt? = null

    @Volatile
    private var pendingLatch: CountDownLatch? = null

    private val chars = ConcurrentHashMap<String, BluetoothGattCharacteristic>()
    private val bleExecutor = Executors.newSingleThreadExecutor()

    private var deviceId: String? = null
    private var deviceName: String? = null
    private var startPlace: String? = null
    private var phase = "idle"
    private var linkActive = false
    private var ready = false
    private var retryUsed = false
    private var stopping = false

    private var lastSoc: Double? = null
    private var lastHandlebarAt = 0L
    private var lastHandlebar: ByteArray? = null

    // Phone cues used by the 1 Hz cluster status frame.
    private var batteryBars = 3
    private var signal = 4
    private var callCode = 0
    private var callDurationS = 0
    private var unread = 0
    private var missedCalls = 0

    // Ride state. All of it is touched on the main looper.
    private var riding = false
    private var rideStart = 0L
    private var rideDistance = 0.0
    private var ridePeak = 0.0
    private var rideSocStart: Double? = null
    private var rideTrack = mutableListOf<List<Double>>()
    private var rideSpeeds = mutableListOf<Double>()
    private var lastFix: Location? = null
    private var lastAccuracy = 0f
    private var stationarySince = 0L
    private var lastRideSnapshotAt = 0L

    private val heartbeatWatchdog = Runnable { onLinkLost("Heartbeat timeout") }
    private val phoneStatusTick = object : Runnable {
        override fun run() {
            if (!ready || stopping) return
            sendPhoneStatus()
            mainHandler.postDelayed(this, 1000)
        }
    }
    private val statsTick = object : Runnable {
        override fun run() {
            if (!ready || stopping) return
            probeStats()
            mainHandler.postDelayed(this, 10_000)
        }
    }
    private val staleFixTick = object : Runnable {
        override fun run() {
            if (!ready || stopping) return
            if (riding && System.currentTimeMillis() - (lastFix?.time ?: 0) > 60_000) {
                finishRide()
            }
            mainHandler.postDelayed(this, 15_000)
        }
    }

    // ---------------------------------------------------------------- lifecycle

    override fun onCreate() {
        super.onCreate()
        instance = this
        prefs = getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        bluetooth = (getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter
        locationManager = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        createChannel()
        startForegroundWithNotification("Connecting to scooter", "Waiting for the TCU")
        log("BLE service started")
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> stopSelf()
            ACTION_START -> {
                if (linkActive) return START_NOT_STICKY
                deviceId = intent.getStringExtra("deviceId")
                deviceName = intent.getStringExtra("deviceName") ?: "Scooter"
                startPlace = intent.getStringExtra("startPlace")
                connect()
            }
            else -> if (!linkActive) stopSelf()
        }
        // A restart without the original intent would have no device to connect
        // to; let the app start it again when the scooter is seen.
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        stopping = true
        ready = false
        cancelTimers()
        stopLocation()
        closeGatt()
        finishRide()
        bleExecutor.shutdown()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (_: Exception) {
        }
        if (instance === this) instance = null
        emitState("idle")
        log("BLE service stopped")
        super.onDestroy()
    }

    // ---------------------------------------------------------------- connecting

    private fun connect() {
        if (stopping) return
        val adapter = bluetooth
        val id = deviceId
        if (adapter == null || id.isNullOrEmpty()) {
            onLinkLost("Bluetooth unavailable")
            return
        }
        linkActive = true
        closeGatt()
        emitState("connecting", reconnecting = retryUsed)
        log(if (retryUsed) "Retrying scooter connection" else "Connecting to $deviceName")
        val device = try {
            adapter.getRemoteDevice(id)
        } catch (_: Exception) {
            onLinkLost("Invalid Bluetooth address")
            return
        }
        gatt = device.connectGatt(this, false, gattCallback, BluetoothDevice.TRANSPORT_LE)
    }

    /**
     * One GATT operation at a time. Android rejects overlapping requests, and
     * the TCU is sensitive to a second write before the first is acknowledged.
     */
    private fun gattOp(block: () -> Unit) {
        bleExecutor.execute {
            if (stopping || gatt == null) return@execute
            try {
                block()
            } catch (error: Exception) {
                frame("event", "GATT", emptyList(), "operation failed: ${error.message}", true)
            }
        }
    }

    private fun awaitGatt(latch: CountDownLatch) {
        if (!latch.await(5, TimeUnit.SECONDS)) {
            throw IllegalStateException("GATT operation timed out")
        }
    }

    private fun newLatch(): CountDownLatch {
        val latch = CountDownLatch(1)
        pendingLatch = latch
        return latch
    }

    private fun resolveLatch() {
        pendingLatch?.countDown()
    }

    private val gattCallback = object : BluetoothGattCallback() {
        override fun onConnectionStateChange(g: BluetoothGatt, status: Int, newState: Int) {
            if (status != BluetoothGatt.GATT_SUCCESS ||
                newState == BluetoothProfile.STATE_DISCONNECTED
            ) {
                onLinkLost("GATT disconnected (status $status)")
                return
            }
            if (newState == BluetoothProfile.STATE_CONNECTED) {
                gatt = g
                frame("event", "GATT", emptyList(), "connected · requesting MTU 247")
                gattOp {
                    if (!g.requestMtu(247)) g.discoverServices()
                }
            }
        }

        override fun onMtuChanged(g: BluetoothGatt, mtu: Int, status: Int) {
            frame("event", "GATT", emptyList(), "MTU $mtu")
            gattOp { g.discoverServices() }
        }

        override fun onServicesDiscovered(g: BluetoothGatt, status: Int) {
            if (status != BluetoothGatt.GATT_SUCCESS) {
                onLinkLost("Service discovery failed")
                return
            }
            chars.clear()
            for (service in g.services) {
                for (characteristic in service.characteristics) {
                    val short = shortCode(characteristic.uuid)
                    if (short != null) chars[short] = characteristic
                }
            }
            frame(
                "event",
                "GATT",
                emptyList(),
                "services discovered · ${g.services.size} services, ${chars.size} characteristics",
            )
            if (!chars.containsKey("0105") && !chars.containsKey("0402")) {
                onLinkLost("Not a Vida TCU")
                return
            }
            gattOp {
                subscribe("0104", indicate = false)
                writeChar("0102", byteArrayOf(1))
                writeChar("0103", byteArrayOf(0, 1))
                read("0101")
                subscribe("0105", indicate = false)
                read("0105")
                subscribe("0402", indicate = false)
                subscribe("0306", indicate = true)
                writeChar("0401", byteArrayOf(1, 1, 0, 200.toByte()))
            }
            ready = true
            phase = "ready"
            emitState("ready")
            log("Scooter connected")
            mainHandler.post(phoneStatusTick)
            mainHandler.post(statsTick)
            mainHandler.post(staleFixTick)
            resetWatchdog()
            startLocation()
            updateNotification("Scooter connected", "Recording rides and parking")
        }

        override fun onCharacteristicWrite(
            g: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
            status: Int,
        ) {
            if (status != BluetoothGatt.GATT_SUCCESS) {
                frame("tx", shortCode(characteristic.uuid) ?: "", emptyList(), "write failed ($status)", true)
            }
            resolveLatch()
        }

        @Suppress("DEPRECATION")
        override fun onCharacteristicRead(
            g: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
            status: Int,
        ) {
            if (status == BluetoothGatt.GATT_SUCCESS) {
                handleRead(shortCode(characteristic.uuid) ?: "", characteristic.value ?: ByteArray(0))
            }
            resolveLatch()
        }

        override fun onCharacteristicRead(
            g: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
            value: ByteArray,
            status: Int,
        ) {
            if (status == BluetoothGatt.GATT_SUCCESS) {
                handleRead(shortCode(characteristic.uuid) ?: "", value)
            }
            resolveLatch()
        }

        @Suppress("DEPRECATION")
        override fun onDescriptorWrite(
            g: BluetoothGatt,
            descriptor: BluetoothGattDescriptor,
            status: Int,
        ) {
            resolveLatch()
        }

        @Suppress("DEPRECATION")
        override fun onCharacteristicChanged(
            g: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
        ) {
            handleChange(shortCode(characteristic.uuid) ?: "", characteristic.value ?: ByteArray(0))
        }

        override fun onCharacteristicChanged(
            g: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
            value: ByteArray,
        ) {
            handleChange(shortCode(characteristic.uuid) ?: "", value)
        }
    }

    @Synchronized
    private fun closeGatt() {
        try {
            gatt?.close()
        } catch (_: Exception) {
        }
        gatt = null
        chars.clear()
    }

    /** A lost link (or a silent TCU) gets exactly one reconnect attempt. */
    private fun onLinkLost(reason: String) {
        if (stopping || !linkActive) return
        linkActive = false
        ready = false
        cancelTimers()
        stopLocation()
        closeGatt()
        log("Scooter link lost · $reason")
        if (!retryUsed) {
            retryUsed = true
            emitState("idle", reconnecting = true, error = reason)
            mainHandler.postDelayed({ connect() }, 2_000)
        } else {
            emitState("idle", error = "Could not reconnect to the scooter")
            log("Reconnect failed · stopping BLE service")
            finishRide()
            stopSelf()
        }
    }

    private fun cancelTimers() {
        mainHandler.removeCallbacks(heartbeatWatchdog)
        mainHandler.removeCallbacks(phoneStatusTick)
        mainHandler.removeCallbacks(statsTick)
        mainHandler.removeCallbacks(staleFixTick)
    }

    private fun resetWatchdog() {
        mainHandler.removeCallbacks(heartbeatWatchdog)
        if (ready) mainHandler.postDelayed(heartbeatWatchdog, 30_000)
    }

    // ---------------------------------------------------------------- GATT helpers

    @Suppress("DEPRECATION")
    private fun writeChar(short: String, bytes: ByteArray) {
        val g = gatt ?: return
        val characteristic = chars[short] ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            g.writeCharacteristic(characteristic, bytes, BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT)
        } else {
            characteristic.value = bytes
            g.writeCharacteristic(characteristic)
        }
        val latch = newLatch()
        awaitGatt(latch)
        frame("tx", short, ints(bytes))
    }

    @Suppress("DEPRECATION")
    private fun read(short: String) {
        val g = gatt ?: return
        val characteristic = chars[short] ?: return
        g.readCharacteristic(characteristic)
        val latch = newLatch()
        awaitGatt(latch)
    }

    @Suppress("DEPRECATION")
    private fun subscribe(short: String, indicate: Boolean) {
        val g = gatt ?: return
        val characteristic = chars[short] ?: return
        if (!g.setCharacteristicNotification(characteristic, true)) return
        val descriptor = characteristic.getDescriptor(UUID.fromString(CCCD)) ?: return
        val value = if (indicate) {
            BluetoothGattDescriptor.ENABLE_INDICATION_VALUE
        } else {
            BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            g.writeDescriptor(descriptor, value)
        } else {
            descriptor.value = value
            g.writeDescriptor(descriptor)
        }
        val latch = newLatch()
        awaitGatt(latch)
        frame("event", short, emptyList(), if (indicate) "subscribe indications" else "subscribe notifications")
    }

    /** Called by Flutter for cluster frames built with the existing encoders. */
    fun write(short: String, bytes: ByteArray) {
        if (!ready || bytes.isEmpty()) return
        gattOp { writeChar(short, bytes) }
    }

    fun setCues(args: Map<*, *>) {
        fun int(key: String, fallback: Int) = (args[key] as? Number)?.toInt() ?: fallback
        batteryBars = int("batteryBars", batteryBars)
        signal = int("signalLevel", signal)
        callCode = int("callCode", callCode)
        callDurationS = int("callDurationS", callDurationS)
        unread = int("unread", unread)
        missedCalls = int("missedCalls", missedCalls)
        if (ready) gattOp { sendPhoneStatus() }
    }

    fun readInfo() {
        if (!ready) return
        gattOp { read("0101") }
    }

    fun requestStats() {
        if (!ready) return
        mainHandler.post { probeStats() }
    }

    private fun sendPhoneStatus() {
        val now = Calendar.getInstance()
        val bytes = ByteArray(8)
        bytes[0] = (0x04 or ((batteryBars and 0x07) shl 3)).toByte()
        bytes[1] = ((signal and 0x07) or ((callCode and 0x07) shl 3) or
            if (unread > 0) 0x40 else 0).toByte()
        bytes[2] = (0x01 or ((now.get(Calendar.SECOND) and 0x3F) shl 1)).toByte()
        bytes[3] = (now.get(Calendar.MINUTE) and 0xFF).toByte()
        bytes[4] = (now.get(Calendar.HOUR_OF_DAY) and 0xFF).toByte()
        bytes[5] = ((unread.coerceIn(0, 15)) or
            ((missedCalls.coerceIn(0, 15)) shl 4)).toByte()
        bytes[6] = ((callDurationS shr 8) and 0xFF).toByte()
        bytes[7] = (callDurationS and 0xFF).toByte()
        writeChar("0301", bytes)
    }

    private fun probeStats() {
        if (!ready) return
        var delay = 0L
        for (tag in 1..13) {
            val period = if (tag == 1) 200 else 0
            val bytes = byteArrayOf(tag.toByte(), 1, 0, period.toByte())
            mainHandler.postDelayed({ gattOp { writeChar("0401", bytes) } }, delay)
            delay += 100
        }
        mainHandler.postDelayed({ gattOp { read("0105") } }, delay + 300)
    }

    // ---------------------------------------------------------------- incoming frames

    private fun handleRead(short: String, value: ByteArray) {
        frame("rx", short, ints(value), "read")
        when (short) {
            "0101" -> {
                val field = { start: Int, end: Int ->
                    if (value.size <= start) "" else String(
                        value.copyOfRange(start, minOf(end, value.size)),
                        Charsets.US_ASCII,
                    ).trim('\u0000', ' ').trim()
                }
                val info = mutableMapOf<String, Any?>()
                field(32, 35).takeIf { it.isNotEmpty() }?.let { info["Firmware"] = it }
                field(36, 39).takeIf { it.isNotEmpty() }?.let { info["Protocol"] = it }
                field(39, 40).takeIf { it.isNotEmpty() }?.let { info["Hardware"] = it }
                emit(mapOf("type" to "info", "info" to info))
            }
            "0105" -> emit(mapOf("type" to "vehicle", "bytes" to ints(value)))
        }
    }

    private fun handleChange(short: String, value: ByteArray) {
        if (value.isEmpty()) return
        frame("rx", short, ints(value))
        when (short) {
            "0104" -> {
                resetWatchdog()
                val counter = ((value[0].toInt() and 0xFF) shl 8) or
                    if (value.size > 1) (value[1].toInt() and 0xFF) else 0
                val reply = ((counter + 1) and 0xFFFF)
                gattOp {
                    writeChar(
                        "0103",
                        byteArrayOf((reply shr 8).toByte(), (reply and 0xFF).toByte()),
                    )
                }
            }
            "0105" -> emit(mapOf("type" to "vehicle", "bytes" to ints(value)))
            "0402" -> {
                val tag = value[0].toInt() and 0xFF
                emit(mapOf("type" to "stats", "tag" to tag, "bytes" to ints(value)))
                if (tag == 1 && value.size >= 5) {
                    val raw = ((value[3].toInt() and 0xFF) shl 8) or (value[4].toInt() and 0xFF)
                    if (raw in 1..10_000) lastSoc = (raw / 100.0).coerceAtMost(100.0)
                }
            }
            "0306" -> {
                val now = System.currentTimeMillis()
                if (now - lastHandlebarAt < 300 && lastHandlebar?.contentEquals(value) == true) return
                lastHandlebarAt = now
                lastHandlebar = value.copyOf()
                emit(mapOf("type" to "handlebar", "bytes" to ints(value)))
            }
        }
    }

    // ---------------------------------------------------------------- GPS and rides

    private fun startLocation() {
        val manager = locationManager ?: return
        if (!has(this, Manifest.permission.ACCESS_FINE_LOCATION) &&
            !has(this, Manifest.permission.ACCESS_COARSE_LOCATION)
        ) {
            log("Location permission missing · rides not recorded")
            return
        }
        try {
            manager.requestLocationUpdates(
                LocationManager.GPS_PROVIDER,
                1_000L,
                5f,
                this,
                Looper.getMainLooper(),
            )
            frame("event", "GPS", emptyList(), "ride monitoring started")
        } catch (error: Exception) {
            log("GPS unavailable: ${error.message}")
        }
    }

    private fun stopLocation() {
        try {
            locationManager?.removeUpdates(this)
        } catch (_: Exception) {
        }
    }

    override fun onLocationChanged(location: Location) {
        if (stopping || location.accuracy > 40) return
        val now = System.currentTimeMillis()
        var speed = if (location.hasSpeed()) location.speed * 3.6 else 0.0
        val previous = lastFix
        if (previous != null) {
            val step = haversine(previous, location)
            val seconds = (now - previous.time) / 1000.0
            if (seconds > 0) {
                val derived = step / seconds * 3.6
                if (!location.hasSpeed() || speed <= 1) speed = derived
                if (derived > 120) return
            }
        }
        lastFix = Location(location)
        lastAccuracy = location.accuracy

        emit(
            mapOf(
                "type" to "location",
                "lat" to location.latitude,
                "lng" to location.longitude,
                "speedKmh" to speed,
                "at" to now,
            )
        )
        updateNotification(
            if (riding) "Recording ride · ${(rideDistance / 1000).toInt()} km"
            else "Scooter connected",
            "Parked spot and rides are saved automatically",
        )

        if (!riding && speed > 4) startRide()
        if (riding) {
            if (previous != null) {
                val step = haversine(previous, location)
                if (step >= 1 && step < 500) rideDistance += step
            }
            rideTrack.add(listOf(location.latitude, location.longitude))
            if (rideTrack.size > 3000) rideTrack.removeAt(0)
            if (speed >= 1) {
                rideSpeeds.add(speed)
                if (rideSpeeds.size > 600) rideSpeeds.removeAt(0)
                if (speed > ridePeak) ridePeak = speed
            }
            emitRide()
            if (now - lastRideSnapshotAt > 10_000) {
                lastRideSnapshotAt = now
                saveRideSnapshot()
            }
        }

        if (speed > 4) {
            stationarySince = 0
        } else if (stationarySince == 0L) {
            stationarySince = now
        } else if (now - stationarySince > 120_000) {
            finishRide()
        }
    }

    @Deprecated("Deprecated by the platform but still called on older devices")
    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}

    override fun onProviderEnabled(provider: String) {}

    override fun onProviderDisabled(provider: String) {}

    private fun startRide() {
        if (riding) return
        riding = true
        rideStart = System.currentTimeMillis()
        rideDistance = 0.0
        ridePeak = 0.0
        rideSocStart = lastSoc
        rideTrack.clear()
        rideSpeeds.clear()
        stationarySince = 0
        lastRideSnapshotAt = 0
        log("Ride recording started")
        emitRide()
    }

    private fun finishRide() {
        if (!riding) {
            saveParkedSpot()
            return
        }
        riding = false
        val ended = System.currentTimeMillis()
        val durationS = ((ended - rideStart) / 1000).toInt()
        val distance = rideDistance
        val data = linkedMapOf<String, Any?>(
            "id" to "ride-$rideStart",
            "start" to rideStart,
            "end" to ended,
            "distanceM" to distance,
            "durationS" to durationS,
            "peakKmh" to ridePeak,
            "avgKmh" to if (durationS > 0) distance / 1000.0 / (durationS / 3600.0) else 0.0,
            "socStart" to rideSocStart,
            "socEnd" to lastSoc,
            "startPlace" to (startPlace ?: "Start"),
            "endPlace" to "Parked",
            "track" to rideTrack.toList(),
            "speeds" to rideSpeeds.toList(),
            "mode" to null,
        )
        if (distance >= 250 && durationS >= 60) {
            prependRide(data)
            emit(mapOf("type" to "rideSaved", "ride" to data))
            log("Ride saved · ${(distance / 1000).toInt()} km")
        } else {
            log("Ride not saved · ${distance.toInt()} m · ${durationS}s (needs 250 m and 60 s)")
        }
        emitRide()
        saveParkedSpot()
        prefs.edit().remove(PREFIX + "service_ride").apply()
    }

    private fun emitRide() {
        emit(
            mapOf(
                "type" to "ride",
                "riding" to riding,
                "distanceM" to rideDistance,
                "durationS" to if (riding) (System.currentTimeMillis() - rideStart) / 1000 else 0,
                "peakKmh" to ridePeak,
                "socStart" to rideSocStart,
                "startedAt" to if (riding) rideStart else null,
            )
        )
    }

    private fun saveRideSnapshot() {
        if (!riding) return
        val data = mapOf<String, Any?>(
            "riding" to true,
            "distanceM" to rideDistance,
            "durationS" to (System.currentTimeMillis() - rideStart) / 1000,
            "startedAt" to rideStart,
        )
        prefs.edit().putString(PREFIX + "service_ride", toJson(data).toString()).apply()
    }

    private fun saveParkedSpot() {
        val point = lastFix ?: return
        val spot = mapOf<String, Any?>(
            "lat" to point.latitude,
            "lng" to point.longitude,
            "accuracyM" to lastAccuracy.toDouble(),
            "time" to System.currentTimeMillis(),
            "place" to "Parked",
        )
        prefs.edit().putString(PREFIX + "parked_spot", toJson(spot).toString()).commit()
        emit(mapOf("type" to "parked", "spot" to spot))
    }

    private fun prependRide(ride: Map<String, Any?>) {
        val raw = prefs.getString(PREFIX + "rides", null) ?: "[]"
        val list = try {
            val array = JSONArray(raw)
            (0 until array.length()).map { array.get(it) }.toMutableList()
        } catch (_: Exception) {
            mutableListOf<Any>()
        }
        val id = ride["id"] as? String
        list.removeAll { it is JSONObject && id != null && it.optString("id") == id }
        list.add(0, toJson(ride)!!)
        prefs.edit().putString(PREFIX + "rides", JSONArray(list).toString()).commit()
    }

    // ---------------------------------------------------------------- events and UI

    private fun replay() {
        emitState(if (ready) "ready" else if (linkActive) "connecting" else "idle", retryUsed)
        val raw = prefs.getString(PREFIX + "parked_spot", null) ?: return
        try {
            emit(mapOf("type" to "parked", "spot" to toMap(JSONObject(raw))))
        } catch (_: Exception) {
        }
    }

    private fun emitState(state: String, reconnecting: Boolean = false, error: String? = null) {
        phase = state
        emit(
            mapOf(
                "type" to "state",
                "phase" to state,
                "deviceName" to deviceName,
                "reconnecting" to reconnecting,
                "error" to error,
            )
        )
    }

    private fun log(line: String) {
        emit(mapOf("type" to "log", "line" to line))
    }

    private fun frame(
        direction: String,
        label: String,
        bytes: List<Int>,
        detail: String = "",
        isError: Boolean = false,
    ) {
        emit(
            mapOf(
                "type" to "frame",
                "direction" to direction,
                "label" to if (label == "GATT" || label == "GPS") label else {
                    val short = shortLabel(label)
                    "$short (0x$short)"
                },
                "bytes" to bytes,
                "detail" to detail,
                "isError" to isError,
                "at" to System.currentTimeMillis(),
            )
        )
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "MyScooty scooter link",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "Live scooter link with ride and parking recording"
            setShowBadge(false)
        }
        getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
    }

    private fun buildNotification(title: String, text: String): android.app.Notification {
        val launch = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pending = PendingIntent.getActivity(
            this,
            0,
            launch,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle(title)
            .setContentText(text)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentIntent(pending)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .build()
    }

    private fun startForegroundWithNotification(title: String, text: String) {
        val notification = buildNotification(title, text)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE or
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun updateNotification(title: String, text: String) {
        try {
            getSystemService(NotificationManager::class.java)?.notify(
                NOTIFICATION_ID,
                buildNotification(title, text),
            )
        } catch (_: Exception) {
        }
    }
}

// ---------------------------------------------------------------- helpers

private fun shortCode(uuid: UUID): String? {
    val value = uuid.toString()
    return if (value.startsWith("0000", true) && value.length >= 8) {
        value.substring(4, 8).uppercase()
    } else null
}

private fun shortLabel(short: String) = when (short) {
    "0101" -> "info"
    "0102" -> "phoneOs"
    "0103" -> "phoneHeartbeat"
    "0104" -> "tcuHeartbeat"
    "0105" -> "vehicleState"
    "0106" -> "esyncState"
    "0301" -> "phoneStatus"
    "0302" -> "caller"
    "0303" -> "nav"
    "0304" -> "musicState"
    "0305" -> "song"
    "0306" -> "handlebar"
    "0307" -> "voice"
    "0401" -> "statsRequest"
    "0402" -> "statsFrames"
    else -> short
}

private fun ints(bytes: ByteArray) = bytes.map { it.toInt() and 0xFF }

private fun haversine(a: Location, b: Location): Double {
    val radius = 6_371_000.0
    val lat1 = Math.toRadians(a.latitude)
    val lat2 = Math.toRadians(b.latitude)
    val dLat = lat2 - lat1
    val dLng = Math.toRadians(b.longitude - a.longitude)
    val h = Math.sin(dLat / 2) * Math.sin(dLat / 2) +
        Math.cos(lat1) * Math.cos(lat2) * Math.sin(dLng / 2) * Math.sin(dLng / 2)
    return 2 * radius * Math.asin(Math.sqrt(h))
}

private fun toJson(value: Any?): Any? = when (value) {
    is Map<*, *> -> JSONObject().also { json ->
        for ((key, item) in value) json.put(key as String, toJson(item))
    }
    is Iterable<*> -> JSONArray().also { array ->
        for (item in value) array.put(toJson(item))
    }
    is Float -> value.toDouble()
    else -> value
}

private fun toMap(json: JSONObject): Map<String, Any?> = buildMap {
    for (key in json.keys()) put(key, json.get(key))
}
