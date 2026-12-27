package com.onbir.kavaid

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.UriMatcher
import android.content.res.AssetFileDescriptor
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.util.Log
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException

/**
 * Kullanıcının çıkartma paketini WhatsApp'a verir. Paketi Dart tarafı yazar
 * (lib/features/sticker/sticker_pack.dart): files/cikartma/pack.json ve resimler.
 *
 * Çıkartmalar bilerek sessizdir: sesli çıkartmaya dokununca WhatsApp yalnız sesi çalıyor.
 *
 * Yol ve sütun adları WhatsApp'ındır, değiştirilmemeli:
 * https://github.com/WhatsApp/stickers/tree/main/Android
 */
class StickerContentProvider : ContentProvider() {
    companion object {
        fun authority(context: Context) = "${context.packageName}.stickercontentprovider"

        // Çıkartmaya dokunan kişinin gördüğü pencerede "paketi görüntüle" satırı bu bağlantıyı açar.
        // Paket o telefonda yüklüyse (yani gönderenin kendisinde) WhatsApp mağazayı değil paketi açar.
        // WhatsApp yalnız play.google.com ve itunes.apple.com adreslerini kabul edeceğini yazıyor.
        private const val STORE_LINK = "https://play.google.com/store/apps/details?id=com.onbir.kavaid"
        private const val APPLE_LINK = "https://itunes.apple.com/app/id6749201928"
        private const val SITE = "https://kavaid.app"
        private const val TRAY = "tray.png"

        private const val ALL_PACKS = 1
        private const val ONE_PACK = 2
        private const val STICKERS = 3
        private const val FILE = 4
    }

    private lateinit var folder: File
    private lateinit var matcher: UriMatcher

    override fun onCreate(): Boolean {
        val context = context ?: return false
        folder = File(context.filesDir, "cikartma")
        matcher = UriMatcher(UriMatcher.NO_MATCH).apply {
            val authority = authority(context)
            addURI(authority, "metadata", ALL_PACKS)
            addURI(authority, "metadata/*", ONE_PACK)
            addURI(authority, "stickers/*", STICKERS)
            addURI(authority, "stickers_asset/*/*", FILE)
        }
        return true
    }

    /** [id] verilirse yalnız o adlı paket. */
    private fun pack(id: String? = null): JSONObject? {
        val file = File(folder, "pack.json")
        if (!file.exists()) return null
        return JSONObject(file.readText()).takeIf { id == null || it.getString("id") == id }
    }

    private fun stickers(pack: JSONObject): List<JSONObject> {
        val array = pack.getJSONArray("stickers")
        return (0 until array.length()).map { array.getJSONObject(it) }
    }

    override fun query(uri: Uri, projection: Array<String>?, selection: String?, args: Array<String>?, order: String?): Cursor {
        log("sorgu", uri)
        return when (matcher.match(uri)) {
            ALL_PACKS -> packCursor(pack())
            ONE_PACK -> packCursor(pack(uri.lastPathSegment))
            STICKERS -> stickerCursor(pack(uri.lastPathSegment))
            else -> throw IllegalArgumentException("Bilinmeyen adres: $uri")
        }
    }

    private fun packCursor(pack: JSONObject?) = MatrixCursor(
        arrayOf(
            "sticker_pack_identifier", "sticker_pack_name", "sticker_pack_publisher", "sticker_pack_icon",
            "android_play_store_link", "ios_app_download_link", "sticker_pack_publisher_email",
            "sticker_pack_publisher_website", "sticker_pack_privacy_policy_website",
            "sticker_pack_license_agreement_website", "image_data_version",
            "whatsapp_will_not_cache_stickers", "animated_sticker_pack",
        )
    ).apply {
        if (pack == null) return@apply
        addRow(
            arrayOf<Any>(
                pack.getString("id"), pack.getString("name"), "Kavaid", TRAY,
                STORE_LINK, APPLE_LINK, "", SITE, "", "", pack.getInt("version").toString(), 0, 0,
            )
        )
    }

    private fun stickerCursor(pack: JSONObject?) = MatrixCursor(
        arrayOf("sticker_file_name", "sticker_emoji", "sticker_accessibility_text")
    ).apply {
        if (pack == null) return@apply
        for (s in stickers(pack)) addRow(arrayOf<Any>(s.getString("file"), s.getString("emoji"), s.getString("text")))
    }

    /** Yalnız paketin kendi dosyaları verilir; adresle başka bir dosyaya ulaşılamaz. */
    override fun openAssetFile(uri: Uri, mode: String): AssetFileDescriptor {
        log("dosya", uri)
        if (matcher.match(uri) != FILE) throw FileNotFoundException(uri.toString())
        val (_, packId, name) = uri.pathSegments
        val pack = pack(packId) ?: throw FileNotFoundException(uri.toString())
        if (name != TRAY && stickers(pack).none { it.getString("file") == name }) throw FileNotFoundException(uri.toString())
        val file = File(folder, name)
        return AssetFileDescriptor(ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY), 0, file.length())
    }

    override fun getType(uri: Uri): String? {
        val vendor = "vnd.${authority(context!!)}"
        return when (matcher.match(uri)) {
            ALL_PACKS -> "vnd.android.cursor.dir/$vendor.metadata"
            ONE_PACK -> "vnd.android.cursor.item/$vendor.metadata"
            STICKERS -> "vnd.android.cursor.dir/$vendor.stickers"
            FILE -> if (uri.lastPathSegment == TRAY) "image/png" else "image/webp"
            else -> null
        }
    }

    /** WhatsApp'ın paketi okuyup okumadığını görmek için: adb shell setprop log.tag.KavaidSticker DEBUG */
    private fun log(what: String, uri: Uri) {
        if (Log.isLoggable(StickerBridge.TAG, Log.DEBUG)) Log.d(StickerBridge.TAG, "$what ${uri.path}")
    }

    override fun insert(uri: Uri, values: ContentValues?): Uri? = throw UnsupportedOperationException()
    override fun delete(uri: Uri, selection: String?, args: Array<String>?): Int = throw UnsupportedOperationException()
    override fun update(uri: Uri, values: ContentValues?, selection: String?, args: Array<String>?): Int =
        throw UnsupportedOperationException()
}
