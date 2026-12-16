package com.orbpet.android.core

import org.junit.Assert.assertEquals
import org.junit.Test

class SpriteBudgetTest {
    @Test
    fun testComputeSheetSampleSize() {
        // 6144 x 1536 x 4 = 37,748,736 bytes (< 64 MB) -> sampleSize = 1
        assertEquals(1, SpriteBudget.computeSheetSampleSize(6144, 1536))

        // 12288 x 3072 x 4 = 150,994,944 bytes -> sampleSize = 2 (37.7 MB)
        assertEquals(2, SpriteBudget.computeSheetSampleSize(12288, 3072))

        // 24576 x 6144 x 4 -> sampleSize = 4
        assertEquals(4, SpriteBudget.computeSheetSampleSize(24576, 6144))

        // Invalid dimensions fall back safely to 1
        assertEquals(1, SpriteBudget.computeSheetSampleSize(0, 0))
    }

    @Test
    fun testComputeTargetCellPx() {
        assertEquals(256, SpriteBudget.computeTargetCellPx(256))
        assertEquals(128, SpriteBudget.computeTargetCellPx(128))
        assertEquals(256, SpriteBudget.computeTargetCellPx(512))
        assertEquals(1, SpriteBudget.computeTargetCellPx(0))
    }
}
