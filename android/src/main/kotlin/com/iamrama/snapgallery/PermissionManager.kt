package com.iamrama.snapgallery

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build

/**
 * Maps the Android runtime-permission model onto the normalised
 * [PermissionStatusMessage] states.
 *
 * - Android 12L and earlier: READ_EXTERNAL_STORAGE
 * - Android 13: READ_MEDIA_IMAGES / READ_MEDIA_VIDEO (only what is needed)
 * - Android 14+: additionally READ_MEDIA_VISUAL_USER_SELECTED for partial
 *   ("limited") access
 */
internal class PermissionManager(private val context: Context) {
    private val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** Full-access permissions needed for [type]. */
    fun fullPermissions(type: PickMediaTypeMessage): List<String> {
        if (Build.VERSION.SDK_INT >= 33) {
            return when (type) {
                PickMediaTypeMessage.IMAGES -> listOf(Manifest.permission.READ_MEDIA_IMAGES)
                PickMediaTypeMessage.VIDEOS -> listOf(Manifest.permission.READ_MEDIA_VIDEO)
                PickMediaTypeMessage.IMAGES_AND_VIDEOS -> listOf(
                    Manifest.permission.READ_MEDIA_IMAGES,
                    Manifest.permission.READ_MEDIA_VIDEO,
                )
            }
        }
        return listOf(Manifest.permission.READ_EXTERNAL_STORAGE)
    }

    /** Permissions to pass to `requestPermissions`. */
    fun requestPermissions(type: PickMediaTypeMessage): Array<String> {
        val list = fullPermissions(type).toMutableList()
        if (Build.VERSION.SDK_INT >= 34) {
            list.add(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED)
        }
        return list.toTypedArray()
    }

    private fun isGranted(permission: String): Boolean =
        context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    /** Current normalised status. */
    fun status(type: PickMediaTypeMessage): PermissionStatusMessage {
        if (fullPermissions(type).all { isGranted(it) }) return PermissionStatusMessage.GRANTED
        if (Build.VERSION.SDK_INT >= 34 &&
            isGranted(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED)
        ) {
            return PermissionStatusMessage.LIMITED
        }
        return if (prefs.getBoolean(KEY_ASKED, false)) {
            PermissionStatusMessage.DENIED
        } else {
            PermissionStatusMessage.NOT_DETERMINED
        }
    }

    /** Records that the system dialog has been shown at least once. */
    fun markAsked() {
        prefs.edit().putBoolean(KEY_ASKED, true).apply()
    }

    /** Asks the system for the permissions. */
    fun request(activity: Activity, type: PickMediaTypeMessage, requestCode: Int) {
        activity.requestPermissions(requestPermissions(type), requestCode)
    }

    private companion object {
        const val PREFS = "snap_gallery_prefs"
        const val KEY_ASKED = "media_permission_asked"
    }
}
