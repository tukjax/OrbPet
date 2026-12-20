package com.orbpet.android.core

import java.io.File
import java.io.FileOutputStream
import java.io.InputStream
import java.util.zip.ZipInputStream

data class ZipImportResult(
    val folderName: String,
    val packName: String?,
    val importedSkinIds: List<String>
)

object SkinZipImporter {
    private const val MAX_UNPACKED_MB = 1024L
    private const val MAX_UNPACKED_BYTES = MAX_UNPACKED_MB * 1024L * 1024L
    private const val MAX_ENTRIES = 8192

    fun importZip(
        zipStream: InputStream,
        destSkinsDir: File,
        suggestedName: String? = null,
        imageDimensionReader: ((File) -> Pair<Int, Int>?)? = null
    ): ZipImportResult {
        destSkinsDir.mkdirs()
        val stagingRoot = File(destSkinsDir, ".import_tmp_${System.nanoTime()}")
        stagingRoot.mkdirs()

        try {
            extractZipSafely(zipStream, stagingRoot)
            val manifestDir = findShallowestManifestDir(stagingRoot)
                ?: throw IllegalArgumentException("压缩包内未找到 skin.json 或 pack.json")

            val baseFolderName = sanitizeFolderName(
                if (manifestDir == stagingRoot) {
                    suggestedName?.removeSuffix(".zip")?.removeSuffix(".ZIP") ?: "imported_skin"
                } else {
                    manifestDir.name
                }
            )
            val targetDir = uniqueTargetDir(destSkinsDir, baseFolderName)

            moveDirectory(manifestDir, targetDir)

            val scanned = SkinLoader.scanExternalSkins(
                externalSkinsDir = destSkinsDir,
                builtInSkins = emptyList(),
                imageDimensionReader = imageDimensionReader
            )
            val importedSkins = scanned.externalSkins.filter {
                it.sourceFolderPath == targetDir.absolutePath
            }
            if (importedSkins.isEmpty()) {
                targetDir.deleteRecursively()
                throw IllegalArgumentException("皮肤包结构无效或缺少精灵图文件（PNG）")
            }

            val packMeta = scanned.externalPacks.firstOrNull { it.dirPath == targetDir.absolutePath }
            return ZipImportResult(
                folderName = targetDir.name,
                packName = packMeta?.name,
                importedSkinIds = importedSkins.map { it.id }
            )
        } finally {
            stagingRoot.deleteRecursively()
        }
    }

    private fun extractZipSafely(zipStream: InputStream, stagingRoot: File) {
        val rootCanonical = stagingRoot.canonicalFile
        var totalBytes = 0L
        var entryCount = 0
        val buffer = ByteArray(16 * 1024)

        ZipInputStream(zipStream).use { zis ->
            while (true) {
                val entry = zis.nextEntry ?: break
                entryCount++
                if (entryCount > MAX_ENTRIES) {
                    throw IllegalArgumentException("压缩包文件数量过多")
                }

                val name = entry.name.replace('\\', '/')
                if (shouldIgnoreZipEntry(name)) {
                    zis.closeEntry()
                    continue
                }

                val outFile = File(stagingRoot, name).canonicalFile
                val rootPrefix = rootCanonical.path + File.separator
                if (outFile.path != rootCanonical.path && !outFile.path.startsWith(rootPrefix)) {
                    throw SecurityException("检测到非法压缩包路径: $name")
                }

                if (entry.isDirectory) {
                    outFile.mkdirs()
                } else {
                    outFile.parentFile?.mkdirs()
                    FileOutputStream(outFile).use { fos ->
                        while (true) {
                            val read = zis.read(buffer)
                            if (read <= 0) break
                            totalBytes += read
                            if (totalBytes > MAX_UNPACKED_BYTES) {
                                throw IllegalArgumentException("压缩包解压体积超过 ${MAX_UNPACKED_MB}MB 限制")
                            }
                            fos.write(buffer, 0, read)
                        }
                    }
                }
                zis.closeEntry()
            }
        }
    }

    private fun shouldIgnoreZipEntry(rawName: String): Boolean {
        val trimmed = rawName.trimStart('/')
        if (trimmed.isEmpty()) return true
        val segments = trimmed.split('/')
        return segments.any { seg ->
            seg == "__MACOSX" || seg == ".DS_Store" || seg == "Thumbs.db"
        }
    }

    private fun findShallowestManifestDir(root: File): File? {
        val queue = ArrayDeque<File>()
        queue.add(root)
        while (queue.isNotEmpty()) {
            val dir = queue.removeFirst()
            if (File(dir, "pack.json").isFile || File(dir, "skin.json").isFile) {
                return dir
            }
            val children = dir.listFiles()
                ?.filter { it.isDirectory && !it.name.startsWith(".") && it.name != "__MACOSX" }
                ?.sortedBy { it.name.lowercase() }
                ?: emptyList()
            queue.addAll(children)
        }
        return null
    }

    internal fun sanitizeFolderName(raw: String): String {
        val cleaned = raw.trim()
            .replace(Regex("[\\\\/:*?\"<>|]+"), "_")
            .trim('.')
        return cleaned.ifEmpty { "imported_skin" }
    }

    private fun uniqueTargetDir(parent: File, baseName: String): File {
        val first = File(parent, baseName)
        if (!first.exists()) return first
        var idx = 2
        while (true) {
            val cand = File(parent, "${baseName}_$idx")
            if (!cand.exists()) return cand
            idx++
        }
    }

    private fun moveDirectory(src: File, dst: File) {
        if (src.renameTo(dst)) return
        src.copyRecursively(dst, overwrite = true)
    }
}
