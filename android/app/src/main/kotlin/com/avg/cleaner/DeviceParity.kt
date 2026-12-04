package com.avg.cleaner

import android.app.usage.StorageStatsManager
import android.content.Context
import android.graphics.Bitmap
import android.os.Build
import android.os.Process
import android.os.storage.StorageManager
import android.util.Size
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.math.abs

object DeviceParity {
    data class PhotoScore(val hash: String, val blur: Double, val mean: Double)

    private val browserPackages = listOf(
        "com.android.chrome",
        "org.mozilla.firefox",
        "com.opera.browser",
        "com.brave.browser",
        "com.microsoft.emmx",
        "com.sec.android.app.sbrowser",
        "com.UCMobile.intl",
        "com.android.browser",
        "com.miui.browser",
    )

    fun score(source: Bitmap): PhotoScore {
        val scaled = Bitmap.createScaledBitmap(source, 32, 32, true)
        val pixels = IntArray(32 * 32)
        scaled.getPixels(pixels, 0, 32, 0, 0, 32, 32)
        if (scaled != source) scaled.recycle()
        val gray = DoubleArray(pixels.size) { index ->
            val pixel = pixels[index]
            0.299 * ((pixel shr 16) and 0xFF) +
                0.587 * ((pixel shr 8) and 0xFF) +
                0.114 * (pixel and 0xFF)
        }
        return PhotoScore(dHash(gray), laplacianVariance(gray), gray.average())
    }

    fun thumbJpeg(context: Context, uri: android.net.Uri): ByteArray {
        if (Build.VERSION.SDK_INT < 29) return ByteArray(0)
        return try {
            val bitmap = context.contentResolver.loadThumbnail(uri, Size(240, 240), null)
            val stream = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.JPEG, 70, stream)
            bitmap.recycle()
            stream.toByteArray()
        } catch (_: Exception) {
            ByteArray(0)
        }
    }

    fun junkReport(context: Context, hasUsage: Boolean): Map<String, Any?> {
        val items = mutableListOf<Map<String, Any?>>()
        if (Build.VERSION.SDK_INT >= 26 && hasUsage) {
            val stats = context.getSystemService(Context.STORAGE_STATS_SERVICE) as? StorageStatsManager
            val user = Process.myUserHandle()
            if (stats != null) {
                val apps = try {
                    context.packageManager.getInstalledApplications(0)
                } catch (_: Exception) {
                    emptyList()
                }
                for (app in apps) {
                    try {
                        val measured = stats.queryStatsForPackage(
                            StorageManager.UUID_DEFAULT,
                            app.packageName,
                            user,
                        )
                        if (measured.cacheBytes > 0L) {
                            val label = runCatching {
                                context.packageManager.getApplicationLabel(app).toString()
                            }.getOrDefault(app.packageName)
                            items += mapOf(
                                "id" to "hidden:${app.packageName}",
                                "path" to app.packageName,
                                "name" to label,
                                "category" to "hidden_caches",
                                "bytes" to measured.cacheBytes,
                                "isDir" to false,
                                "deletable" to false,
                            )
                        }
                    } catch (_: Exception) {
                    }
                }
                for (pkg in browserPackages) {
                    try {
                        val measured = stats.queryStatsForPackage(StorageManager.UUID_DEFAULT, pkg, user)
                        if (measured.dataBytes <= 0L) continue
                        val label = runCatching {
                            val info = context.packageManager.getApplicationInfo(pkg, 0)
                            context.packageManager.getApplicationLabel(info).toString()
                        }.getOrDefault(pkg)
                        items += mapOf(
                            "id" to "browser:$pkg",
                            "path" to pkg,
                            "name" to label,
                            "category" to "browser_data",
                            "bytes" to measured.dataBytes,
                            "isDir" to false,
                            "deletable" to false,
                        )
                    } catch (_: Exception) {
                    }
                }
            }
        }
        val note = if (!hasUsage) {
            "Allow usage access to measure hidden app caches and browser data. Public folders are still scanned."
        } else {
            "Hidden caches and browser data are measured from app storage stats. Android only lets this app clear its own cache."
        }
        return mapOf("ok" to true, "items" to items, "note" to note)
    }

    fun clearOwnCache(context: Context): Map<String, Any?> {
        var freed = 0L
        val dirs = listOfNotNull(context.cacheDir, context.externalCacheDir, context.codeCacheDir) +
            context.externalCacheDirs.orEmpty().filterNotNull()
        for (dir in dirs.distinctBy { it.absolutePath }) {
            dir.listFiles()?.forEach { child ->
                val size = if (child.isDirectory) dirSize(child) else child.length()
                if (child.deleteRecursively() || !child.exists()) freed += size
            }
        }
        return mapOf("ok" to true, "freed" to freed)
    }

    private fun dirSize(file: File): Long {
        if (!file.exists()) return 0L
        if (file.isFile) return file.length()
        return file.listFiles()?.sumOf { dirSize(it) } ?: 0L
    }

    private fun dHash(gray: DoubleArray): String {
        val step = 32 / 8
        var hash = 0L
        var bit = 0
        for (y in 0 until 8) {
            for (x in 0 until 8) {
                val left = gray[(y * step) * 32 + (x * step)]
                val rightX = ((x + 1) * step).coerceAtMost(31)
                val right = gray[(y * step) * 32 + rightX]
                if (left > right) hash = hash or (1L shl bit)
                bit++
            }
        }
        return hash.toULong().toString(16).padStart(16, '0')
    }

    private fun laplacianVariance(gray: DoubleArray): Double {
        val values = ArrayList<Double>(30 * 30)
        for (y in 1 until 31) {
            for (x in 1 until 31) {
                val center = gray[y * 32 + x]
                val lap = abs(
                    4 * center -
                        gray[(y - 1) * 32 + x] -
                        gray[(y + 1) * 32 + x] -
                        gray[y * 32 + (x - 1)] -
                        gray[y * 32 + (x + 1)],
                )
                values += lap
            }
        }
        if (values.isEmpty()) return 0.0
        val mean = values.average()
        return values.sumOf { (it - mean) * (it - mean) } / values.size
    }
}
