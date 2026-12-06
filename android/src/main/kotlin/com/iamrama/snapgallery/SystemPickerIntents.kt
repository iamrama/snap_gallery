package com.iamrama.snapgallery

import android.content.Intent
import android.os.Build
import android.os.ext.SdkExtensions
import android.provider.MediaStore

/** Builds the intents for the Android Photo Picker (with a documents fallback). */
internal object SystemPickerIntents {
    /** Whether the Photo Picker is provided by the OS (Android 13+, or R/S/T extensions). */
    fun isPhotoPickerAvailable(): Boolean = when {
        Build.VERSION.SDK_INT >= 33 -> true
        Build.VERSION.SDK_INT >= 30 ->
            SdkExtensions.getExtensionVersion(Build.VERSION_CODES.R) >= 2
        else -> false
    }

    fun photoPicker(type: PickMediaTypeMessage, multiple: Boolean, maxCount: Int): Intent {
        val intent = Intent(MediaStore.ACTION_PICK_IMAGES)
        when (type) {
            PickMediaTypeMessage.IMAGES -> intent.type = "image/*"
            PickMediaTypeMessage.VIDEOS -> intent.type = "video/*"
            PickMediaTypeMessage.IMAGES_AND_VIDEOS -> Unit
        }
        if (multiple && maxCount > 1) {
            val limit = if (Build.VERSION.SDK_INT >= 33) MediaStore.getPickImagesMaxLimit() else 100
            intent.putExtra(MediaStore.EXTRA_PICK_IMAGES_MAX, maxCount.coerceAtMost(limit))
        }
        return intent
    }

    /** Storage Access Framework fallback for devices without a Photo Picker. */
    fun documentPicker(type: PickMediaTypeMessage, multiple: Boolean): Intent {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
        when (type) {
            PickMediaTypeMessage.IMAGES -> intent.type = "image/*"
            PickMediaTypeMessage.VIDEOS -> intent.type = "video/*"
            PickMediaTypeMessage.IMAGES_AND_VIDEOS -> {
                intent.type = "*/*"
                intent.putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("image/*", "video/*"))
            }
        }
        if (multiple) intent.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        return intent
    }
}
