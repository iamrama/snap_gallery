package com.iamrama.snapgallery

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.PluginRegistry
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * SnapGallery Android plugin.
 *
 * - Custom gallery: MediaStore queries + MediaStore thumbnails.
 * - System mode: Android Photo Picker (no broad media permission needed).
 * - Camera: system camera intent writing into the app cache.
 *
 * All blocking work runs on a small background pool; results are always
 * delivered on the main thread. Pending work is cancelled on engine detach.
 */
class SnapGalleryPlugin :
    FlutterPlugin,
    ActivityAware,
    SnapGalleryHostApi,
    PluginRegistry.ActivityResultListener,
    PluginRegistry.RequestPermissionsResultListener {

    private var context: Context? = null
    private var flutterApi: SnapGalleryFlutterApi? = null
    private var binding: ActivityPluginBinding? = null
    private val activity: Activity? get() = binding?.activity

    private val main = Handler(Looper.getMainLooper())
    private var executor: ExecutorService? = null
    private val tasks = ConcurrentHashMap<String, CancelToken>()

    private var repository: MediaStoreRepository? = null
    private var thumbnails: ThumbnailProvider? = null
    private var describer: MediaDescriber? = null
    private var permissions: PermissionManager? = null
    private var observer: LibraryObserver? = null

    private var pendingPermission: PendingPermission? = null
    private var pendingPick: PendingPick? = null
    private var pendingCamera: PendingCamera? = null

    private class PendingPermission(
        val type: PickMediaTypeMessage,
        val callback: (Result<PermissionStatusMessage>) -> Unit,
    )

    private class PendingPick(
        val options: SystemPickerMessage,
        val callback: (Result<List<PickedMediaMessage>?>) -> Unit,
    )

    private class PendingCamera(
        val file: File,
        val callback: (Result<PickedMediaMessage?>) -> Unit,
    )

    // ------------------------------------------------------------ lifecycle

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val app = binding.applicationContext
        context = app
        repository = MediaStoreRepository(app).also { repo ->
            thumbnails = ThumbnailProvider(app, repo)
        }
        describer = MediaDescriber(app)
        permissions = PermissionManager(app)
        flutterApi = SnapGalleryFlutterApi(binding.binaryMessenger)
        observer = LibraryObserver(app) {
            flutterApi?.onLibraryChanged { /* fire and forget */ }
        }
        executor = Executors.newFixedThreadPool(THREADS)
        SnapGalleryHostApi.setUp(binding.binaryMessenger, this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        SnapGalleryHostApi.setUp(binding.binaryMessenger, null)
        observer?.stop()
        tasks.values.forEach { it.cancel() }
        tasks.clear()
        executor?.shutdownNow()
        executor = null
        failPending(snapError("cancelled", "Plugin detached from engine."))
        flutterApi = null
        context = null
        repository = null
        thumbnails = null
        describer = null
        permissions = null
        observer = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) = attach(binding)

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        attach(binding)

    override fun onDetachedFromActivityForConfigChanges() = detach()

    override fun onDetachedFromActivity() {
        detach()
        // The activity is gone for good: nothing can deliver these results.
        failPending(snapError("cancelled", "Activity was destroyed."))
    }

    private fun attach(b: ActivityPluginBinding) {
        binding = b
        b.addActivityResultListener(this)
        b.addRequestPermissionsResultListener(this)
    }

    private fun detach() {
        binding?.removeActivityResultListener(this)
        binding?.removeRequestPermissionsResultListener(this)
        binding = null
    }

    private fun failPending(error: Throwable) {
        pendingPermission?.callback?.invoke(Result.failure(error))
        pendingPermission = null
        pendingPick?.callback?.invoke(Result.failure(error))
        pendingPick = null
        pendingCamera?.callback?.invoke(Result.failure(error))
        pendingCamera = null
    }

    // ------------------------------------------------------------- helpers

    private fun mapError(e: Throwable): Throwable = when (e) {
        is FlutterError -> e
        is android.os.OperationCanceledException -> snapError("cancelled", "Request was cancelled.")
        is java.util.concurrent.CancellationException -> snapError("cancelled", "Request was cancelled.")
        is SecurityException -> snapError("permission_denied", e.message ?: "Permission denied.")
        is java.io.FileNotFoundException -> snapError("asset_not_found", e.message ?: "Not found.")
        else -> snapError("unknown", "${e.javaClass.simpleName}: ${e.message}", e.stackTraceToString())
    }

    private fun <T> background(
        requestId: String?,
        callback: (Result<T>) -> Unit,
        work: (CancelToken) -> T,
    ) {
        val pool = executor
        if (pool == null) {
            callback(Result.failure(snapError("unavailable", "Plugin is not attached.")))
            return
        }
        val token = CancelToken()
        if (requestId != null) tasks[requestId] = token
        try {
            pool.execute {
                val result: Result<T> = try {
                    token.throwIfCancelled()
                    Result.success(work(token))
                } catch (e: Throwable) {
                    Result.failure(mapError(e))
                }
                if (requestId != null) tasks.remove(requestId)
                main.post { callback(result) }
            }
        } catch (e: java.util.concurrent.RejectedExecutionException) {
            if (requestId != null) tasks.remove(requestId)
            callback(Result.failure(snapError("cancelled", "Plugin is shutting down.")))
        }
    }

    private fun requireAccess(type: PickMediaTypeMessage) {
        val status = permissions?.status(type)
        if (status != PermissionStatusMessage.GRANTED && status != PermissionStatusMessage.LIMITED) {
            throw snapError("permission_denied", "Media permission is ${status?.name ?: "unavailable"}.")
        }
    }

    // --------------------------------------------------------- permissions

    override fun getPermissionStatus(
        request: PermissionRequestMessage,
        callback: (Result<PermissionStatusMessage>) -> Unit,
    ) {
        val p = permissions
        if (p == null) {
            callback(Result.success(PermissionStatusMessage.UNAVAILABLE))
            return
        }
        callback(Result.success(p.status(request.mediaType)))
    }

    override fun requestPermission(
        request: PermissionRequestMessage,
        callback: (Result<PermissionStatusMessage>) -> Unit,
    ) = askForPermission(request.mediaType, onlyIfNeeded = true, callback = callback)

    override fun manageLimitedAccess(
        request: PermissionRequestMessage,
        callback: (Result<PermissionStatusMessage>) -> Unit,
    ) = askForPermission(request.mediaType, onlyIfNeeded = false, callback = callback)

    private fun askForPermission(
        type: PickMediaTypeMessage,
        onlyIfNeeded: Boolean,
        callback: (Result<PermissionStatusMessage>) -> Unit,
    ) {
        val p = permissions ?: return callback(Result.failure(snapError("unavailable", "Not attached.")))
        val current = p.status(type)
        if (onlyIfNeeded && current == PermissionStatusMessage.GRANTED) {
            return callback(Result.success(current))
        }
        val act = activity
            ?: return callback(Result.failure(snapError("unavailable", "No foreground activity.")))
        if (pendingPermission != null) {
            return callback(Result.failure(snapError("unavailable", "A permission request is already active.")))
        }
        pendingPermission = PendingPermission(type, callback)
        p.request(act, type, REQ_PERMISSION)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQ_PERMISSION) return false
        val pending = pendingPermission ?: return true
        pendingPermission = null
        val manager = this.permissions
        if (manager == null) {
            pending.callback(Result.failure(snapError("unavailable", "Not attached.")))
            return true
        }
        manager.markAsked()
        pending.callback(Result.success(manager.status(pending.type)))
        return true
    }

    override fun openAppSettings(callback: (Result<Unit>) -> Unit) {
        val ctx = activity ?: context
            ?: return callback(Result.failure(snapError("unavailable", "Not attached.")))
        try {
            val intent = Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", ctx.packageName, null),
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            ctx.startActivity(intent)
            callback(Result.success(Unit))
        } catch (e: ActivityNotFoundException) {
            callback(Result.failure(snapError("unavailable", "Settings cannot be opened: ${e.message}")))
        }
    }

    // ------------------------------------------------------------- queries

    override fun queryAlbums(
        query: AlbumQueryMessage,
        callback: (Result<List<AlbumMessage>>) -> Unit,
    ) {
        val repo = repository ?: return callback(Result.failure(snapError("unavailable", "Not attached.")))
        background(null, callback) { token ->
            requireAccess(query.mediaType)
            val albums = repo.queryAlbums(query.mediaType, token)
            main.post { observer?.start() }
            albums
        }
    }

    override fun queryAssets(
        query: QueryMessage,
        callback: (Result<MediaPageMessage>) -> Unit,
    ) {
        val repo = repository ?: return callback(Result.failure(snapError("unavailable", "Not attached.")))
        background(query.requestId, callback) { token ->
            requireAccess(query.mediaType)
            val page = repo.queryAssets(query, token)
            main.post { observer?.start() }
            page
        }
    }

    override fun loadThumbnail(
        request: ThumbnailRequestMessage,
        callback: (Result<ByteArray?>) -> Unit,
    ) {
        val provider = thumbnails ?: return callback(Result.failure(snapError("unavailable", "Not attached.")))
        background(request.requestId, callback) { token ->
            provider.load(request.assetId, request.width.toInt(), request.height.toInt(), token)
        }
    }

    override fun loadSelectedMedia(
        request: LoadSelectedMessage,
        callback: (Result<List<PickedMediaMessage>>) -> Unit,
    ) {
        val repo = repository ?: return callback(Result.failure(snapError("unavailable", "Not attached.")))
        background(null, callback) { token -> repo.loadPicked(request.assetIds, token) }
    }

    override fun exportToCache(
        request: ExportMessage,
        callback: (Result<List<PickedMediaMessage>>) -> Unit,
    ) {
        val d = describer ?: return callback(Result.failure(snapError("unavailable", "Not attached.")))
        background(null, callback) { token -> d.export(request.uris, token) }
    }

    override fun cancelRequests(requestIds: List<String>, callback: (Result<Unit>) -> Unit) {
        requestIds.forEach { tasks[it]?.cancel() }
        callback(Result.success(Unit))
    }

    override fun clearExportCache(callback: (Result<Unit>) -> Unit) {
        val d = describer ?: return callback(Result.success(Unit))
        background(null, callback) { d.clearCaches() }
    }

    // --------------------------------------------------------- system picker

    override fun openSystemPicker(
        options: SystemPickerMessage,
        callback: (Result<List<PickedMediaMessage>?>) -> Unit,
    ) {
        val act = activity
            ?: return callback(Result.failure(snapError("unavailable", "No foreground activity.")))
        if (pendingPick != null) {
            return callback(Result.failure(snapError("unavailable", "A picker is already open.")))
        }
        val multiple = options.allowMultiple && options.maxCount > 1
        pendingPick = PendingPick(options, callback)
        try {
            val intent = if (SystemPickerIntents.isPhotoPickerAvailable()) {
                SystemPickerIntents.photoPicker(options.mediaType, multiple, options.maxCount.toInt())
            } else {
                SystemPickerIntents.documentPicker(options.mediaType, multiple)
            }
            act.startActivityForResult(intent, REQ_PICK)
        } catch (e: ActivityNotFoundException) {
            try {
                act.startActivityForResult(
                    SystemPickerIntents.documentPicker(options.mediaType, multiple), REQ_PICK,
                )
            } catch (e2: ActivityNotFoundException) {
                pendingPick = null
                callback(Result.failure(snapError("unavailable", "No picker is available: ${e2.message}")))
            }
        }
    }

    private fun handlePickResult(resultCode: Int, data: Intent?) {
        val pending = pendingPick ?: return
        pendingPick = null
        if (resultCode != Activity.RESULT_OK || data == null) {
            pending.callback(Result.success(null))
            return
        }
        val uris = ArrayList<Uri>()
        val clip = data.clipData
        if (clip != null) {
            for (i in 0 until clip.itemCount) clip.getItemAt(i).uri?.let { uris.add(it) }
        } else {
            data.data?.let { uris.add(it) }
        }
        val limit = if (pending.options.allowMultiple) pending.options.maxCount.toInt().coerceAtLeast(1) else 1
        val selected = uris.take(limit)
        val d = describer
        if (d == null) {
            pending.callback(Result.failure(snapError("unavailable", "Not attached.")))
            return
        }
        background<List<PickedMediaMessage>?>(null, pending.callback) { token ->
            if (pending.options.copyToCache) {
                d.export(selected.map { it.toString() }, token).mapIndexed { i, m ->
                    m.copy(id = d.idFor(selected[i]))
                }
            } else {
                selected.map { d.describe(it) }
            }
        }
    }

    // ---------------------------------------------------------------- camera

    override fun openCamera(
        options: CameraMessage,
        callback: (Result<PickedMediaMessage?>) -> Unit,
    ) {
        val act = activity
            ?: return callback(Result.failure(snapError("unavailable", "No foreground activity.")))
        val d = describer ?: return callback(Result.failure(snapError("unavailable", "Not attached.")))
        if (pendingCamera != null) {
            return callback(Result.failure(snapError("unavailable", "The camera is already open.")))
        }
        val stamp = SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(Date())
        val file = File(d.cameraDir, (if (options.captureVideo) "VID_$stamp.mp4" else "IMG_$stamp.jpg"))
        try {
            file.parentFile?.mkdirs()
            val uri = FileProvider.getUriForFile(act, "${act.packageName}.snapgallery.fileprovider", file)
            val intent = Intent(
                if (options.captureVideo) android.provider.MediaStore.ACTION_VIDEO_CAPTURE
                else android.provider.MediaStore.ACTION_IMAGE_CAPTURE,
            ).putExtra(android.provider.MediaStore.EXTRA_OUTPUT, uri)
                .addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
            if (options.preferFrontCamera) {
                // Widely honoured hints; not part of the official contract.
                intent.putExtra("android.intent.extras.CAMERA_FACING", 1)
                intent.putExtra("android.intent.extra.USE_FRONT_CAMERA", true)
            }
            pendingCamera = PendingCamera(file, callback)
            act.startActivityForResult(intent, REQ_CAMERA)
        } catch (e: ActivityNotFoundException) {
            pendingCamera = null
            callback(Result.failure(snapError("camera_unavailable", "No camera app is available.")))
        } catch (e: IllegalArgumentException) {
            pendingCamera = null
            callback(Result.failure(snapError("unknown", "Camera file provider misconfigured: ${e.message}")))
        }
    }

    private fun handleCameraResult(resultCode: Int) {
        val pending = pendingCamera ?: return
        pendingCamera = null
        val file = pending.file
        if (resultCode != Activity.RESULT_OK || !file.exists() || file.length() == 0L) {
            file.delete()
            pending.callback(Result.success(null))
            return
        }
        val d = describer
        if (d == null) {
            pending.callback(Result.failure(snapError("unavailable", "Not attached.")))
            return
        }
        background<PickedMediaMessage?>(null, pending.callback) {
            d.describe(
                Uri.fromFile(file),
                path = file.absolutePath,
                isTemporary = true,
                idOverride = "camera:${file.name}",
            )
        }
    }

    // ------------------------------------------------------ activity results

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean =
        when (requestCode) {
            REQ_PICK -> {
                handlePickResult(resultCode, data)
                true
            }
            REQ_CAMERA -> {
                handleCameraResult(resultCode)
                true
            }
            else -> false
        }

    private companion object {
        const val THREADS = 3
        const val REQ_PERMISSION = 0x5A01
        const val REQ_PICK = 0x5A02
        const val REQ_CAMERA = 0x5A03
    }
}
