package com.avg.cleaner

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Environment
import androidx.core.app.NotificationCompat
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import java.io.File
import java.util.concurrent.TimeUnit

object AutoCleanScheduler {
    private const val workName = "avg_auto_clean"
    const val channelId = "cleaner_progress"

    fun schedule(context: Context, enabled: Boolean) {
        ensureChannel(context)
        val manager = WorkManager.getInstance(context)
        if (!enabled) {
            manager.cancelUniqueWork(workName)
            return
        }
        val request = PeriodicWorkRequestBuilder<AutoCleanWorker>(24, TimeUnit.HOURS).build()
        manager.enqueueUniquePeriodicWork(workName, ExistingPeriodicWorkPolicy.UPDATE, request)
    }

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val manager = context.getSystemService(NotificationManager::class.java)
        val channel = NotificationChannel(channelId, "Cleaning progress", NotificationManager.IMPORTANCE_DEFAULT)
        manager.createNotificationChannel(channel)
    }
}

class AutoCleanWorker(context: Context, params: WorkerParameters) : Worker(context, params) {
    override fun doWork(): Result {
        val prefs = applicationContext.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val enabled = prefs.getBoolean("flutter.auto_clean_enabled", false)
        val premium = prefs.getBoolean("flutter.premium", false)
        if (!enabled || !premium) return Result.success()
        var freed = 0L
        applicationContext.cacheDir.listFiles()?.forEach { file ->
            val size = file.walkTopDown().filter { it.isFile }.sumOf { it.length() }
            if (file.deleteRecursively()) freed += size
        }
        val keepDays = readInt(prefs, "flutter.auto_clean_keep_days", 30).coerceAtLeast(1)
        val thresholdMb = readInt(prefs, "flutter.auto_clean_threshold_mb", 200)
        if (prefs.getBoolean("flutter.auto_clean_downloads", true)) {
            freed += cleanOldDownloads(keepDays)
        }
        if (prefs.getBoolean("flutter.auto_clean_screenshots", false)) {
            freed += cleanAgedFiles(screenshotDirs(), keepDays)
        }
        if (prefs.getBoolean("flutter.auto_clean_originals", false)) {
            freed += cleanAgedFiles(optimizedDirs(), keepDays)
        }
        val shouldNotify = when {
            thresholdMb < 0 -> false
            thresholdMb == 0 -> freed > 0L
            else -> freed >= thresholdMb * 1000L * 1000L
        }
        if (shouldNotify) {
            AutoCleanScheduler.ensureChannel(applicationContext)
            val notification = NotificationCompat.Builder(applicationContext, AutoCleanScheduler.channelId)
                .setSmallIcon(android.R.drawable.stat_notify_sync)
                .setContentTitle("Auto Cleaning")
                .setContentText("Cleared cache, old downloads, screenshots, or optimized originals.")
                .setAutoCancel(true)
                .build()
            val manager = applicationContext.getSystemService(NotificationManager::class.java)
            manager.notify(41, notification)
        }
        return Result.success()
    }

    private fun readInt(prefs: android.content.SharedPreferences, key: String, fallback: Int): Int {
        return try {
            prefs.getInt(key, fallback)
        } catch (_: Exception) {
            try {
                prefs.getLong(key, fallback.toLong()).toInt()
            } catch (_: Exception) {
                fallback
            }
        }
    }

    private fun cleanOldDownloads(keepDays: Int): Long {
        if (Build.VERSION.SDK_INT >= 30 && !Environment.isExternalStorageManager()) return 0L
        val dir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
        return deleteOlderThan(dir, keepDays, 80)
    }

    private fun cleanAgedFiles(dirs: List<File>, keepDays: Int): Long {
        if (Build.VERSION.SDK_INT >= 30 && !Environment.isExternalStorageManager()) return 0L
        var freed = 0L
        for (dir in dirs) freed += deleteOlderThan(dir, keepDays, 80)
        return freed
    }

    private fun deleteOlderThan(dir: File, keepDays: Int, cap: Int): Long {
        val cutoff = System.currentTimeMillis() - TimeUnit.DAYS.toMillis(keepDays.toLong())
        var freed = 0L
        var count = 0
        dir.listFiles()?.forEach { file ->
            if (count >= cap) return freed
            if (file.isFile && file.lastModified() < cutoff) {
                val size = file.length()
                if (file.delete()) {
                    freed += size
                    count++
                }
            }
        }
        return freed
    }

    private fun screenshotDirs(): List<File> = listOf(
        File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DCIM), "Screenshots"),
        File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES), "Screenshots"),
    )

    private fun optimizedDirs(): List<File> = listOf(
        File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES), "AVGCleaner"),
        File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES), "AVGCleaner"),
    )
}

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val enabled = prefs.getBoolean("flutter.auto_clean_enabled", false)
        val premium = prefs.getBoolean("flutter.premium", false)
        AutoCleanScheduler.schedule(context, enabled && premium)
    }
}
