package com.orbpet.android.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

class SkinZipImporterTest {
    @get:Rule
    val tempFolder = TemporaryFolder()

    private fun buildZip(entries: List<Pair<String, ByteArray>>): ByteArray {
        val baos = ByteArrayOutputStream()
        ZipOutputStream(baos).use { zos ->
            for ((name, bytes) in entries) {
                zos.putNextEntry(ZipEntry(name))
                zos.write(bytes)
                zos.closeEntry()
            }
        }
        return baos.toByteArray()
    }

    @Test
    fun testImportNestedWrapperSingleSkinAndIgnoreMacMetadata() {
        val destDir = tempFolder.newFolder("Skins")
        val pngBytes = tempFolder.newFile("sprite.png").also {
            TestPngWriter.writeValidPng(it, 128 * 3, 128)
        }.readBytes()

        val manifest = """
            {
              "id": "super_nono",
              "name": "超能 NoNo",
              "image": "spritesheet.png",
              "cellSize": 128,
              "cols": 3,
              "rows": 1
            }
        """.trimIndent().toByteArray(Charsets.UTF_8)

        val zipBytes = buildZip(
            listOf(
                "__MACOSX/._wrapper" to byteArrayOf(1, 2, 3),
                "wrapper-main/nono_skin/.DS_Store" to byteArrayOf(4, 5),
                "wrapper-main/nono_skin/skin.json" to manifest,
                "wrapper-main/nono_skin/spritesheet.png" to pngBytes
            )
        )

        val res = SkinZipImporter.importZip(
            zipStream = ByteArrayInputStream(zipBytes),
            destSkinsDir = destDir,
            suggestedName = "nono.zip"
        )

        assertEquals("nono_skin", res.folderName)
        assertEquals(listOf("super_nono"), res.importedSkinIds)
        assertTrue(File(destDir, "nono_skin/skin.json").isFile)
        assertTrue(File(destDir, "nono_skin/spritesheet.png").isFile)
    }

    @Test
    fun testImportPackZipAtRoot() {
        val destDir = tempFolder.newFolder("SkinsPack")
        val pngBytes = tempFolder.newFile("pack_a.png").also {
            TestPngWriter.writeValidPng(it, 128 * 2, 128)
        }.readBytes()
        val packJson = """
            {
              "packName": "测试合集",
              "cellSize": 128,
              "cols": 2,
              "rows": 1,
              "spritesDir": "sprites",
              "skins": [
                { "id": "nono_a", "name": "NoNo A" }
              ]
            }
        """.trimIndent().toByteArray(Charsets.UTF_8)

        val zipBytes = buildZip(
            listOf(
                "pack.json" to packJson,
                "sprites/nono_a.png" to pngBytes
            )
        )

        val res = SkinZipImporter.importZip(
            zipStream = ByteArrayInputStream(zipBytes),
            destSkinsDir = destDir,
            suggestedName = "my_pack.zip"
        )

        assertEquals("my_pack", res.folderName)
        assertEquals("测试合集", res.packName)
        assertEquals(listOf("nono_a"), res.importedSkinIds)
    }

    @Test
    fun testRejectZipSlipTraversal() {
        val destDir = tempFolder.newFolder("SkinsSlip")
        val zipBytes = buildZip(
            listOf(
                "../../evil.txt" to "bad".toByteArray()
            )
        )
        try {
            SkinZipImporter.importZip(
                zipStream = ByteArrayInputStream(zipBytes),
                destSkinsDir = destDir,
                suggestedName = "evil.zip"
            )
            fail("Expected SecurityException for Zip Slip path")
        } catch (_: SecurityException) {
            // expected
        }
    }
}
