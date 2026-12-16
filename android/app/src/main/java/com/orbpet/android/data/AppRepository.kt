package com.orbpet.android.data

import android.content.Context
import android.graphics.BitmapFactory
import com.orbpet.android.core.CoreConstants
import com.orbpet.android.core.ExternalSkinPackMeta
import com.orbpet.android.core.SkinLoader
import com.orbpet.android.core.SkinRegistry
import com.orbpet.android.core.SkinSpec
import com.orbpet.android.core.SkinZipImporter
import com.orbpet.android.core.UserSettings
import com.orbpet.android.core.ZipImportResult
import java.io.File
import java.io.InputStream

class AppRepository(private val context: Context) {
    val configFile: File = File(context.filesDir, "config.json")
    val externalSkinsDir: File = File(context.filesDir, "Skins").apply { mkdirs() }

    private val imageDimensionReader: (File) -> Pair<Int, Int>? = { file ->
        val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.absolutePath, opts)
        if (opts.outWidth > 0 && opts.outHeight > 0) Pair(opts.outWidth, opts.outHeight) else null
    }

    @Synchronized
    fun loadSettings(nowMs: Long = System.currentTimeMillis()): UserSettings {
        return UserSettings.load(configFile, nowMs)
    }

    @Synchronized
    fun saveSettings(settings: UserSettings) {
        UserSettings.save(configFile, settings)
    }

    @Synchronized
    fun loadRegistry(): SkinRegistry {
        val catalogJson = context.assets.open("sprites/catalog.json").bufferedReader(Charsets.UTF_8).use {
            it.readText()
        }
        return SkinLoader.loadRegistry(
            catalogJson = catalogJson,
            assetExists = { rel -> assetExists(rel) },
            externalSkinsDir = externalSkinsDir,
            imageDimensionReader = imageDimensionReader
        )
    }

    @Synchronized
    fun resolveActiveSkin(registry: SkinRegistry, skinId: String): SkinSpec {
        return registry.byId[skinId]
            ?: registry.byId[CoreConstants.DEFAULT_BUILT_IN_SKIN_ID]
            ?: registry.builtInSkins.first()
    }

    @Synchronized
    fun importSkinZip(inputStream: InputStream, suggestedName: String?): ZipImportResult {
        return SkinZipImporter.importZip(
            zipStream = inputStream,
            destSkinsDir = externalSkinsDir,
            suggestedName = suggestedName,
            imageDimensionReader = imageDimensionReader
        )
    }

    @Synchronized
    fun deleteExternalPack(pack: ExternalSkinPackMeta): Boolean {
        val dir = File(pack.dirPath)
        val ok = dir.exists() && dir.canonicalPath.startsWith(externalSkinsDir.canonicalPath) && dir.deleteRecursively()
        if (ok) {
            ensureValidSelectedSkin()
        }
        return ok
    }

    @Synchronized
    fun deleteExternalSkinFolder(spec: SkinSpec): Boolean {
        if (spec.isBuiltIn || spec.sourceFolderPath.isBlank()) return false
        val dir = File(spec.sourceFolderPath)
        val ok = dir.exists() && dir.canonicalPath.startsWith(externalSkinsDir.canonicalPath) && dir.deleteRecursively()
        if (ok) {
            ensureValidSelectedSkin()
        }
        return ok
    }

    private fun ensureValidSelectedSkin() {
        val reg = loadRegistry()
        val settings = loadSettings()
        if (!reg.byId.containsKey(settings.skinId)) {
            settings.skinId = CoreConstants.DEFAULT_BUILT_IN_SKIN_ID
            saveSettings(settings)
        }
    }

    private fun assetExists(relPath: String): Boolean {
        return runCatching {
            context.assets.open(relPath).use { true }
        }.getOrDefault(false)
    }
}
