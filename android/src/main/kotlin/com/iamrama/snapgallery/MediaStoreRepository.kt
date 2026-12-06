package com.iamrama.snapgallery

import android.content.ContentResolver
import android.content.ContentUris
import android.content.Context
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore

/**
 * MediaStore queries for the custom gallery. All methods block and must be
 * called from a background thread.
 *
 * Pagination is keyset based (date added + id), so paging never degrades with
 * deep offsets and stays stable while the library changes.
 */
internal class MediaStoreRepository(private val context: Context) {
    private val resolver: ContentResolver get() = context.contentResolver
    private val filesUri: Uri = MediaStore.Files.getContentUri("external")

    /** asset id -> MediaStore media_type; bounded so it cannot leak. */
    private val typeCache = object : LinkedHashMap<Long, Int>(256, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<Long, Int>?): Boolean =
            size > TYPE_CACHE_SIZE
    }

    private val baseProjection = arrayOf(
        MediaStore.Files.FileColumns._ID,
        MediaStore.MediaColumns.DISPLAY_NAME,
        MediaStore.MediaColumns.MIME_TYPE,
        MediaStore.MediaColumns.SIZE,
        MediaStore.MediaColumns.DATE_ADDED,
        MediaStore.Files.FileColumns.MEDIA_TYPE,
    )
    private val fullProjection = baseProjection + arrayOf("width", "height", "duration")

    private fun typeClause(type: PickMediaTypeMessage): String {
        val col = MediaStore.Files.FileColumns.MEDIA_TYPE
        val image = MediaStore.Files.FileColumns.MEDIA_TYPE_IMAGE
        val video = MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO
        return when (type) {
            PickMediaTypeMessage.IMAGES -> "$col = $image"
            PickMediaTypeMessage.VIDEOS -> "$col = $video"
            PickMediaTypeMessage.IMAGES_AND_VIDEOS -> "($col = $image OR $col = $video)"
        }
    }

    private fun runQuery(
        projection: Array<String>,
        selection: String,
        args: Array<String>,
        order: String?,
        limit: Int,
        token: CancelToken?,
    ): Cursor? {
        val signal = token?.signal
        return if (Build.VERSION.SDK_INT >= 26) {
            val bundle = Bundle().apply {
                putString(ContentResolver.QUERY_ARG_SQL_SELECTION, selection)
                putStringArray(ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS, args)
                if (order != null) putString(ContentResolver.QUERY_ARG_SQL_SORT_ORDER, order)
                if (limit > 0) putInt(ContentResolver.QUERY_ARG_LIMIT, limit)
            }
            resolver.query(filesUri, projection, bundle, signal)
        } else {
            val sort = if (order != null && limit > 0) "$order LIMIT $limit" else order
            resolver.query(filesUri, projection, selection, args, sort, signal)
        }
    }

    /** Runs a query, falling back to the guaranteed columns if the device's
     *  provider rejects the optional width/height/duration columns. */
    private fun query(
        selection: String,
        args: Array<String>,
        order: String?,
        limit: Int,
        token: CancelToken?,
    ): Cursor? = try {
        runQuery(fullProjection, selection, args, order, limit, token)
    } catch (e: IllegalArgumentException) {
        runQuery(baseProjection, selection, args, order, limit, token)
    }

    // ---------------------------------------------------------------- assets

    fun queryAssets(q: QueryMessage, token: CancelToken): MediaPageMessage {
        val clauses = ArrayList<String>()
        val args = ArrayList<String>()
        clauses.add(typeClause(q.mediaType))
        q.albumId?.let {
            clauses.add("bucket_id = ?")
            args.add(it)
        }
        q.searchQuery?.takeIf { it.isNotBlank() }?.let {
            clauses.add("${MediaStore.MediaColumns.DISPLAY_NAME} LIKE ?")
            args.add("%${it.trim()}%")
        }
        val total = if (q.cursor == null) {
            count(clauses.joinToString(" AND "), args.toTypedArray(), token)
        } else {
            0
        }
        val desc = q.sort == SortOrderMessage.NEWEST_FIRST
        q.cursor?.let { Cursors.decode(it) }?.let { (date, id) ->
            val op = if (desc) "<" else ">"
            clauses.add("(date_added $op ? OR (date_added = ? AND _id $op ?))")
            args.add(date.toString())
            args.add(date.toString())
            args.add(id.toString())
        }
        val order = if (desc) "date_added DESC, _id DESC" else "date_added ASC, _id ASC"
        val pageSize = q.pageSize.toInt().coerceIn(1, 500)

        val items = ArrayList<AssetMessage>(pageSize)
        var lastDate = 0L
        var lastId = 0L
        var hasMore = false
        val cursor = query(
            clauses.joinToString(" AND "), args.toTypedArray(), order, pageSize + 1, token,
        ) ?: throw snapError("unknown", "MediaStore returned a null cursor.")
        cursor.use { c ->
            val idx = ColumnIndex(c)
            while (c.moveToNext()) {
                token.throwIfCancelled()
                if (items.size >= pageSize) {
                    hasMore = true
                    break
                }
                val asset = readAsset(c, idx)
                items.add(asset)
                lastDate = c.getLong(idx.dateAdded)
                lastId = asset.id.toLong()
            }
        }
        return MediaPageMessage(
            assets = items,
            nextCursor = if (hasMore) Cursors.encode(lastDate, lastId) else null,
            totalCount = total.toLong(),
        )
    }

    private fun count(selection: String, args: Array<String>, token: CancelToken): Int {
        val cursor = runQuery(
            arrayOf(MediaStore.Files.FileColumns._ID), selection, args, null, 0, token,
        ) ?: return 0
        return cursor.use { it.count }
    }

    private class ColumnIndex(c: Cursor) {
        val id = c.getColumnIndexOrThrow(MediaStore.Files.FileColumns._ID)
        val name = c.getColumnIndex(MediaStore.MediaColumns.DISPLAY_NAME)
        val mime = c.getColumnIndex(MediaStore.MediaColumns.MIME_TYPE)
        val size = c.getColumnIndex(MediaStore.MediaColumns.SIZE)
        val dateAdded = c.getColumnIndexOrThrow(MediaStore.MediaColumns.DATE_ADDED)
        val mediaType = c.getColumnIndexOrThrow(MediaStore.Files.FileColumns.MEDIA_TYPE)
        val width = c.getColumnIndex("width")
        val height = c.getColumnIndex("height")
        val duration = c.getColumnIndex("duration")
    }

    private fun Cursor.longOr(index: Int, default: Long = 0L): Long =
        if (index >= 0 && !isNull(index)) getLong(index) else default

    private fun Cursor.stringOr(index: Int, default: String = ""): String =
        if (index >= 0 && !isNull(index)) getString(index) ?: default else default

    private fun readAsset(c: Cursor, idx: ColumnIndex): AssetMessage {
        val id = c.getLong(idx.id)
        val mediaType = c.getInt(idx.mediaType)
        synchronized(typeCache) { typeCache[id] = mediaType }
        val isVideo = mediaType == MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO
        return AssetMessage(
            id = id.toString(),
            type = if (isVideo) MediaTypeMessage.VIDEO else MediaTypeMessage.IMAGE,
            width = c.longOr(idx.width),
            height = c.longOr(idx.height),
            durationMs = if (isVideo) c.longOr(idx.duration) else 0L,
            createdAtMs = c.longOr(idx.dateAdded) * 1000L,
            mimeType = c.stringOr(idx.mime),
            name = c.stringOr(idx.name),
            sizeBytes = c.longOr(idx.size),
        )
    }

    // ---------------------------------------------------------------- albums

    fun queryAlbums(type: PickMediaTypeMessage, token: CancelToken): List<AlbumMessage> {
        class Bucket(val name: String, var count: Long, val cover: Long)

        val buckets = LinkedHashMap<String, Bucket>()
        var total = 0L
        var recentCover: Long? = null
        val cursor = runQuery(
            arrayOf(MediaStore.Files.FileColumns._ID, "bucket_id", "bucket_display_name"),
            typeClause(type),
            emptyArray(),
            "date_added DESC, _id DESC",
            0,
            token,
        ) ?: return emptyList()
        cursor.use { c ->
            val iId = c.getColumnIndexOrThrow(MediaStore.Files.FileColumns._ID)
            val iBucket = c.getColumnIndex("bucket_id")
            val iName = c.getColumnIndex("bucket_display_name")
            var n = 0
            while (c.moveToNext()) {
                if (++n % 500 == 0) token.throwIfCancelled()
                total++
                val id = c.getLong(iId)
                if (recentCover == null) recentCover = id
                val bucketId = if (iBucket >= 0 && !c.isNull(iBucket)) c.getString(iBucket) else continue
                val bucket = buckets[bucketId]
                if (bucket == null) {
                    val name = if (iName >= 0 && !c.isNull(iName)) c.getString(iName) else ""
                    buckets[bucketId] = Bucket(name.ifBlank { "Unknown" }, 1L, id)
                } else {
                    bucket.count++
                }
            }
        }
        if (total == 0L) return emptyList()
        val result = ArrayList<AlbumMessage>()
        result.add(
            AlbumMessage(
                id = RECENT_ID,
                name = "Recent",
                assetCount = total,
                coverAssetId = recentCover?.toString(),
            ),
        )
        buckets.entries
            .sortedWith(
                compareBy<Map.Entry<String, Bucket>>({ Names.albumRank(it.value.name) })
                    .thenBy { it.value.name.lowercase() },
            )
            .forEach { (bucketId, b) ->
                result.add(
                    AlbumMessage(
                        id = bucketId,
                        name = b.name,
                        assetCount = b.count,
                        coverAssetId = b.cover.toString(),
                    ),
                )
            }
        return result
    }

    // ------------------------------------------------------------ selection

    /** Content URI of a library asset, or null if it no longer exists. */
    fun uriFor(assetId: String): Uri? {
        val id = assetId.toLongOrNull() ?: return null
        var type = synchronized(typeCache) { typeCache[id] }
        if (type == null) {
            val cursor = runQuery(
                arrayOf(MediaStore.Files.FileColumns.MEDIA_TYPE),
                "_id = ?", arrayOf(id.toString()), null, 1, null,
            ) ?: return null
            cursor.use { if (it.moveToFirst()) type = it.getInt(0) }
            type?.let { t -> synchronized(typeCache) { typeCache[id] = t } }
        }
        return when (type) {
            MediaStore.Files.FileColumns.MEDIA_TYPE_IMAGE ->
                ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, id)
            MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO ->
                ContentUris.withAppendedId(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, id)
            else -> null
        }
    }

    /** Metadata for the given assets, in input order; missing assets are omitted. */
    fun loadPicked(ids: List<String>, token: CancelToken): List<PickedMediaMessage> {
        val found = HashMap<String, PickedMediaMessage>()
        ids.mapNotNull { it.toLongOrNull() }.distinct().chunked(CHUNK).forEach { chunk ->
            token.throwIfCancelled()
            val placeholders = chunk.joinToString(",") { "?" }
            val cursor = query(
                "_id IN ($placeholders)", chunk.map { it.toString() }.toTypedArray(),
                null, 0, token,
            ) ?: return@forEach
            cursor.use { c ->
                val idx = ColumnIndex(c)
                while (c.moveToNext()) {
                    val asset = readAsset(c, idx)
                    val uri = uriFor(asset.id) ?: continue
                    found[asset.id] = PickedMediaMessage(
                        id = asset.id,
                        uri = uri.toString(),
                        path = null,
                        name = asset.name,
                        mimeType = asset.mimeType,
                        type = asset.type,
                        width = asset.width,
                        height = asset.height,
                        durationMs = asset.durationMs,
                        sizeBytes = asset.sizeBytes,
                        createdAtMs = asset.createdAtMs,
                        isTemporary = false,
                    )
                }
            }
        }
        return ids.mapNotNull { found[it] }
    }

    companion object {
        const val RECENT_ID = "__recent__"
        private const val TYPE_CACHE_SIZE = 4096
        private const val CHUNK = 400
    }
}
