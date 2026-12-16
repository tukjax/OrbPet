package com.orbpet.android.core

import kotlin.math.max
import kotlin.math.min

object SpriteBudget {
    const val DEFAULT_MAX_SHEET_BYTES: Long = 64L * 1024L * 1024L
    const val DEFAULT_MAX_CELL_PX: Int = 256

    /**
     * Computes a power-of-two inSampleSize (1, 2, 4, ...) so the decoded ARGB_8888 sheet
     * stays within maxSheetBytes. A 6144x1536 sheet (~37.7 MB) returns 1.
     */
    fun computeSheetSampleSize(
        sheetWidth: Int,
        sheetHeight: Int,
        maxSheetBytes: Long = DEFAULT_MAX_SHEET_BYTES
    ): Int {
        if (sheetWidth <= 0 || sheetHeight <= 0 || maxSheetBytes <= 0L) return 1
        var sample = 1
        while (true) {
            val sampledW = max(1L, sheetWidth.toLong() / sample)
            val sampledH = max(1L, sheetHeight.toLong() / sample)
            val bytes = sampledW * sampledH * 4L
            if (bytes <= maxSheetBytes || sample >= 16) {
                return sample
            }
            sample *= 2
        }
    }

    /**
     * Clamps an individual sliced cell dimension to maxCellPx while preserving positive size.
     */
    fun computeTargetCellPx(rawCellPx: Int, maxCellPx: Int = DEFAULT_MAX_CELL_PX): Int {
        if (rawCellPx <= 0) return 1
        return min(rawCellPx, max(1, maxCellPx))
    }
}
