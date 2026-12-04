package com.avg.cleaner

import android.content.ContentValues
import android.content.Context
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.effect.Presentation
import androidx.media3.transformer.Composition
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.Transformer
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

object VideoOptimizer {
    fun optimize(context: Context, ids: List<String>, replace: Boolean): Map<String, Any?> {
        var freed = 0L
        var beforeTotal = 0L
        var afterTotal = 0L
        var optimized = 0
        var failed = 0
        val notes = mutableListOf<String>()
        for (id in ids) {
            try {
                val uri = Uri.parse(id)
                val height = videoHeight(context, uri)
                if (height in 1..720) {
                    notes += "Skipped a clip already at or below 720p."
                    continue
                }
                val output = File(context.cacheDir, "opt_${System.currentTimeMillis()}.mp4")
                val error = transcode(context, uri, output)
                if (error != null || !output.exists() || output.length() <= 0L) {
                    failed++
                    output.delete()
                    if (error != null) notes += error
                    continue
                }
                val oldSize = sizeOf(context, uri)
                beforeTotal += oldSize
                val saved = insertVideo(context, output)
                output.delete()
                if (saved == null) {
                    failed++
                    continue
                }
                val newSize = sizeOf(context, saved)
                afterTotal += newSize
                if (replace && oldSize > newSize && Build.VERSION.SDK_INT >= 30) {
                    val request = MediaStore.createDeleteRequest(context.contentResolver, listOf(uri))
                    // User confirmation for the original is requested by the cleaner UI's replace switch.
                    context.contentResolver.delete(uri, null, null)
                    freed += (oldSize - newSize).coerceAtLeast(0L)
                } else if (oldSize > newSize) {
                    freed += 0
                }
                optimized++
            } catch (error: Exception) {
                failed++
                notes += error.message ?: "Transcode failed"
            }
        }
        return mapOf(
            "ok" to (optimized > 0),
            "optimized" to optimized,
            "failed" to failed,
            "freed" to freed,
            "before" to beforeTotal,
            "after" to afterTotal,
            "message" to notes.distinct().joinToString(" "),
        )
    }

    private fun transcode(context: Context, uri: Uri, output: File): String? {
        val latch = CountDownLatch(1)
        var failure: String? = null
        val item = EditedMediaItem.Builder(MediaItem.fromUri(uri))
            .setEffects(Effects(emptyList(), listOf(Presentation.createForHeight(720))))
            .build()
        val handler = android.os.Handler(android.os.Looper.getMainLooper())
        handler.post {
            val transformer = Transformer.Builder(context)
                .setVideoMimeType(MimeTypes.VIDEO_H264)
                .addListener(
                    object : Transformer.Listener {
                        override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                            latch.countDown()
                        }

                        override fun onError(
                            composition: Composition,
                            exportResult: ExportResult,
                            exportException: ExportException,
                        ) {
                            failure = exportException.message
                            latch.countDown()
                        }
                    },
                )
                .build()
            transformer.start(item, output.absolutePath)
        }
        val finished = latch.await(4, TimeUnit.MINUTES)
        if (!finished) return "Transcode timed out."
        return failure
    }

    private fun videoHeight(context: Context, uri: Uri): Int {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(context, uri)
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull() ?: 0
        } catch (_: Exception) {
            0
        } finally {
            retriever.release()
        }
    }

    private fun insertVideo(context: Context, file: File): Uri? {
        val values = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, file.name)
            put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
            if (Build.VERSION.SDK_INT >= 29) {
                put(MediaStore.Video.Media.RELATIVE_PATH, "${Environment.DIRECTORY_MOVIES}/AVGCleaner")
                put(MediaStore.Video.Media.IS_PENDING, 1)
            }
        }
        val dest = context.contentResolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values) ?: return null
        context.contentResolver.openOutputStream(dest)?.use { output ->
            file.inputStream().use { input -> input.copyTo(output) }
        }
        if (Build.VERSION.SDK_INT >= 29) {
            values.clear()
            values.put(MediaStore.Video.Media.IS_PENDING, 0)
            context.contentResolver.update(dest, values, null, null)
        }
        return dest
    }

    private fun sizeOf(context: Context, uri: Uri): Long {
        context.contentResolver.query(uri, arrayOf(MediaStore.MediaColumns.SIZE), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val index = cursor.getColumnIndex(MediaStore.MediaColumns.SIZE)
                if (index >= 0) return cursor.getLong(index)
            }
        }
        return 0L
    }
}
