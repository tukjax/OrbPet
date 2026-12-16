package com.orbpet.android.core

import org.json.JSONArray
import org.json.JSONObject
import java.io.DataInputStream
import java.io.File
import java.io.FileInputStream
import kotlin.math.max
import kotlin.math.min

data class SkinRegistry(
    val builtInSkins: List<SkinSpec>,
    val externalSkins: List<SkinSpec>,
    val externalPacks: List<ExternalSkinPackMeta>,
    val byId: Map<String, SkinSpec>
) {
    fun allSkins(): List<SkinSpec> = builtInSkins + externalSkins
}

object SkinLoader {
    val soundKeys = listOf(
        "greet",
        "switch",
        "water",
        "standup",
        "cheer",
        "reward",
        "sleep"
    )

    val soundOverrideExtensions = listOf("wav", "mp3", "m4a", "aiff")

    fun parseBuiltInCatalog(
        catalogJson: String,
        assetExists: (String) -> Boolean
    ): List<SkinSpec> {
        val root = JSONObject(catalogJson)
        val catCellSize = root.optInt("cellSize", 256)
        val catCols = root.optInt("cols", 24)
        val catRows = root.optInt("rows", 6)
        val catRowNames = root.optStringList("rowNames") ?: emptyList()
        val catFps = root.optNullableDouble("fps")
        val skinsArr: JSONArray = root.optJSONArray("skins")
            ?: throw IllegalStateException("built-in catalog has no skins")
        if (skinsArr.length() == 0) {
            throw IllegalStateException("built-in catalog has no skins")
        }

        val loaded = ArrayList<SkinSpec>(skinsArr.length())
        for (i in 0 until skinsArr.length()) {
            val entry = skinsArr.getJSONObject(i)
            val id = entry.getString("id").trim()
            val name = entry.optString("name", id)
            val imgName = entry.optNullableString("image")?.trim()?.takeIf { it.isNotEmpty() } ?: "$id.png"
            val assetPath = "sprites/$imgName"
            if (!assetExists(assetPath)) continue

            val cellSize = max(32, entry.optNullableInt("cellSize") ?: catCellSize)
            val cols = max(1, entry.optNullableInt("cols") ?: catCols)
            val rows = max(1, entry.optNullableInt("rows") ?: catRows)
            val rowNames = entry.optStringList("rowNames")?.takeIf { it.isNotEmpty() } ?: catRowNames
            val scaleFactor = clampDouble(entry.optNullableDouble("scaleFactor") ?: 1.0, 0.2, 3.0)
            val fps = (entry.optNullableDouble("fps")?.takeIf { it > 0 } ?: catFps?.takeIf { it > 0 }) ?: 0.0
            val stripShadow = entry.optNullableBoolean("stripGroundShadow") ?: false
            val dialogue = SkinDialogue.fromJson(entry.optJSONObject("dialogue"))

            loaded.add(
                SkinSpec(
                    id = id,
                    name = name,
                    isBuiltIn = true,
                    imagePath = assetPath,
                    cellSize = cellSize,
                    cols = cols,
                    rows = rows,
                    rowNames = rowNames.toList(),
                    scaleFactor = scaleFactor,
                    fps = fps,
                    stripGroundShadow = stripShadow,
                    dialogue = dialogue
                )
            )
        }

        if (loaded.isEmpty()) {
            throw IllegalStateException("no valid built-in skin images found")
        }
        return loaded
    }

    fun loadRegistry(
        catalogJson: String,
        assetExists: (String) -> Boolean,
        externalSkinsDir: File,
        imageDimensionReader: ((File) -> Pair<Int, Int>?)? = null
    ): SkinRegistry {
        val builtIn = parseBuiltInCatalog(catalogJson, assetExists)
        return scanExternalSkins(externalSkinsDir, builtIn, imageDimensionReader)
    }

    fun scanExternalSkins(
        externalSkinsDir: File,
        builtInSkins: List<SkinSpec>,
        imageDimensionReader: ((File) -> Pair<Int, Int>?)? = null
    ): SkinRegistry {
        val seenIds = HashSet<String>(builtInSkins.size + 16)
        builtInSkins.forEach { seenIds.add(it.id) }

        fun reserveUniqueId(preferred: String?, fallbackPrefix: String): String {
            var cand = preferred?.trim().orEmpty()
            if (cand.isEmpty()) cand = fallbackPrefix
            if (seenIds.add(cand)) return cand
            val prefixed = "${fallbackPrefix}_$cand"
            if (seenIds.add(prefixed)) return prefixed
            var suffix = 2
            while (true) {
                val next = "${prefixed}_$suffix"
                if (seenIds.add(next)) return next
                suffix++
            }
        }

        val externalSkins = ArrayList<SkinSpec>()
        val externalPacks = ArrayList<ExternalSkinPackMeta>()

        val subdirs = externalSkinsDir.listFiles()
            ?.filter { it.isDirectory && !it.name.startsWith(".") }
            ?.sortedBy { it.name.lowercase() }
            ?: emptyList()

        for (dir in subdirs) {
            val folderName = dir.name
            val packFile = File(dir, "pack.json")
            val skinFile = File(dir, "skin.json")

            if (packFile.isFile) {
                val pack = runCatching { parsePackManifest(packFile.readText(Charsets.UTF_8)) }.getOrNull()
                if (pack == null || pack.skins.isEmpty()) continue

                val packName = pack.packName?.trim()?.takeIf { it.isNotEmpty() } ?: folderName
                val spritesBase = pack.spritesDir?.trim()?.takeIf { it.isNotEmpty() && it != "." }
                    ?.let { File(dir, it) } ?: dir
                val soundsRel = pack.soundsDir?.trim()?.takeIf { it.isNotEmpty() } ?: "sounds"
                val soundsCandidate = File(dir, soundsRel)
                val packSoundsDir = if (soundsCandidate.isDirectory) soundsCandidate.absolutePath else ""

                val packSkinIds = ArrayList<String>()
                for (entry in pack.skins) {
                    val trimmedId = entry.id.trim()
                    val imgFile = entry.image?.trim()?.takeIf { it.isNotEmpty() } ?: "$trimmedId.png"
                    val imgPath = File(spritesBase, imgFile)
                    if (!imgPath.isFile) continue

                    val uniqueId = reserveUniqueId(trimmedId, folderName)
                    val groupId = entry.group?.trim().orEmpty()
                    val mergedDlg = DialogueResolver.mergeDialogues(pack.dialogue, entry.dialogue)

                    val spec = makeExternalSkinSpec(
                        id = uniqueId,
                        name = entry.name,
                        packId = folderName,
                        packName = packName,
                        groupId = groupId,
                        imageFile = imgPath,
                        soundsDir = packSoundsDir,
                        sourceFolderPath = dir.absolutePath,
                        cellSizeOpt = entry.cellSize ?: pack.cellSize,
                        colsOpt = entry.cols ?: pack.cols,
                        rowsOpt = entry.rows ?: pack.rows,
                        rowNamesOpt = entry.rowNames?.takeIf { it.isNotEmpty() } ?: pack.rowNames,
                        scaleFactorOpt = entry.scaleFactor,
                        fpsOpt = entry.fps ?: pack.fps,
                        stripShadowOpt = entry.stripGroundShadow ?: pack.stripGroundShadow,
                        dialogue = mergedDlg,
                        imageDimensionReader = imageDimensionReader
                    )
                    if (spec != null) {
                        externalSkins.add(spec)
                        packSkinIds.add(spec.id)
                    }
                }

                if (packSkinIds.isNotEmpty()) {
                    externalPacks.add(
                        ExternalSkinPackMeta(
                            id = folderName,
                            name = packName,
                            groups = pack.groups,
                            skinIds = packSkinIds,
                            dirPath = dir.absolutePath
                        )
                    )
                }
                continue
            }

            if (skinFile.isFile) {
                val manifest = runCatching { parseExternalSkinManifest(skinFile.readText(Charsets.UTF_8)) }.getOrNull()
                    ?: continue
                val imgFile = manifest.image?.trim()?.takeIf { it.isNotEmpty() } ?: "spritesheet.png"
                val imgPath = File(dir, imgFile)
                if (!imgPath.isFile) continue

                val preferredId = manifest.id?.trim()?.takeIf { it.isNotEmpty() } ?: folderName
                val uniqueId = reserveUniqueId(preferredId, "ext_$folderName")
                val displayName = manifest.name?.trim()?.takeIf { it.isNotEmpty() } ?: uniqueId
                val groupId = manifest.group?.trim().orEmpty()
                val soundsCandidate = File(dir, "sounds")
                val soundsDir = if (soundsCandidate.isDirectory) soundsCandidate.absolutePath else ""

                val spec = makeExternalSkinSpec(
                    id = uniqueId,
                    name = displayName,
                    packId = "",
                    packName = "",
                    groupId = groupId,
                    imageFile = imgPath,
                    soundsDir = soundsDir,
                    sourceFolderPath = dir.absolutePath,
                    cellSizeOpt = manifest.cellSize,
                    colsOpt = manifest.cols,
                    rowsOpt = manifest.rows,
                    rowNamesOpt = manifest.rowNames,
                    scaleFactorOpt = manifest.scaleFactor,
                    fpsOpt = manifest.fps,
                    stripShadowOpt = manifest.stripGroundShadow,
                    dialogue = manifest.dialogue,
                    imageDimensionReader = imageDimensionReader
                )
                if (spec != null) {
                    externalSkins.add(spec)
                }
            }
        }

        val byId = LinkedHashMap<String, SkinSpec>(builtInSkins.size + externalSkins.size)
        for (s in builtInSkins) byId[s.id] = s
        for (s in externalSkins) byId[s.id] = s

        return SkinRegistry(
            builtInSkins = builtInSkins,
            externalSkins = externalSkins,
            externalPacks = externalPacks,
            byId = byId
        )
    }

    fun parsePackManifest(jsonText: String): SkinPackManifest {
        val obj = JSONObject(jsonText)
        val groupsArr = obj.optJSONArray("groups")
        val groups = if (groupsArr != null) {
            (0 until groupsArr.length()).mapNotNull { idx ->
                val g = groupsArr.optJSONObject(idx) ?: return@mapNotNull null
                SkinGroupEntry(
                    id = g.optString("id", ""),
                    title = g.optString("title", "")
                )
            }
        } else {
            emptyList()
        }

        val skinsArr = obj.optJSONArray("skins")
        val skins = if (skinsArr != null) {
            (0 until skinsArr.length()).mapNotNull { idx ->
                val s = skinsArr.optJSONObject(idx) ?: return@mapNotNull null
                PackSkinEntry(
                    id = s.optString("id", ""),
                    name = s.optString("name", ""),
                    group = s.optNullableString("group"),
                    image = s.optNullableString("image"),
                    cellSize = s.optNullableInt("cellSize"),
                    cols = s.optNullableInt("cols"),
                    rows = s.optNullableInt("rows"),
                    rowNames = s.optStringList("rowNames"),
                    scaleFactor = s.optNullableDouble("scaleFactor"),
                    fps = s.optNullableDouble("fps"),
                    stripGroundShadow = s.optNullableBoolean("stripGroundShadow"),
                    dialogue = SkinDialogue.fromJson(s.optJSONObject("dialogue"))
                )
            }
        } else {
            emptyList()
        }

        return SkinPackManifest(
            packName = obj.optNullableString("packName"),
            cellSize = obj.optNullableInt("cellSize"),
            cols = obj.optNullableInt("cols"),
            rows = obj.optNullableInt("rows"),
            rowNames = obj.optStringList("rowNames"),
            fps = obj.optNullableDouble("fps"),
            spritesDir = obj.optNullableString("spritesDir"),
            soundsDir = obj.optNullableString("soundsDir"),
            stripGroundShadow = obj.optNullableBoolean("stripGroundShadow"),
            dialogue = SkinDialogue.fromJson(obj.optJSONObject("dialogue")),
            groups = groups,
            skins = skins
        )
    }

    fun parseExternalSkinManifest(jsonText: String): ExternalSkinManifest {
        val obj = JSONObject(jsonText)
        return ExternalSkinManifest(
            id = obj.optNullableString("id"),
            name = obj.optNullableString("name"),
            group = obj.optNullableString("group"),
            image = obj.optNullableString("image"),
            cellSize = obj.optNullableInt("cellSize"),
            cols = obj.optNullableInt("cols"),
            rows = obj.optNullableInt("rows"),
            rowNames = obj.optStringList("rowNames"),
            scaleFactor = obj.optNullableDouble("scaleFactor"),
            fps = obj.optNullableDouble("fps"),
            stripGroundShadow = obj.optNullableBoolean("stripGroundShadow"),
            dialogue = SkinDialogue.fromJson(obj.optJSONObject("dialogue"))
        )
    }

    private fun makeExternalSkinSpec(
        id: String,
        name: String,
        packId: String,
        packName: String,
        groupId: String,
        imageFile: File,
        soundsDir: String,
        sourceFolderPath: String,
        cellSizeOpt: Int?,
        colsOpt: Int?,
        rowsOpt: Int?,
        rowNamesOpt: List<String>?,
        scaleFactorOpt: Double?,
        fpsOpt: Double?,
        stripShadowOpt: Boolean?,
        dialogue: SkinDialogue?,
        imageDimensionReader: ((File) -> Pair<Int, Int>?)?
    ): SkinSpec? {
        val dims = readPngDimensions(imageFile) ?: imageDimensionReader?.invoke(imageFile) ?: return null
        val (w, h) = dims
        if (w <= 0 || h <= 0) return null

        val rowsCount = if (rowsOpt != null && rowsOpt > 0) rowsOpt else 1
        var inferredCell = h / rowsCount
        if (cellSizeOpt != null && cellSizeOpt > 0) {
            inferredCell = cellSizeOpt
        }
        if (inferredCell < 32) inferredCell = 32
        val minDim = min(w, h)
        var safeCell = min(inferredCell, minDim)
        if (safeCell < 1) safeCell = 1

        val maxCols = max(1, w / safeCell)
        val inferredCols = if (colsOpt != null && colsOpt > 0) colsOpt else maxCols
        val safeCols = inferredCols.coerceIn(1, maxCols)

        val maxRows = max(1, h / safeCell)
        val safeRows = rowsCount.coerceIn(1, maxRows)

        val defaultRowNames = when {
            safeRows >= 6 -> listOf("down", "rightdown", "rightup", "downWalk", "rightdownWalk", "rightupWalk")
            safeRows == 2 -> listOf("idle", "walk")
            else -> listOf("idle")
        }
        val rowNames = if (!rowNamesOpt.isNullOrEmpty()) rowNamesOpt.toList() else defaultRowNames

        val scaleFactor = clampDouble(scaleFactorOpt ?: 1.0, 0.2, 3.0)
        val validFPS = if (fpsOpt != null && fpsOpt > 0.0) clampDouble(fpsOpt, 1.0, 60.0) else 0.0
        val stripShadow = stripShadowOpt ?: false
        val displayName = name.trim().ifEmpty { id }

        return SkinSpec(
            id = id,
            name = displayName,
            isBuiltIn = false,
            packId = packId,
            packName = packName,
            groupId = groupId,
            imagePath = imageFile.absolutePath,
            soundsDir = soundsDir,
            sourceFolderPath = sourceFolderPath,
            cellSize = safeCell,
            cols = safeCols,
            rows = safeRows,
            rowNames = rowNames,
            scaleFactor = scaleFactor,
            fps = validFPS,
            stripGroundShadow = stripShadow,
            dialogue = dialogue
        )
    }

    /**
     * Reads PNG width and height directly from the 24-byte PNG header + IHDR chunk.
     */
    fun readPngDimensions(file: File): Pair<Int, Int>? {
        return runCatching {
            DataInputStream(FileInputStream(file)).use { dis ->
                val sig = ByteArray(8)
                dis.readFully(sig)
                val expected = byteArrayOf(
                    0x89.toByte(), 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A
                )
                if (!sig.contentEquals(expected)) return null
                dis.readInt() // IHDR length
                val chunkType = ByteArray(4)
                dis.readFully(chunkType)
                if (String(chunkType, Charsets.US_ASCII) != "IHDR") return null
                val width = dis.readInt()
                val height = dis.readInt()
                if (width > 0 && height > 0) Pair(width, height) else null
            }
        }.getOrNull()
    }

    /**
     * Resolves external sound overrides by key (`greet`, `switch`, `water`, `standup`, `cheer`, `reward`, `sleep`).
     * Keys without an external file fall back to built-in `assets/sounds/<key>.wav`.
     */
    fun resolveExternalSounds(skinSoundsDir: String?): Map<String, File> {
        if (skinSoundsDir.isNullOrBlank()) return emptyMap()
        val dir = File(skinSoundsDir)
        if (!dir.isDirectory) return emptyMap()

        val resolved = LinkedHashMap<String, File>()
        for (key in soundKeys) {
            for (ext in soundOverrideExtensions) {
                val cand = File(dir, "$key.$ext")
                if (cand.isFile) {
                    resolved[key] = cand
                    break
                }
            }
        }
        return resolved
    }

    internal fun clampDouble(v: Double, lo: Double, hi: Double): Double = v.coerceIn(lo, hi)
}
