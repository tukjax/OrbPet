package com.orbpet.android.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class CoreTest {
    @get:Rule
    val tempFolder = TemporaryFolder()

    private fun repoAssetsDir(): File {
        val candidates = listOf(
            File("../../assets"),
            File("../assets"),
            File("assets")
        )
        return candidates.firstOrNull { File(it, "sprites/catalog.json").isFile }
            ?: error("Could not locate repo assets/sprites/catalog.json from ${File(".").absolutePath}")
    }

    @Test
    fun testBuiltInCatalogAndSounds() {
        val assetsDir = repoAssetsDir()
        val catalogJson = File(assetsDir, "sprites/catalog.json").readText(Charsets.UTF_8)
        val reg = SkinLoader.loadRegistry(
            catalogJson = catalogJson,
            assetExists = { rel -> File(assetsDir, rel).isFile },
            externalSkinsDir = tempFolder.newFolder("empty_skins")
        )

        assertEquals(2, reg.builtInSkins.size)
        for (id in listOf("starlight_orb", "aurora_prism")) {
            val spec = reg.byId[id]
            assertNotNull("missing built-in skin $id", spec)
            spec!!
            assertTrue(spec.isBuiltIn)
            assertEquals(256, spec.cellSize)
            assertEquals(24, spec.cols)
            assertEquals(6, spec.rows)
            val dims = SkinLoader.readPngDimensions(File(assetsDir, spec.imagePath))
            assertEquals(Pair(256 * 24, 256 * 6), dims)
        }

        for (key in SkinLoader.soundKeys) {
            assertTrue("missing built-in sound $key.wav", File(assetsDir, "sounds/$key.wav").isFile)
        }
    }

    @Test
    fun testExternalStandaloneAndMultiSkinPackAndCollision() {
        val assetsDir = repoAssetsDir()
        val skinsDir = tempFolder.newFolder("skins")

        // 1. Standalone single-row skin with custom sound & dialogue
        val soloDir = File(skinsDir, "pixel_buddy")
        TestPngWriter.writeValidPng(File(soloDir, "spritesheet.png"), 128 * 4, 128)
        File(soloDir, "sounds").mkdirs()
        val customGreet = File(soloDir, "sounds/greet.wav")
        customGreet.writeText("RIFFmockwav")
        File(soloDir, "skin.json").writeText(
            """
            {
              "id": "pixel_buddy",
              "name": "像素伙伴",
              "image": "spritesheet.png",
              "cellSize": 128,
              "cols": 4,
              "rows": 1,
              "fps": 12,
              "scaleFactor": 0.9,
              "stripGroundShadow": true,
              "dialogue": {
                "roam": ["像素伙伴巡航中~"],
                "waterTitle": "💧 像素补水站"
              }
            }
            """.trimIndent()
        )

        // 2. Multi-skin pack with 2 groups + pack-level dialogue + skin-level override + pack sounds
        val packDir = File(skinsDir, "cosmos_pack")
        TestPngWriter.writeValidPng(File(packDir, "sprites/alpha.png"), 128 * 6, 128)
        TestPngWriter.writeValidPng(File(packDir, "sprites/beta.png"), 128 * 6, 128 * 2)
        // Colliding ID with built-in starlight_orb should be reserved uniquely
        TestPngWriter.writeValidPng(File(packDir, "sprites/starlight_orb.png"), 128 * 2, 128)
        File(packDir, "sounds").mkdirs()
        val packWater = File(packDir, "sounds/water.mp3")
        packWater.writeText("ID3mockmp3")
        File(packDir, "pack.json").writeText(
            """
            {
              "packName": "星际合集",
              "cellSize": 128,
              "cols": 6,
              "rows": 1,
              "fps": 14,
              "spritesDir": "sprites",
              "soundsDir": "sounds",
              "dialogue": {
                "roamTier0": ["合集默认漫游台词"],
                "waterTitle": "💧 合集喝水标题",
                "standupTitle": "🧍 合集起身标题",
                "followOn": "合集跟随开启"
              },
              "groups": [
                { "id": "classic", "title": "经典系列" },
                { "id": "neon", "title": "霓虹系列" }
              ],
              "skins": [
                {
                  "id": "alpha",
                  "name": "阿尔法",
                  "group": "classic",
                  "scaleFactor": 0.95
                },
                {
                  "id": "beta",
                  "name": "贝塔",
                  "group": "neon",
                  "rows": 2,
                  "dialogue": {
                    "roam": ["贝塔专属漫游台词"],
                    "waterTitle": "💧 贝塔专属补水"
                  }
                },
                {
                  "id": "starlight_orb",
                  "name": "同名皮肤",
                  "cols": 2
                }
              ]
            }
            """.trimIndent()
        )

        val catalogJson = File(assetsDir, "sprites/catalog.json").readText(Charsets.UTF_8)
        val reg = SkinLoader.loadRegistry(
            catalogJson = catalogJson,
            assetExists = { rel -> File(assetsDir, rel).isFile },
            externalSkinsDir = skinsDir
        )

        assertEquals(4, reg.externalSkins.size)
        assertEquals(1, reg.externalPacks.size)
        assertEquals(2, reg.externalPacks[0].groups.size)

        val solo = reg.byId["pixel_buddy"]!!
        assertTrue(solo.stripGroundShadow)
        assertEquals(1, solo.rows)
        assertEquals(4, solo.cols)
        val soloSounds = SkinLoader.resolveExternalSounds(solo.soundsDir)
        assertEquals(customGreet.absolutePath, soloSounds["greet"]?.absolutePath)

        val alpha = reg.byId["alpha"]!!
        val beta = reg.byId["beta"]!!
        assertEquals(2, beta.rows)
        assertNotNull(reg.byId["cosmos_pack_starlight_orb"])

        assertEquals("合集默认漫游台词", DialogueResolver.resolveRoamPool(alpha.dialogue, 0).first())
        assertEquals("💧 合集喝水标题", DialogueResolver.resolveReminderTitle(alpha.dialogue, ReminderKind.WATER))
        assertEquals(DialogueResolver.DEFAULT_WATER_BODY, DialogueResolver.resolveReminderBody(alpha.dialogue, ReminderKind.WATER))

        // Beta overrides roam (must supersede pack roamTier0) & waterTitle, inherits standupTitle & followOn
        assertEquals("贝塔专属漫游台词", DialogueResolver.resolveRoamPool(beta.dialogue, 0).first())
        assertEquals("💧 贝塔专属补水", DialogueResolver.resolveReminderTitle(beta.dialogue, ReminderKind.WATER))
        assertEquals("🧍 合集起身标题", DialogueResolver.resolveReminderTitle(beta.dialogue, ReminderKind.STANDUP))
        assertEquals("合集跟随开启", DialogueResolver.resolveFollowOn(beta.dialogue))

        val packSounds = SkinLoader.resolveExternalSounds(beta.soundsDir)
        assertEquals(packWater.absolutePath, packSounds["water"]?.absolutePath)
    }
}
