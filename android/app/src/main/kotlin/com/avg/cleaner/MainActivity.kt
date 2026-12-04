package com.avg.cleaner

import android.Manifest
import android.accounts.AccountManager
import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.bluetooth.BluetoothManager
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.StatFs
import android.os.SystemClock
import android.provider.MediaStore
import android.provider.Settings
import android.util.Size
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.net.Inet4Address
import java.net.NetworkInterface
import java.util.Calendar
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

class MainActivity : FlutterActivity() {
    private val channelName = "com.avg.cleaner/platform"
    private val io = Executors.newSingleThreadExecutor()
    private var pendingResult: MethodChannel.Result? = null
    private var pendingFreed: Long = 0
    private var pendingCount: Int = 0

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "storageStats" -> background(result) { storageStats() }
                    "listMedia" -> background(result) { listMedia(call.argument<String>("kind") ?: "photo") }
                    "thumbnail" -> background(result) {
                        val id = call.argument<String>("id") ?: ""
                        val bytes = if (id.isEmpty()) ByteArray(0) else DeviceParity.thumbJpeg(this, Uri.parse(id))
                        mapOf("ok" to bytes.isNotEmpty(), "bytes" to bytes)
                    }
                    "junkReport" -> background(result) { DeviceParity.junkReport(this, hasUsage()) }
                    "clearOwnCache" -> background(result) { DeviceParity.clearOwnCache(this) }
                    "googleAccount" -> chooseGoogleAccount(result)
                    "deleteMedia" -> deleteMedia(call.argument<List<String>>("ids") ?: emptyList(), result)
                    "optimizePhotos" -> background(result) {
                        optimizePhotos(
                            call.argument<List<String>>("ids") ?: emptyList(),
                            call.argument<Boolean>("replace") ?: true,
                        )
                    }
                    "optimizeVideos" -> background(result) {
                        VideoOptimizer.optimize(
                            this,
                            call.argument<List<String>>("ids") ?: emptyList(),
                            call.argument<Boolean>("replace") ?: false,
                        )
                    }
                    "exportMedia" -> background(result) { exportMedia(call.argument<String>("id") ?: "") }
                    "listApps" -> background(result) { listApps() }
                    "systemInfo" -> background(result) { systemInfo() }
                    "permissionStatus" -> result.success(permissionStatus())
                    "requestPermissions" -> requestPermissions(call.argument<List<String>>("types") ?: emptyList(), result)
                    "openAllFilesSettings" -> {
                        openAllFiles()
                        result.success(mapOf("ok" to true))
                    }
                    "openUsageSettings" -> {
                        startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(mapOf("ok" to true))
                    }
                    "openNotificationSettings" -> {
                        openNotificationSettings()
                        result.success(mapOf("ok" to true))
                    }
                    "openAccessibilitySettings" -> {
                        startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(mapOf("ok" to true))
                    }
                    "openAppSettings" -> {
                        openApp(call.argument<String>("package") ?: packageName)
                        result.success(mapOf("ok" to true))
                    }
                    "uninstallApp" -> {
                        uninstall(call.argument<String>("package") ?: "")
                        result.success(mapOf("ok" to true))
                    }
                    "scheduleAutoClean" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        AutoCleanScheduler.schedule(this, enabled)
                        result.success(mapOf("ok" to true))
                    }
                    "networkStatus" -> result.success(networkStatus())
                    "installedPackages" -> {
                        val packages = call.argument<List<String>>("packages") ?: emptyList()
                        val installed = packages.associateWith { isInstalled(it) }
                        result.success(mapOf("installed" to installed))
                    }
                    "requestTracking" -> result.success(mapOf("ok" to false, "note" to "ATT is an iOS prompt."))
                    else -> result.notImplemented()
                }
            }
    }

    private fun background(result: MethodChannel.Result, block: () -> Map<String, Any?>) {
        io.execute {
            val payload = try {
                block()
            } catch (error: Exception) {
                mapOf("ok" to false, "error" to (error.message ?: "native error"))
            }
            runOnUiThread { result.success(payload) }
        }
    }

    private fun storageStats(): Map<String, Any?> {
        val stat = StatFs(Environment.getDataDirectory().path)
        val photos = sumSize(MediaStore.Images.Media.EXTERNAL_CONTENT_URI)
        val videos = sumSize(MediaStore.Video.Media.EXTERNAL_CONTENT_URI)
        val audio = sumSize(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI)
        val notes = mutableListOf<String>()
        if (!hasMediaPermission()) notes += "Allow photos and media to measure the library."
        if (!hasAllFiles()) notes += "All files access is off, so junk outside this app may be hidden."
        return mapOf(
            "totalBytes" to stat.totalBytes,
            "freeBytes" to stat.availableBytes,
            "photos" to photos,
            "videos" to videos,
            "audio" to audio,
            "other" to 0,
            "apps" to appBytes(),
            "estimated" to notes.isNotEmpty(),
            "note" to notes.joinToString(" "),
        )
    }

    private fun sumSize(uri: Uri): Long {
        return try {
            var total = 0L
            contentResolver.query(uri, arrayOf(MediaStore.MediaColumns.SIZE), null, null, null)?.use { cursor ->
                val index = cursor.getColumnIndex(MediaStore.MediaColumns.SIZE)
                while (cursor.moveToNext()) {
                    if (index >= 0) total += cursor.getLong(index)
                }
            }
            total
        } catch (_: Exception) {
            0L
        }
    }

    private fun appBytes(): Long {
        if (!hasUsage()) return 0L
        return try {
            val statsManager = getSystemService(Context.STORAGE_STATS_SERVICE) as android.app.usage.StorageStatsManager
            val user = android.os.Process.myUserHandle()
            var total = 0L
            var counted = 0
            for (info in packageManager.getInstalledApplications(0)) {
                if (counted > 60) break
                if (info.flags and ApplicationInfo.FLAG_SYSTEM != 0) continue
                if (Build.VERSION.SDK_INT < 26) continue
            val uuid = info.storageUuid ?: continue
                val stats = statsManager.queryStatsForPackage(uuid, info.packageName, user)
                total += stats.appBytes + stats.dataBytes
                counted++
            }
            total
        } catch (_: Exception) {
            0L
        }
    }

    private fun listMedia(kind: String): Map<String, Any?> {
        if (!hasMediaPermission()) {
            return mapOf("ok" to false, "items" to emptyList<Map<String, Any?>>(), "error" to "Media permission is off.")
        }
        val uri = when (kind) {
            "video" -> MediaStore.Video.Media.EXTERNAL_CONTENT_URI
            "audio" -> MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
            "other" -> MediaStore.Files.getContentUri("external")
            else -> MediaStore.Images.Media.EXTERNAL_CONTENT_URI
        }
        val projection = mutableListOf(
            MediaStore.MediaColumns._ID,
            MediaStore.MediaColumns.DISPLAY_NAME,
            MediaStore.MediaColumns.SIZE,
            MediaStore.MediaColumns.DATE_MODIFIED,
            MediaStore.MediaColumns.MIME_TYPE,
        )
        if (kind == "photo" || kind == "video") {
            projection += MediaStore.MediaColumns.WIDTH
            projection += MediaStore.MediaColumns.HEIGHT
            projection += MediaStore.MediaColumns.BUCKET_DISPLAY_NAME
        }
        val selection = if (kind == "other") {
            "${MediaStore.Files.FileColumns.MEDIA_TYPE}=${MediaStore.Files.FileColumns.MEDIA_TYPE_NONE}"
        } else {
            null
        }
        val items = mutableListOf<Map<String, Any?>>()
        contentResolver.query(
            uri,
            projection.toTypedArray(),
            selection,
            null,
            "${MediaStore.MediaColumns.SIZE} DESC",
        )?.use { cursor ->
            val idIndex = cursor.getColumnIndex(MediaStore.MediaColumns._ID)
            val nameIndex = cursor.getColumnIndex(MediaStore.MediaColumns.DISPLAY_NAME)
            val sizeIndex = cursor.getColumnIndex(MediaStore.MediaColumns.SIZE)
            val dateIndex = cursor.getColumnIndex(MediaStore.MediaColumns.DATE_MODIFIED)
            val widthIndex = cursor.getColumnIndex(MediaStore.MediaColumns.WIDTH)
            val heightIndex = cursor.getColumnIndex(MediaStore.MediaColumns.HEIGHT)
            val bucketIndex = cursor.getColumnIndex(MediaStore.MediaColumns.BUCKET_DISPLAY_NAME)
            var hashed = 0
            while (cursor.moveToNext() && items.size < 800) {
                val id = if (idIndex >= 0) cursor.getLong(idIndex) else continue
                val contentUri = Uri.withAppendedPath(uri, id.toString()).toString()
                var hash = ""
                var blur = 0.0
                var mean = 0.0
                if (kind == "photo" && hashed < 180 && Build.VERSION.SDK_INT >= 29) {
                    val score = photoScore(Uri.parse(contentUri))
                    hash = score.hash
                    blur = score.blur
                    mean = score.mean
                    if (hash.isNotEmpty()) hashed++
                }
                items += mapOf(
                    "id" to contentUri,
                    "name" to (if (nameIndex >= 0) cursor.getString(nameIndex) else "item"),
                    "kind" to if (kind == "photo") "photo" else kind,
                    "bytes" to (if (sizeIndex >= 0) cursor.getLong(sizeIndex) else 0L),
                    "width" to (if (widthIndex >= 0) cursor.getInt(widthIndex) else 0),
                    "height" to (if (heightIndex >= 0) cursor.getInt(heightIndex) else 0),
                    "dateMs" to (if (dateIndex >= 0) cursor.getLong(dateIndex) * 1000L else 0L),
                    "bucket" to (if (bucketIndex >= 0) cursor.getString(bucketIndex) ?: "" else ""),
                    "hash" to hash,
                    "blur" to blur,
                    "mean" to mean,
                    "path" to "",
                )
            }
        }
        return mapOf("ok" to true, "items" to items)
    }

    private fun photoScore(uri: Uri): DeviceParity.PhotoScore {
        return try {
            if (Build.VERSION.SDK_INT < 29) return DeviceParity.PhotoScore("", 0.0, 0.0)
            val bitmap = contentResolver.loadThumbnail(uri, Size(32, 32), null)
            val score = DeviceParity.score(bitmap)
            bitmap.recycle()
            score
        } catch (_: Exception) {
            DeviceParity.PhotoScore("", 0.0, 0.0)
        }
    }

    private fun deleteMedia(ids: List<String>, result: MethodChannel.Result) {
        if (ids.isEmpty()) {
            result.success(mapOf("ok" to true, "deleted" to 0, "freed" to 0))
            return
        }
        if (Build.VERSION.SDK_INT >= 30) {
            if (pendingResult != null) {
                result.success(mapOf("ok" to false, "error" to "Another permission request is open."))
                return
            }
            val uris = ids.map { Uri.parse(it) }
            pendingFreed = 0
            pendingCount = uris.size
            pendingResult = result
            val pending = MediaStore.createDeleteRequest(contentResolver, uris)
            startIntentSenderForResult(pending.intentSender, 2001, null, 0, 0, 0)
        } else {
            var deleted = 0
            for (id in ids) {
                deleted += contentResolver.delete(Uri.parse(id), null, null)
            }
            result.success(mapOf("ok" to true, "deleted" to deleted, "freed" to 0))
        }
    }

    private fun optimizePhotos(ids: List<String>, replace: Boolean): Map<String, Any?> {
        if (!hasMediaPermission()) return mapOf("ok" to false, "error" to "Media permission is off.")
        var freed = 0L
        var beforeTotal = 0L
        var afterTotal = 0L
        var optimized = 0
        var failed = 0
        val originals = mutableListOf<Uri>()
        for (id in ids) {
            try {
                val uri = Uri.parse(id)
                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
                var sample = 1
                val longest = maxOf(bounds.outWidth, bounds.outHeight)
                while (longest / sample > 1920) sample *= 2
                val options = BitmapFactory.Options().apply { inSampleSize = sample }
                val decoded = contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }
                    ?: throw IllegalStateException("decode")
                val currentLongest = maxOf(decoded.width, decoded.height).toFloat()
                val scale = if (currentLongest > 1920f) 1920f / currentLongest else 1f
                val resized = if (scale < 1f) {
                    Bitmap.createScaledBitmap(
                        decoded,
                        (decoded.width * scale).toInt().coerceAtLeast(1),
                        (decoded.height * scale).toInt().coerceAtLeast(1),
                        true,
                    )
                } else {
                    decoded
                }
                val values = android.content.ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, "opt_${System.currentTimeMillis()}.jpg")
                    put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
                    if (Build.VERSION.SDK_INT >= 29) {
                        put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/AVGCleaner")
                        put(MediaStore.Images.Media.IS_PENDING, 1)
                    }
                }
                val dest = contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                    ?: throw IllegalStateException("insert")
                contentResolver.openOutputStream(dest)?.use { stream ->
                    resized.compress(Bitmap.CompressFormat.JPEG, 70, stream)
                }
                if (Build.VERSION.SDK_INT >= 29) {
                    values.clear()
                    values.put(MediaStore.Images.Media.IS_PENDING, 0)
                    contentResolver.update(dest, values, null, null)
                }
                val oldSize = querySize(uri)
                val newSize = querySize(dest)
                beforeTotal += oldSize
                afterTotal += newSize
                if (replace && oldSize > newSize) {
                    freed += oldSize - newSize
                    originals += uri
                }
                if (resized != decoded) resized.recycle()
                decoded.recycle()
                optimized++
            } catch (_: Exception) {
                failed++
            }
        }
        if (replace && originals.isNotEmpty() && Build.VERSION.SDK_INT >= 30) {
            val latch = CountDownLatch(1)
            var accepted = false
            runOnUiThread {
                if (pendingResult != null) {
                    latch.countDown()
                    return@runOnUiThread
                }
                pendingCount = originals.size
                pendingFreed = freed
                val request = MediaStore.createDeleteRequest(contentResolver, originals)
                pendingResult = object : MethodChannel.Result {
                    override fun success(result: Any?) {
                        val map = result as? Map<*, *>
                        accepted = map?.get("ok") == true
                        latch.countDown()
                    }
                    override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                        latch.countDown()
                    }
                    override fun notImplemented() {
                        latch.countDown()
                    }
                }
                startIntentSenderForResult(request.intentSender, 2001, null, 0, 0, 0)
            }
            latch.await(2, TimeUnit.MINUTES)
            if (!accepted) freed = 0
        }
        return mapOf(
            "ok" to (optimized > 0),
            "optimized" to optimized,
            "failed" to failed,
            "freed" to freed,
            "before" to beforeTotal,
            "after" to afterTotal,
            "message" to if (!replace) "Saved optimized copies. Originals were kept." else "",
        )
    }

    private fun querySize(uri: Uri): Long {
        contentResolver.query(uri, arrayOf(MediaStore.MediaColumns.SIZE), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val index = cursor.getColumnIndex(MediaStore.MediaColumns.SIZE)
                if (index >= 0) return cursor.getLong(index)
            }
        }
        return 0L
    }

    private fun exportMedia(id: String): Map<String, Any?> {
        if (id.isEmpty()) return mapOf("ok" to false, "error" to "Missing id")
        val uri = Uri.parse(id)
        val dest = File(cacheDir, "share_${System.currentTimeMillis()}")
        contentResolver.openInputStream(uri)?.use { input ->
            dest.outputStream().use { output -> input.copyTo(output) }
        } ?: return mapOf("ok" to false, "error" to "Unreadable")
        return mapOf("ok" to true, "path" to dest.absolutePath)
    }

    private fun listApps(): Map<String, Any?> {
        val usage = usageMap()
        val days = usageDays()
        val launches = if (hasUsage()) launchCounts() else emptyMap()
        val statsManager = if (Build.VERSION.SDK_INT >= 26 && hasUsage()) {
            getSystemService(Context.STORAGE_STATS_SERVICE) as? android.app.usage.StorageStatsManager
        } else {
            null
        }
        val user = android.os.Process.myUserHandle()
        val apps = packageManager.getInstalledApplications(0).mapNotNull { info ->
            if (info.flags and ApplicationInfo.FLAG_SYSTEM != 0) return@mapNotNull null
            val stats = usage[info.packageName]
            var size = runCatching { File(info.sourceDir).length() }.getOrDefault(0L)
            if (statsManager != null && Build.VERSION.SDK_INT >= 26) {
                try {
                    val uuid = info.storageUuid ?: android.os.storage.StorageManager.UUID_DEFAULT
                    val measured = statsManager.queryStatsForPackage(uuid, info.packageName, user)
                    size = measured.appBytes + measured.dataBytes
                } catch (_: Exception) {
                }
            }
            mapOf(
                "packageName" to info.packageName,
                "label" to packageManager.getApplicationLabel(info).toString(),
                "sizeBytes" to size,
                "lastUsedMs" to (stats?.lastTimeUsed ?: 0L),
                "foregroundMs" to (stats?.totalTimeInForeground ?: 0L),
                "launchCount" to (launches[info.packageName] ?: 0),
                "system" to false,
            )
        }
        val note = if (!hasUsage()) {
            "Allow usage access for storage size, screen time, and times opened. Sizes shown now are APK sizes."
        } else {
            ""
        }
        return mapOf("apps" to apps, "days" to days, "note" to note)
    }

    private fun launchCounts(): Map<String, Int> {
        val manager = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val end = System.currentTimeMillis()
        val start = end - TimeUnit.DAYS.toMillis(30)
        val counts = mutableMapOf<String, Int>()
        try {
            val events = manager.queryEvents(start, end)
            val event = UsageEvents.Event()
            while (events.hasNextEvent()) {
                events.getNextEvent(event)
                val resumed = if (Build.VERSION.SDK_INT >= 29) {
                    event.eventType == UsageEvents.Event.ACTIVITY_RESUMED
                } else {
                    @Suppress("DEPRECATION")
                    event.eventType == UsageEvents.Event.MOVE_TO_FOREGROUND
                }
                if (resumed) {
                    val pkg = event.packageName ?: continue
                    counts[pkg] = (counts[pkg] ?: 0) + 1
                }
            }
        } catch (_: Exception) {
        }
        return counts
    }

    private fun chooseGoogleAccount(result: MethodChannel.Result) {
        if (pendingResult != null) {
            result.success(mapOf("ok" to false, "error" to "Another request is open."))
            return
        }
        val accounts = try {
            AccountManager.get(this).getAccountsByType("com.google").map { it.name }
        } catch (_: Exception) {
            emptyList()
        }
        if (accounts.size == 1) {
            result.success(mapOf("ok" to true, "email" to accounts.first()))
            return
        }
        val intent = AccountManager.newChooseAccountIntent(
            null,
            null,
            arrayOf("com.google"),
            null,
            null,
            null,
            null,
        )
        pendingResult = result
        startActivityForResult(intent, 3001)
    }

    private fun usageMap(): Map<String, android.app.usage.UsageStats> {
        if (!hasUsage()) return emptyMap()
        val manager = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val end = System.currentTimeMillis()
        val start = end - TimeUnit.DAYS.toMillis(30)
        return manager.queryAndAggregateUsageStats(start, end)
    }

    private fun usageDays(): List<Map<String, Any?>> {
        if (!hasUsage()) return emptyList()
        val manager = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val end = System.currentTimeMillis()
        val start = end - TimeUnit.DAYS.toMillis(7)
        val stats = manager.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, start, end)
        val buckets = linkedMapOf<String, Long>()
        val calendar = Calendar.getInstance()
        for (offset in 6 downTo 0) {
            calendar.timeInMillis = end - TimeUnit.DAYS.toMillis(offset.toLong())
            val label = calendar.getDisplayName(Calendar.DAY_OF_WEEK, Calendar.SHORT, java.util.Locale.getDefault()) ?: "?"
            buckets[label] = 0L
        }
        for (stat in stats) {
            calendar.timeInMillis = stat.lastTimeUsed
            val label = calendar.getDisplayName(Calendar.DAY_OF_WEEK, Calendar.SHORT, java.util.Locale.getDefault()) ?: continue
            if (buckets.containsKey(label)) buckets[label] = (buckets[label] ?: 0L) + stat.totalTimeInForeground
        }
        return buckets.map { mapOf("label" to it.key, "ms" to it.value) }
    }

    private fun systemInfo(): Map<String, Any?> {
        val stat = StatFs(Environment.getDataDirectory().path)
        val memory = android.app.ActivityManager.MemoryInfo()
        (getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager).getMemoryInfo(memory)
        val hours = TimeUnit.MILLISECONDS.toHours(SystemClock.elapsedRealtime())
        return mapOf(
            "model" to "${Build.MANUFACTURER} ${Build.MODEL}",
            "os" to "Android ${Build.VERSION.RELEASE} (SDK ${Build.VERSION.SDK_INT})",
            "uptime" to "$hours hours since boot",
            "ram" to "${memory.availMem / (1024 * 1024)} MB free / ${memory.totalMem / (1024 * 1024)} MB",
            "storage" to "${stat.availableBytes / (1024 * 1024)} MB free / ${stat.totalBytes / (1024 * 1024)} MB",
            "wifi" to wifiName(),
            "ip" to localIp(),
            "bluetooth" to bluetoothName(),
            "mobileData" to if (hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR)) "Active" else "Not the active network",
            "note" to "Wi-Fi name and Bluetooth need location or nearby-device permission on newer Android versions.",
        )
    }

    private fun wifiName(): String {
        return try {
            val manager = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            val ssid = manager.connectionInfo?.ssid ?: "Unavailable"
            ssid.replace("\"", "").ifBlank { "Unavailable" }
        } catch (_: Exception) {
            "Unavailable"
        }
    }

    private fun bluetoothName(): String {
        return try {
            if (Build.VERSION.SDK_INT >= 31 &&
                ContextCompat.checkSelfPermission(this, Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED
            ) {
                return "Permission required"
            }
            val manager = getSystemService(BluetoothManager::class.java)
            manager.adapter?.name ?: "Off"
        } catch (_: Exception) {
            "Unavailable"
        }
    }

    private fun localIp(): String {
        return try {
            NetworkInterface.getNetworkInterfaces().toList().flatMap { it.inetAddresses.toList() }
                .firstOrNull { !it.isLoopbackAddress && it is Inet4Address }
                ?.hostAddress ?: "Unavailable"
        } catch (_: Exception) {
            "Unavailable"
        }
    }

    private fun networkStatus(): Map<String, Any?> {
        return mapOf(
            "wifi" to hasTransport(NetworkCapabilities.TRANSPORT_WIFI),
            "cellular" to hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR),
            "reliable" to true,
            "ssid" to wifiName(),
            "ip" to localIp(),
        )
    }

    private fun hasTransport(transport: Int): Boolean {
        val manager = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val network = manager.activeNetwork ?: return false
        val caps = manager.getNetworkCapabilities(network) ?: return false
        return caps.hasTransport(transport)
    }

    private fun permissionStatus(): Map<String, Any?> {
        return mapOf(
            "photos" to hasMediaPermission(),
            "notifications" to hasNotifications(),
            "allFiles" to hasAllFiles(),
            "usage" to hasUsage(),
            "platform" to "android",
        )
    }

    private fun hasMediaPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= 33) {
            ContextCompat.checkSelfPermission(this, Manifest.permission.READ_MEDIA_IMAGES) == PackageManager.PERMISSION_GRANTED
        } else {
            ContextCompat.checkSelfPermission(this, Manifest.permission.READ_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED
        }
    }

    private fun hasNotifications(): Boolean {
        return if (Build.VERSION.SDK_INT >= 33) {
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    private fun hasAllFiles(): Boolean {
        return if (Build.VERSION.SDK_INT >= 30) Environment.isExternalStorageManager() else true
    }

    private fun hasUsage(): Boolean {
        val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = if (Build.VERSION.SDK_INT >= 29) {
            appOps.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, android.os.Process.myUid(), packageName)
        } else {
            @Suppress("DEPRECATION")
            appOps.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, android.os.Process.myUid(), packageName)
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }

    private fun requestPermissions(types: List<String>, result: MethodChannel.Result) {
        if (pendingResult != null) {
            result.success(mapOf("ok" to false, "error" to "A permission request is already open."))
            return
        }
        val perms = mutableListOf<String>()
        if (types.contains("media") || types.contains("photos")) {
            if (Build.VERSION.SDK_INT >= 33) {
                perms += Manifest.permission.READ_MEDIA_IMAGES
                perms += Manifest.permission.READ_MEDIA_VIDEO
                perms += Manifest.permission.READ_MEDIA_AUDIO
            } else {
                perms += Manifest.permission.READ_EXTERNAL_STORAGE
            }
        }
        if (types.contains("notifications") && Build.VERSION.SDK_INT >= 33) {
            perms += Manifest.permission.POST_NOTIFICATIONS
        }
        if (perms.isEmpty()) {
            result.success(permissionStatus())
            return
        }
        pendingResult = result
        ActivityCompat.requestPermissions(this, perms.toTypedArray(), 1001)
    }

    private fun openAllFiles() {
        if (Build.VERSION.SDK_INT >= 30) {
            val intent = Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION).apply {
                data = Uri.parse("package:$packageName")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
        }
    }

    private fun openNotificationSettings() {
        val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
            putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
    }

    private fun openApp(packageName: String) {
        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
            data = Uri.parse("package:$packageName")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
    }

    private fun uninstall(packageName: String) {
        if (packageName.isBlank()) return
        val intent = Intent(Intent.ACTION_DELETE).apply {
            data = Uri.parse("package:$packageName")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
    }

    private fun isInstalled(packageName: String): Boolean {
        return try {
            packageManager.getPackageInfo(packageName, 0)
            true
        } catch (_: Exception) {
            false
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 1001) {
            pendingResult?.success(permissionStatus())
            pendingResult = null
        }
    }

    @Deprecated("Activity result contract")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 2001) {
            val ok = resultCode == RESULT_OK
            pendingResult?.success(
                mapOf(
                    "ok" to ok,
                    "deleted" to if (ok) pendingCount else 0,
                    "freed" to if (ok) pendingFreed else 0,
                ),
            )
            pendingResult = null
        }
        if (requestCode == 3001) {
            val name = data?.getStringExtra(AccountManager.KEY_ACCOUNT_NAME) ?: ""
            pendingResult?.success(mapOf("ok" to name.isNotEmpty(), "email" to name))
            pendingResult = null
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        AutoCleanScheduler.ensureChannel(this)
    }
}
