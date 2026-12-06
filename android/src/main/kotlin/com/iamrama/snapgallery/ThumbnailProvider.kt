package com.iamrama.snapgallery

import android.content.ContentResolver
import android.content.ContentUris
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.util.Size
import java.io.ByteArrayOutputStream
import java.io.FileNotFoundException

/**
 * Produces small JPEG thumbnails using the platform thumbnail APIs. Full
 * resolution bitmaps are never decoded for grid cells: on Android 10+ the
 * MediaStore thumbnail service is used, on older devices the MediaStore
 * thumbnail table with a sub-sampled decode as fallback.
 */
internal class ThumbnailProvider(
    private val context: Context,
    private val repository: MediaStoreRepository,
) {
    private val resolver: ContentResolver get() = context.contentResolver

    fun load(assetId: String, width: Int, height: Int, token: CancelToken): ByteArray {
        val uri = repository.uriFor(assetId)
            ?: throw snapError("asset_not_found", "Asset $assetId does not exist.")
        token.throwIfCancelled()
        val w = width.coerceIn(32, 2048)
        val h = height.coerceIn(32, 2048)
        val bitmap = try {
            if (Build.VERSION.SDK_INT >= 29) {
                resolver.loadThumbnail(uri, Size(w, h), token.signal)
            } else {
                legacyThumbnail(uri, w, h)
            }
        } catch (e: FileNotFoundException) {
            throw snapError("asset_not_found", "Asset $assetId could not be opened: ${e.message}")
        }
        try {
            token.throwIfCancelled()
            val out = ByteArrayOutputStream(bitmap.byteCount / 8)
            bitmap.compress(Bitmap.CompressFormat.JPEG, 85, out)
            return out.toByteArray()
        } finally {
            bitmap.recycle()
        }
    }

    @Suppress("DEPRECATION")
    private fun legacyThumbnail(uri: Uri, w: Int, h: Int): Bitmap {
        val id = ContentUris.parseId(uri)
        val isVideo = uri.toString().contains("/video/")
        val kind = if (w > 96 || h > 96) {
            MediaStore.Images.Thumbnails.MINI_KIND
        } else {
            MediaStore.Images.Thumbnails.MICRO_KIND
        }
        val fromTable = if (isVideo) {
            MediaStore.Video.Thumbnails.getThumbnail(resolver, id, kind, null)
        } else {
            MediaStore.Images.Thumbnails.getThumbnail(resolver, id, kind, null)
        }
        if (fromTable != null) return fromTable
        if (isVideo) throw snapError("asset_not_found", "No thumbnail available for video $id.")
        return decodeSampled(uri, w, h)
    }

    /** Two-pass decode that never allocates the full-size bitmap. */
    private fun decodeSampled(uri: Uri, w: Int, h: Int): Bitmap {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
        var sample = 1
        while (bounds.outWidth / (sample * 2) >= w && bounds.outHeight / (sample * 2) >= h) {
            sample *= 2
        }
        val opts = BitmapFactory.Options().apply { inSampleSize = sample }
        return resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, opts) }
            ?: throw snapError("asset_not_found", "Could not decode $uri.")
    }
}
