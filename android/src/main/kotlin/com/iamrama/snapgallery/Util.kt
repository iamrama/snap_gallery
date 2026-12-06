package com.iamrama.snapgallery

import android.os.CancellationSignal
import io.flutter.plugin.common.BinaryMessenger

/** Builds a [FlutterError] with a stable, documented error code. */
internal fun snapError(code: String, message: String, details: Any? = null): FlutterError =
    FlutterError(code, message, details)

/** Keyset-pagination cursor helpers: `"<dateAddedSeconds>:<id>"`. */
internal object Cursors {
    fun encode(dateAdded: Long, id: Long): String = "$dateAdded:$id"

    fun decode(cursor: String): Pair<Long, Long>? {
        val parts = cursor.split(':')
        if (parts.size != 2) return null
        val date = parts[0].toLongOrNull() ?: return null
        val id = parts[1].toLongOrNull() ?: return null
        return date to id
    }
}

internal object Names {
    private val illegal = Regex("[\\\\/:*?\"<>|\\u0000-\\u001f]")

    /** Makes [name] safe to use as a file name. */
    fun sanitize(name: String?): String {
        val cleaned = (name ?: "").replace(illegal, "_").trim().trimStart('.')
        return if (cleaned.isEmpty()) "media" else cleaned.take(120)
    }

    /** Orders the well-known device albums first. */
    fun albumRank(name: String): Int = when (name.lowercase()) {
        "camera" -> 0
        "screenshots" -> 1
        else -> 2
    }
}

/**
 * Cancellation handle shared between Flutter `cancelRequests` and the
 * background worker that executes a request.
 */
internal class CancelToken {
    @Volatile
    var cancelled: Boolean = false
        private set

    /** Signal passed to ContentResolver calls so native work stops early. */
    val signal: CancellationSignal = CancellationSignal()

    fun cancel() {
        cancelled = true
        signal.cancel()
    }

    fun throwIfCancelled() {
        if (cancelled) throw snapError("cancelled", "Request was cancelled.")
    }
}

/** Marker so tests / callers can reference the messenger type without Flutter. */
internal typealias Messenger = BinaryMessenger
