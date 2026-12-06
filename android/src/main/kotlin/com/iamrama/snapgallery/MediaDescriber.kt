package com.iamrama.snapgallery

import android.content.Context
import android.graphics.BitmapFactory
import android.media.ExifInterface
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.provider.OpenableColumns
import java.io.File
import java.io.FileNotFoundException
import java.util.UUID

/**
 * Describes arbitrary content / file URIs (photo-picker results, camera
 * files) and exports them into the app cache. Never writes outside the app's
 * cache directory.
 */
internal class MediaDescriber(private val context: Context) {
    private val resolver get() = context.contentResolver

    val exportDir: File get() = File(context.cacheDir, EXPORT_DIR)
    val cameraDir: File get() = File(context.cacheDir, CAMERA_DIR)

    /** Builds a [PickedMediaMessage] for [uri]. */
    fun describe(
        uri: Uri,
        path: String? = null,
        isTemporary: Boolean = false,
        nameHint: String? = null,
        idOverride: String? = null,
    ): PickedMediaMessage {
        var name = nameHint
        var size = 0L
        if (uri.scheme == "file") {
            val f = File(uri.path ?: "")
            name = name ?: f.name
            size = f.length()
        } else {
            try {
                resolver.query(
                    uri,
                    arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
                    null, null, null,
                )?.use { c ->
                    if (c.moveToFirst()) {
                        val iName = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        val iSize = c.getColumnIndex(OpenableColumns.SIZE)
                        if (name == null && iName >= 0 && !c.isNull(iName)) name = c.getString(iName)
                        if (iSize >= 0 && !c.isNull(iSize)) size = c.getLong(iSize)
                    }
                }
            } catch (e: SecurityException) {
                throw snapError("permission_denied", "No read access to $uri: ${e.message}")
            }
        }
        val finalName = Names.sanitize(name ?: uri.lastPathSegment)
        val mime = mimeOf(uri, finalName)
        val isVideo = mime.startsWith("video/")
        var width = 0L
        var height = 0L
        var duration = 0L
        try {
            if (isVideo) {
                val r = MediaMetadataRetriever()
                try {
                    r.setDataSource(context, uri)
                    var w = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toLongOrNull() ?: 0L
                    var h = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toLongOrNull() ?: 0L
                    val rot = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
                    if (rot == 90 || rot == 270) {
                        val t = w; w = h; h = t
                    }
                    width = w
                    height = h
                    duration = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
                } finally {
                    r.release()
                }
            } else {
                val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, opts) }
                width = opts.outWidth.coerceAtLeast(0).toLong()
                height = opts.outHeight.coerceAtLeast(0).toLong()
                val orientation = resolver.openInputStream(uri)?.use {
                    ExifInterface(it).getAttributeInt(
                        ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL,
                    )
                } ?: ExifInterface.ORIENTATION_NORMAL
                if (orientation == ExifInterface.ORIENTATION_ROTATE_90 ||
                    orientation == ExifInterface.ORIENTATION_ROTATE_270 ||
                    orientation == ExifInterface.ORIENTATION_TRANSPOSE ||
                    orientation == ExifInterface.ORIENTATION_TRANSVERSE
                ) {
                    val t = width; width = height; height = t
                }
            }
        } catch (e: FileNotFoundException) {
            throw snapError("asset_not_found", "Media $uri could not be opened: ${e.message}")
        } catch (e: SecurityException) {
            throw snapError("permission_denied", "No read access to $uri: ${e.message}")
        } catch (e: RuntimeException) {
            // Corrupt or unsupported metadata: report the file without dimensions.
            width = 0L; height = 0L; duration = 0L
        } catch (e: java.io.IOException) {
            width = 0L; height = 0L; duration = 0L
        }
        return PickedMediaMessage(
            id = idOverride ?: idFor(uri),
            uri = uri.toString(),
            path = path,
            name = finalName,
            mimeType = mime,
            type = if (isVideo) MediaTypeMessage.VIDEO else MediaTypeMessage.IMAGE,
            width = width,
            height = height,
            durationMs = duration,
            sizeBytes = size,
            createdAtMs = System.currentTimeMillis(),
            isTemporary = isTemporary,
        )
    }

    private fun mimeOf(uri: Uri, name: String): String {
        val fromProvider = if (uri.scheme == "file") null else resolver.getType(uri)
        if (!fromProvider.isNullOrEmpty()) return fromProvider
        return when (name.substringAfterLast('.', "").lowercase()) {
            "jpg", "jpeg" -> "image/jpeg"
            "png" -> "image/png"
            "gif" -> "image/gif"
            "webp" -> "image/webp"
            "heic" -> "image/heic"
            "mp4" -> "video/mp4"
            "mov" -> "video/quicktime"
            "3gp" -> "video/3gpp"
            "webm" -> "video/webm"
            "mkv" -> "video/x-matroska"
            else -> "application/octet-stream"
        }
    }

    /** MediaStore library URIs map to their numeric id; everything else keeps its URI. */
    fun idFor(uri: Uri): String {
        val path = uri.path ?: ""
        if (uri.authority == "media" && path.startsWith("/external")) {
            uri.lastPathSegment?.toLongOrNull()?.let { return it.toString() }
        }
        return uri.toString()
    }

    /** Copies each URI into the export cache, preserving order. */
    fun export(uris: List<String>, token: CancelToken): List<PickedMediaMessage> {
        exportDir.mkdirs()
        return uris.map { raw ->
            token.throwIfCancelled()
            val source = Uri.parse(raw)
            val info = describe(source)
            val folder = File(exportDir, UUID.randomUUID().toString())
            if (!folder.mkdirs()) {
                throw snapError("export_failed", "Cannot create cache directory ${folder.path}.")
            }
            val dest = File(folder, info.name)
            try {
                val input = resolver.openInputStream(source)
                    ?: throw snapError("asset_not_found", "Cannot open $raw.")
                input.use { src ->
                    dest.outputStream().use { dst ->
                        val buffer = ByteArray(BUFFER)
                        while (true) {
                            token.throwIfCancelled()
                            val n = src.read(buffer)
                            if (n < 0) break
                            dst.write(buffer, 0, n)
                        }
                    }
                }
            } catch (e: FlutterError) {
                folder.deleteRecursively()
                throw e
            } catch (e: java.io.IOException) {
                folder.deleteRecursively()
                throw snapError("export_failed", "Failed to copy $raw: ${e.message}")
            } catch (e: SecurityException) {
                folder.deleteRecursively()
                throw snapError("permission_denied", "No read access to $raw: ${e.message}")
            }
            info.copy(
                uri = Uri.fromFile(dest).toString(),
                path = dest.absolutePath,
                sizeBytes = dest.length(),
                isTemporary = true,
            )
        }
    }

    /** Deletes every file the plugin created in the app cache. */
    fun clearCaches() {
        exportDir.deleteRecursively()
        cameraDir.deleteRecursively()
    }

    companion object {
        const val EXPORT_DIR = "snap_gallery_export"
        const val CAMERA_DIR = "snap_gallery_camera"
        private const val BUFFER = 64 * 1024
    }
}
