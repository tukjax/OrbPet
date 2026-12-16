package com.orbpet.android.render

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapRegionDecoder
import android.graphics.Rect
import android.os.Build
import android.util.LruCache
import com.orbpet.android.core.ColorChip
import com.orbpet.android.core.PixelEffects
import com.orbpet.android.core.SkinSpec
import java.io.File
import java.io.FileInputStream
import java.io.InputStream
import kotlin.math.max
import kotlin.math.min

/**
 * Extracts and caches individual cellSize x cellSize sprite cells via BitmapRegionDecoder,
 * avoiding GPU texture size limits (e.g. 6144px wide sheets) and applying StripGroundShadow / ColorChip once per cell.
 */
class SpriteCellCache(private val context: Context) {
    private data class CellCacheKey(
        val skinId: String,
        val chipId: String,
        val row: Int,
        val frame: Int
    )

    private val maxCacheBytes = 24 * 1024 * 1024 // 24 MB
    private val cellCache = object : LruCache<CellCacheKey, Bitmap>(maxCacheBytes) {
        override fun sizeOf(key: CellCacheKey, value: Bitmap): Int = value.allocationByteCount
    }

    private val thumbCache = LruCache<String, Bitmap>(32)

    private var activeSkinId: String = ""
    private var activeImagePath: String = ""
    private var activeIsBuiltIn: Boolean = true
    private var decoder: BitmapRegionDecoder? = null
    private var sheetWidth: Int = 0
    private var sheetHeight: Int = 0
    private val lock = Any()

    fun clearAll() {
        synchronized(lock) {
            cellCache.evictAll()
            thumbCache.evictAll()
            decoder?.recycle()
            decoder = null
            activeSkinId = ""
            activeImagePath = ""
        }
    }

    fun getCell(spec: SkinSpec, row: Int, frame: Int, chip: ColorChip): Bitmap? {
        val safeRows = max(1, spec.rows)
        val safeCols = max(1, spec.cols)
        val clampedRow = row.coerceIn(0, safeRows - 1)
        val clampedFrame = ((frame % safeCols) + safeCols) % safeCols
        val key = CellCacheKey(spec.id, chip.id, clampedRow, clampedFrame)

        synchronized(lock) {
            cellCache.get(key)?.let { if (!it.isRecycled) return it }
            ensureDecoderLocked(spec) ?: return null

            val cellSize = max(1, spec.cellSize)
            val maxW = max(1, sheetWidth)
            val maxH = max(1, sheetHeight)
            val srcX = (clampedFrame * cellSize).coerceIn(0, max(0, maxW - cellSize))
            val srcY = (clampedRow * cellSize).coerceIn(0, max(0, maxH - cellSize))
            val cw = min(cellSize, maxW - srcX)
            val ch = min(cellSize, maxH - srcY)
            if (cw <= 0 || ch <= 0) return null

            val opts = BitmapFactory.Options().apply {
                inScaled = false
                inPreferredConfig = Bitmap.Config.ARGB_8888
                inMutable = true
            }
            val rawBitmap = runCatching {
                decoder?.decodeRegion(Rect(srcX, srcY, srcX + cw, srcY + ch), opts)
            }.getOrNull() ?: return null

            val mutableBitmap = if (rawBitmap.isMutable && rawBitmap.config == Bitmap.Config.ARGB_8888) {
                rawBitmap
            } else {
                rawBitmap.copy(Bitmap.Config.ARGB_8888, true).also { rawBitmap.recycle() }
            }

            if (spec.stripGroundShadow || chip != ColorChip.ORIGINAL) {
                val pixels = IntArray(cw * ch)
                mutableBitmap.getPixels(pixels, 0, cw, 0, 0, cw, ch)
                if (spec.stripGroundShadow) {
                    PixelEffects.stripGroundShadow(pixels, cw, ch)
                }
                if (chip != ColorChip.ORIGINAL) {
                    PixelEffects.applyColorChip(pixels, cw, ch, chip)
                }
                mutableBitmap.setPixels(pixels, 0, cw, 0, 0, cw, ch)
            }

            cellCache.put(key, mutableBitmap)
            return mutableBitmap
        }
    }

    fun getThumbnail(spec: SkinSpec, chip: ColorChip = ColorChip.ORIGINAL, sizePx: Int = 128): Bitmap? {
        val thumbKey = "${spec.id}:${chip.id}:$sizePx"
        synchronized(lock) {
            thumbCache.get(thumbKey)?.let { if (!it.isRecycled) return it }
        }
        val cell = decodeSingleCellDirect(spec, 0, 0, chip) ?: return null
        val scaled = Bitmap.createScaledBitmap(cell, sizePx, sizePx, true)
        if (scaled != cell) {
            cell.recycle()
        }
        synchronized(lock) {
            thumbCache.put(thumbKey, scaled)
        }
        return scaled
    }

    private fun decodeSingleCellDirect(spec: SkinSpec, row: Int, frame: Int, chip: ColorChip): Bitmap? {
        var regionDecoder: BitmapRegionDecoder? = null
        return try {
            val bounds = readImageBounds(spec) ?: return null
            val cw = min(max(1, spec.cellSize), bounds.first)
            val ch = min(max(1, spec.cellSize), bounds.second)
            val srcX = (frame * spec.cellSize).coerceIn(0, max(0, bounds.first - cw))
            val srcY = (row * spec.cellSize).coerceIn(0, max(0, bounds.second - ch))

            openInputStream(spec)?.use { stream ->
                regionDecoder = createRegionDecoder(stream)
            }
            val opts = BitmapFactory.Options().apply {
                inScaled = false
                inPreferredConfig = Bitmap.Config.ARGB_8888
                inMutable = true
            }
            val bmp = regionDecoder?.decodeRegion(Rect(srcX, srcY, srcX + cw, srcY + ch), opts)
                ?: return null
            val mutable = if (bmp.isMutable && bmp.config == Bitmap.Config.ARGB_8888) {
                bmp
            } else {
                bmp.copy(Bitmap.Config.ARGB_8888, true).also { bmp.recycle() }
            }
            if (spec.stripGroundShadow || chip != ColorChip.ORIGINAL) {
                val pixels = IntArray(cw * ch)
                mutable.getPixels(pixels, 0, cw, 0, 0, cw, ch)
                if (spec.stripGroundShadow) {
                    PixelEffects.stripGroundShadow(pixels, cw, ch)
                }
                if (chip != ColorChip.ORIGINAL) {
                    PixelEffects.applyColorChip(pixels, cw, ch, chip)
                }
                mutable.setPixels(pixels, 0, cw, 0, 0, cw, ch)
            }
            mutable
        } catch (_: Throwable) {
            null
        } finally {
            regionDecoder?.recycle()
        }
    }

    private fun ensureDecoderLocked(spec: SkinSpec): BitmapRegionDecoder? {
        if (decoder != null && activeSkinId == spec.id && activeImagePath == spec.imagePath && activeIsBuiltIn == spec.isBuiltIn) {
            return decoder
        }
        decoder?.recycle()
        decoder = null
        activeSkinId = spec.id
        activeImagePath = spec.imagePath
        activeIsBuiltIn = spec.isBuiltIn

        val bounds = readImageBounds(spec) ?: return null
        sheetWidth = bounds.first
        sheetHeight = bounds.second

        decoder = runCatching {
            openInputStream(spec)?.use { stream ->
                createRegionDecoder(stream)
            }
        }.getOrNull()
        return decoder
    }

    private fun readImageBounds(spec: SkinSpec): Pair<Int, Int>? {
        val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        openInputStream(spec)?.use { stream ->
            BitmapFactory.decodeStream(stream, null, opts)
        }
        return if (opts.outWidth > 0 && opts.outHeight > 0) {
            Pair(opts.outWidth, opts.outHeight)
        } else {
            null
        }
    }

    private fun openInputStream(spec: SkinSpec): InputStream? {
        return runCatching {
            if (spec.isBuiltIn) {
                context.assets.open(spec.imagePath)
            } else {
                FileInputStream(File(spec.imagePath))
            }
        }.getOrNull()
    }

    @Suppress("DEPRECATION")
    private fun createRegionDecoder(stream: InputStream): BitmapRegionDecoder? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            BitmapRegionDecoder.newInstance(stream)
        } else {
            BitmapRegionDecoder.newInstance(stream, false)
        }
    }
}
