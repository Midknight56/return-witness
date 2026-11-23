package com.midknightltd.returnwitness.ui

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import com.midknightltd.returnwitness.data.Core
import com.midknightltd.returnwitness.data.readEvidence
import java.io.ByteArrayOutputStream
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

internal data class RentalPhoto(val bitmap: Bitmap, val jpeg: ByteArray)

@Composable
internal fun rememberRentalCamera(onResult: (RentalPhoto?) -> Unit): () -> Unit {
    val context = LocalContext.current
    val result by rememberUpdatedState(onResult)
    val scope = rememberCoroutineScope()
    var path by rememberSaveable { mutableStateOf<String?>(null) }
    val camera = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { captured ->
        val file = path?.let(::File)
        path = null
        scope.launch {
            val photo = withContext(Dispatchers.IO) {
                try {
                    if (captured && file != null) decodeCamera(file) else null
                } finally {
                    file?.delete()
                }
            }
            result(photo)
        }
    }
    return runCamera@{
        if (path != null) return@runCamera
        val directory = File(context.cacheDir, "export").apply { mkdirs() }
        val file = runCatching { File.createTempFile("rw-camera-", ".jpg", directory) }.getOrNull()
        if (file == null) {
            result(null)
            return@runCamera
        }
        path = file.path
        if (runCatching { camera.launch(FileProvider.getUriForFile(context, "${context.packageName}.copies", file)) }.isFailure) {
            file.delete()
            path = null
            result(null)
        }
    }
}

private fun decodeCamera(file: File): RentalPhoto? = runCatching {
    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeFile(file.path, bounds)
    var sample = 1
    while (maxOf(bounds.outWidth, bounds.outHeight) / sample > 2000) sample *= 2
    val bitmap = BitmapFactory.decodeFile(file.path, BitmapFactory.Options().apply { inSampleSize = sample })
        ?: return null
    val orientation = runCatching {
        ExifInterface(file.path).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
    }.getOrDefault(ExifInterface.ORIENTATION_NORMAL)
    val matrix = Matrix().apply {
        when (orientation) {
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> setScale(-1f, 1f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> setScale(1f, -1f)
            ExifInterface.ORIENTATION_ROTATE_90 -> setRotate(90f)
            ExifInterface.ORIENTATION_ROTATE_180 -> setRotate(180f)
            ExifInterface.ORIENTATION_ROTATE_270 -> setRotate(270f)
            ExifInterface.ORIENTATION_TRANSPOSE -> { setRotate(90f); postScale(-1f, 1f) }
            ExifInterface.ORIENTATION_TRANSVERSE -> { setRotate(270f); postScale(-1f, 1f) }
        }
    }
    val upright = if (matrix.isIdentity) bitmap else
        Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true).also {
            if (it !== bitmap) bitmap.recycle()
        }
    val bytes = ByteArrayOutputStream().use { stream ->
        if (!upright.compress(Bitmap.CompressFormat.JPEG, 85, stream)) return null
        stream.toByteArray()
    }
    RentalPhoto(upright, bytes)
}.getOrNull()

@Composable
internal fun StoredPicture(core: Core, id: String?, description: String, missing: String? = null, zoom: Boolean = false) {
    val photo by produceState<Bitmap?>(null, id) {
        value = withContext(Dispatchers.IO) {
            core.readEvidence(id)?.let { BitmapFactory.decodeByteArray(it, 0, it.size) }
        }
    }
    val bmp = photo
    if (bmp != null) Picture(bmp, description, zoom)
    else if (missing != null) RwText(missing)
}

@Composable
internal fun Picture(bitmap: Bitmap, description: String, zoom: Boolean = false) {
    Image(bitmap.asImageBitmap(), description, Modifier.fillMaxWidth().heightIn(max = if (zoom) 420.dp else 224.dp))
}
