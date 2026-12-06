package com.iamrama.snapgallery

import androidx.core.content.FileProvider

/**
 * Dedicated provider subclass so the plugin never collides with another
 * plugin's `androidx.core.content.FileProvider` declaration.
 */
class SnapGalleryFileProvider : FileProvider()
