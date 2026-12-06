package com.iamrama.snapgallery

import android.content.Context
import android.database.ContentObserver
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore

/** Debounced MediaStore change observer. Started lazily, stopped on detach. */
internal class LibraryObserver(
    private val context: Context,
    private val onChanged: () -> Unit,
) {
    private val handler = Handler(Looper.getMainLooper())
    private var registered = false
    private val notify = Runnable { onChanged() }

    private val observer = object : ContentObserver(handler) {
        override fun onChange(selfChange: Boolean) {
            handler.removeCallbacks(notify)
            handler.postDelayed(notify, DEBOUNCE_MS)
        }
    }

    fun start() {
        if (registered) return
        val resolver = context.contentResolver
        resolver.registerContentObserver(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, true, observer)
        resolver.registerContentObserver(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, true, observer)
        registered = true
    }

    fun stop() {
        if (!registered) return
        context.contentResolver.unregisterContentObserver(observer)
        handler.removeCallbacks(notify)
        registered = false
    }

    private companion object {
        const val DEBOUNCE_MS = 400L
    }
}
