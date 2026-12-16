package com.orbpet.android.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class PixelEffectsTest {
    @Test
    fun testStripGroundShadowRemovesBottomBlobAndKeepsOrb() {
        val w = 128
        val h = 128
        val pixels = IntArray(w * h)

        // Upper bright cyan orb around (64, 53)
        val orbCx = 64
        val orbCy = 53
        val orbRad = 28
        for (y in (orbCy - orbRad)..(orbCy + orbRad)) {
            for (x in (orbCx - orbRad)..(orbCx + orbRad)) {
                val dx = x - orbCx
                val dy = y - orbCy
                if (dx * dx + dy * dy <= orbRad * orbRad) {
                    pixels[y * w + x] = (0xFF shl 24) or (120 shl 16) or (200 shl 8) or 250
                }
            }
        }

        // Disconnected dark low-saturation oval shadow in bottom band around (64, 102)
        val scy = 102
        val rx = 20
        val ry = 6
        for (y in (scy - ry)..(scy + ry)) {
            for (x in (orbCx - rx)..(orbCx + rx)) {
                val nx = (x - orbCx).toDouble() / rx
                val ny = (y - scy).toDouble() / ry
                if (nx * nx + ny * ny <= 1.0) {
                    pixels[y * w + x] = (200 shl 24) or (28 shl 16) or (30 shl 8) or 32
                }
            }
        }

        PixelEffects.stripGroundShadow(pixels, w, h)

        val shadowPixelAlpha = (pixels[102 * w + 64] ushr 24) and 0xFF
        val orbPixelAlpha = (pixels[53 * w + 64] ushr 24) and 0xFF
        assertEquals(0, shadowPixelAlpha)
        assertEquals(255, orbPixelAlpha)
    }

    @Test
    fun testApplyColorChipTransformsAllNonOriginalChips() {
        val w = 16
        val h = 16
        val base = IntArray(w * h) { idx ->
            if (idx == 0) 0 // transparent corner
            else (0xFF shl 24) or (120 shl 16) or (180 shl 8) or 230
        }

        for (chip in ColorChip.entries) {
            val copy = base.copyOf()
            PixelEffects.applyColorChip(copy, w, h, chip)
            // Transparent pixel must stay transparent
            assertEquals(0, copy[0])
            if (chip == ColorChip.ORIGINAL) {
                assertEquals(base[10], copy[10])
            } else {
                assertNotEquals("Chip $chip should mutate non-transparent pixel", base[10], copy[10])
                assertTrue(((copy[10] ushr 24) and 0xFF) == 255)
            }
        }
    }
}
