package com.orbpet.android.core

import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt

/**
 * Pure-JVM pixel processing effects operating on ARGB_8888 IntArrays,
 * matching macOS Pet.swift and Windows core/colorchip.go + core/loader.go.
 */
object PixelEffects {
    private val snowWhiteLumaLut = FloatArray(256)
    private val obsidianBlackLumaLut = FloatArray(256)

    init {
        for (i in 0 until 256) {
            val luma = i / 255.0
            snowWhiteLumaLut[i] = (0.22 + 0.78 * luma.pow(0.72)).toFloat()
            obsidianBlackLumaLut[i] = (0.12 + 0.27 * luma.pow(1.55)).toFloat()
        }
    }

    /**
     * Removes disconnected dark low-saturation shadow blobs in the bottom band via 8-connected BFS.
     */
    fun stripGroundShadow(pixels: IntArray, width: Int, height: Int) {
        if (width <= 0 || height <= 0 || pixels.size < width * height) return

        val total = width * height
        val ratio = width.toDouble() / 192.0
        val areaRatio = ratio * ratio
        var minShadowY = (115.0 * ratio).roundToInt()
        if (minShadowY >= height) minShadowY = height - 1
        val maxShadowH = (45.0 * ratio).roundToInt()
        var minShadowPx = (32.0 * areaRatio).roundToInt()
        if (minShadowPx < 16) minShadowPx = 16
        val maxShadowPx = (2500.0 * areaRatio).roundToInt()
        val seedRowFloor = max(0, minShadowY - 1)

        val visited = ByteArray(total)
        val queue = IntArray(total)

        for (start in (minShadowY * width) until total) {
            if (visited[start].toInt() != 0 || ((pixels[start] ushr 24) and 0xFF) == 0) {
                continue
            }
            var qHead = 0
            var qTail = 0
            queue[qTail++] = start
            visited[start] = 1

            var minX = width
            var maxX = 0
            var minY = height
            var maxY = 0
            var lumaSum = 0
            var satSum = 0
            var touchesUpper = false

            while (qHead < qTail) {
                val cur = queue[qHead++]
                val cy = cur / width
                val cx = cur % width
                if (cy < minShadowY) touchesUpper = true
                if (cx < minX) minX = cx
                if (cx > maxX) maxX = cx
                if (cy < minY) minY = cy
                if (cy > maxY) maxY = cy

                val argb = pixels[cur]
                val r = (argb ushr 16) and 0xFF
                val g = (argb ushr 8) and 0xFF
                val b = argb and 0xFF
                lumaSum += (r + g + b) / 3
                val mx = max(r, max(g, b))
                val mn = min(r, min(g, b))
                satSum += (mx - mn)

                val yLo = max(seedRowFloor, cy - 1)
                val yHi = min(height - 1, cy + 1)
                val xLo = max(0, cx - 1)
                val xHi = min(width - 1, cx + 1)

                for (ny in yLo..yHi) {
                    val rowIdx = ny * width
                    for (nx in xLo..xHi) {
                        val nidx = rowIdx + nx
                        if (visited[nidx].toInt() == 0 && ((pixels[nidx] ushr 24) and 0xFF) > 0) {
                            visited[nidx] = 1
                            queue[qTail++] = nidx
                        }
                    }
                }
            }

            if (touchesUpper || qTail == 0) continue

            val count = qTail
            val compW = maxX - minX + 1
            val compH = maxY - minY + 1
            val avgLuma = lumaSum / count
            val avgSat = satSum / count

            if (minY >= minShadowY &&
                compH <= maxShadowH &&
                compW >= compH &&
                count in minShadowPx..maxShadowPx &&
                avgLuma <= 65 &&
                avgSat <= 18
            ) {
                for (i in 0 until qTail) {
                    pixels[queue[i]] = 0
                }
            }
        }
    }

    /**
     * Mutates ARGB_8888 pixels in place using the exact OrbPet color chip formulas.
     */
    fun applyColorChip(pixels: IntArray, width: Int, height: Int, chip: ColorChip) {
        if (chip == ColorChip.ORIGINAL || width <= 0 || height <= 0) return
        val total = min(pixels.size, width * height)

        for (i in 0 until total) {
            val argb = pixels[i]
            val a8 = (argb ushr 24) and 0xFF
            if (a8 == 0) continue

            val r = ((argb ushr 16) and 0xFF) / 255.0f
            val g = ((argb ushr 8) and 0xFF) / 255.0f
            val b = (argb and 0xFF) / 255.0f

            val maxC = max(r, max(g, b))
            if (maxC < 0.21f) continue

            val minC = min(r, min(g, b))
            val sat = if (maxC > 0.001f) (maxC - minC) / maxC else 0.0f
            val luma = 0.299f * r + 0.587f * g + 0.114f * b
            val lumaIdx = (luma * 255.0f).roundToInt().coerceIn(0, 255)

            var nr = r
            var ng = g
            var nb = b

            when (chip) {
                ColorChip.ORIGINAL -> {}
                ColorChip.SNOW_WHITE -> {
                    val lifted = snowWhiteLumaLut[lumaIdx]
                    val tr = min(1.0f, lifted * 0.96f + 0.03f)
                    val tg = min(1.0f, lifted * 0.98f + 0.03f)
                    val tb = min(1.0f, lifted * 1.02f + 0.05f)
                    nr = r * 0.16f + tr * 0.84f
                    ng = g * 0.16f + tg * 0.84f
                    nb = b * 0.18f + tb * 0.82f
                }
                ColorChip.OBSIDIAN_BLACK -> {
                    if (sat < 0.22f) {
                        val v = obsidianBlackLumaLut[lumaIdx]
                        nr = v * 0.94f
                        ng = v * 0.97f
                        nb = min(1.0f, v * 1.06f)
                    } else if (luma < 0.74f) {
                        val v = 0.15f + 0.36f * luma
                        nr = r * 0.32f + v * 0.62f
                        ng = g * 0.36f + v * 0.64f
                        nb = min(1.0f, b * 0.42f + v * 0.68f)
                    } else {
                        nr = min(1.0f, luma * 0.76f)
                        ng = min(1.0f, luma * 0.96f + 0.03f)
                        nb = min(1.0f, luma * 1.04f + 0.05f)
                    }
                }
                ColorChip.AURORA_BLUE -> {
                    if (sat < 0.22f) {
                        nr = luma * 0.44f
                        ng = luma * 0.76f
                        nb = min(1.0f, luma * 0.98f + 0.04f)
                    } else if (luma > 0.80f) {
                        nr = min(1.0f, maxC * 0.65f)
                        ng = min(1.0f, maxC * 0.95f + 0.03f)
                        nb = min(1.0f, maxC * 1.04f + 0.04f)
                    } else {
                        nr = maxC * 0.15f
                        ng = min(1.0f, maxC * 0.76f)
                        nb = min(1.0f, maxC * 1.04f + 0.03f)
                    }
                }
                ColorChip.CRIMSON -> {
                    if (sat < 0.22f) {
                        nr = min(1.0f, luma * 0.94f + 0.05f)
                        ng = luma * 0.23f
                        nb = luma * 0.27f
                    } else if (luma > 0.78f) {
                        nr = min(1.0f, maxC * 1.04f + 0.04f)
                        ng = min(1.0f, maxC * 0.50f)
                        nb = min(1.0f, maxC * 0.44f)
                    } else {
                        nr = min(1.0f, maxC * 1.02f + 0.04f)
                        ng = maxC * 0.16f
                        nb = maxC * 0.21f
                    }
                }
            }

            val r8 = (nr * 255.0f).roundToInt().coerceIn(0, 255)
            val g8 = (ng * 255.0f).roundToInt().coerceIn(0, 255)
            val b8 = (nb * 255.0f).roundToInt().coerceIn(0, 255)
            pixels[i] = (a8 shl 24) or (r8 shl 16) or (g8 shl 8) or b8
        }
    }

    fun chipAuraRgb(chip: ColorChip): Triple<Int, Int, Int> {
        return when (chip) {
            ColorChip.SNOW_WHITE -> Triple(235, 245, 255)
            ColorChip.OBSIDIAN_BLACK -> Triple(125, 185, 255)
            ColorChip.AURORA_BLUE -> Triple(95, 210, 255)
            ColorChip.CRIMSON -> Triple(255, 110, 125)
            ColorChip.ORIGINAL -> Triple(135, 220, 255)
        }
    }
}
