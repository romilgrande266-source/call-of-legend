package com.callofheroes.photopicker

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.provider.MediaStore
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot
import java.io.File

class CallOfLegendsPhotoPicker(godot: Godot) : GodotPlugin(godot) {

    private val requestPick = 7301

    /** Longest side of the copied picture. The avatar is 256 px, so this keeps plenty of detail. */
    private val maxSide = 1024

    override fun getPluginName(): String = "CallOfLegendsPhotoPicker"

    override fun getPluginSignals(): Set<SignalInfo> = setOf(
        SignalInfo("avatar_picked", String::class.java),
        SignalInfo("avatar_failed", String::class.java),
    )

    /** Opens the system photo picker. The result arrives as the avatar_picked signal with the copied file path. */
    @UsedByGodot
    fun pickImage() {
        val act: Activity = activity ?: return
        val photoPicker = Intent(MediaStore.ACTION_PICK_IMAGES).apply { type = "image/*" }
        try {
            act.startActivityForResult(photoPicker, requestPick)
        } catch (e: ActivityNotFoundException) {
            // Phones without the photo picker get the normal file chooser instead.
            val fallback = Intent(Intent.ACTION_GET_CONTENT).apply {
                type = "image/*"
                addCategory(Intent.CATEGORY_OPENABLE)
            }
            act.startActivityForResult(fallback, requestPick)
        }
    }

    override fun onMainActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != requestPick) return
        if (resultCode != Activity.RESULT_OK) return
        val uri: Uri = data?.data ?: return
        val act = activity ?: return
        try {
            val bitmap = decodeSmall(act, uri) ?: throw IllegalStateException("cannot open the picked image")
            // Always PNG at the reduced size: Godot reads it back and crops it to the avatar square.
            val out = File(act.filesDir, "avatar_pick.png")
            out.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
            bitmap.recycle()
            emitSignal("avatar_picked", out.absolutePath)
        } catch (e: Exception) {
            emitSignal("avatar_failed", e.message ?: "copy failed")
        }
    }

    /**
     * Decodes the picked image at a reduced size, so a full-resolution camera photo loads fast
     * instead of being decoded at full size on the game's main thread.
     */
    private fun decodeSmall(act: Activity, uri: Uri): Bitmap? {
        val boundsStream = act.contentResolver.openInputStream(uri) ?: return null
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        boundsStream.use { BitmapFactory.decodeStream(it, null, bounds) }
        val longest = maxOf(bounds.outWidth, bounds.outHeight)
        val opts = BitmapFactory.Options().apply {
            inSampleSize = maxOf(1, longest / maxSide)
        }
        val pixelStream = act.contentResolver.openInputStream(uri) ?: return null
        return pixelStream.use { BitmapFactory.decodeStream(it, null, opts) }
    }
}
