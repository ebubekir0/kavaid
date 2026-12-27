package com.onbir.kavaid

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import kotlin.concurrent.thread

/**
 * Çıkartmaların Android tarafı (Dart: lib/features/sticker/sticker_pack.dart): resmi WebP yapar,
 * WhatsApp'ın "paketi ekle" penceresini açar. Paketi WhatsApp StickerContentProvider'dan okur.
 *
 * WhatsApp'ın SEND_STICKER ekranı tek çıkartmayı doğrudan sohbete alıyor ama yalnız kendi listesindeki
 * uygulamalardan; Kavaid o listede değil, denemeye gerek yok.
 */
class StickerBridge(private val activity: Activity, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    companion object {
        const val TAG = "KavaidSticker"
        private const val REQUEST = 4207
        private val WHATSAPP = listOf("com.whatsapp", "com.whatsapp.w4b")

        /** WhatsApp'ın ölçüsü: 512 x 512, hareketsiz çıkartma en çok 100 KB. */
        private const val SIZE = 512
        private const val MAX_BYTES = 100 * 1024
    }

    private var adding: MethodChannel.Result? = null

    init {
        MethodChannel(messenger, "kavaid/stickers").setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "state" -> inBackground(result) {
                val pack = call.argument<String>("pack")!!
                mapOf("installed" to installed().isNotEmpty(), "added" to (addedTo(pack) != null))
            }
            "webp" -> inBackground(result) { webp(call.arguments as ByteArray) }
            "add" -> add(call.argument("pack")!!, call.argument("name")!!, result)
            "open" -> open(call.argument("pack")!!, result)
            else -> result.notImplemented()
        }
    }

    private fun inBackground(result: MethodChannel.Result, work: () -> Any) {
        thread {
            try {
                val value = work()
                activity.runOnUiThread { result.success(value) }
            } catch (e: Exception) {
                activity.runOnUiThread { fail(e, result) }
            }
        }
    }

    private fun fail(e: Exception, result: MethodChannel.Result) {
        Log.e(TAG, "Çıkartma işi başarısız", e)
        result.error("sticker", e.message, null)
    }

    private fun installed() = WHATSAPP.filter { activity.packageManager.getLaunchIntentForPackage(it) != null }

    /** Paketin eklendiği WhatsApp; eklenmemişse null. */
    private fun addedTo(pack: String) = installed().firstOrNull { app ->
        val uri = Uri.Builder().scheme("content").authority("$app.provider.sticker_whitelist_check").appendPath("is_whitelisted")
            .appendQueryParameter("authority", StickerContentProvider.authority(activity))
            .appendQueryParameter("identifier", pack).build()
        activity.contentResolver.query(uri, null, null, null, null)?.use {
            it.moveToFirst() && it.getInt(it.getColumnIndexOrThrow("result")) == 1
        } ?: false
    }

    /** Flutter'ın ham pikselleri Android bitmap'iyle aynı düzendedir (RGBA, saydamlıkla çarpılmış). */
    private fun webp(rgba: ByteArray): ByteArray {
        val bitmap = Bitmap.createBitmap(SIZE, SIZE, Bitmap.Config.ARGB_8888)
        bitmap.copyPixelsFromBuffer(ByteBuffer.wrap(rgba))
        @Suppress("DEPRECATION")
        val format = if (Build.VERSION.SDK_INT >= 30) Bitmap.CompressFormat.WEBP_LOSSY else Bitmap.CompressFormat.WEBP
        try {
            for (quality in listOf(95, 75, 50)) {
                val out = ByteArrayOutputStream(MAX_BYTES)
                bitmap.compress(format, quality, out)
                if (out.size() <= MAX_BYTES) return out.toByteArray()
            }
            error("Çıkartma 100 KB sınırına sığmadı")
        } finally {
            bitmap.recycle()
        }
    }

    private fun add(pack: String, name: String, result: MethodChannel.Result) {
        val intent = Intent("com.whatsapp.intent.action.ENABLE_STICKER_PACK")
            .putExtra("sticker_pack_id", pack)
            .putExtra("sticker_pack_authority", StickerContentProvider.authority(activity))
            .putExtra("sticker_pack_name", name)
            // Paket hangisindeyse orada güncellenir; iki WhatsApp da varsa ilk seferde Android sorar.
            .setPackage(addedTo(pack) ?: installed().singleOrNull())
        try {
            activity.startActivityForResult(intent, REQUEST)
            adding = result
        } catch (e: Exception) {
            fail(e, result)
        }
    }

    private fun open(pack: String, result: MethodChannel.Result) {
        val app = addedTo(pack) ?: installed().firstOrNull()
        app?.let(activity.packageManager::getLaunchIntentForPackage)?.let(activity::startActivity)
        result.success(null)
    }

    /** MainActivity.onActivityResult buraya iletir. */
    fun onActivityResult(request: Int, code: Int, data: Intent?): Boolean {
        if (request != REQUEST) return false
        val problem = data?.getStringExtra("validation_error")
        if (problem != null) {
            Log.e(TAG, "WhatsApp paketi kabul etmedi: $problem")
            adding?.error("rejected", problem, null)
        } else {
            adding?.success(code == Activity.RESULT_OK)
        }
        adding = null
        return true
    }
}
