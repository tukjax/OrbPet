package com.orbpet.android.render

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapRegionDecoder
import android.graphics.Rect
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.LruCache
import com.orbpet.android.core.ColorChip
import com.orbpet.android.core.PixelEffects
import com.orbpet.android.core.SkinSpec
import com.orbpet.android.core.SpriteBudget
import java.io.File
import java.io.FileInputStream
import java.io.InputStream
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicLong
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Pre-slices the active sprite sheet once on a background thread and serves frames
 * lock-free from memory on the UI thread (zero main-thread PNG decoding or pixel loops).
 */
class SpriteCellCache(private val context: Context) {

    private class LoadedSkinFrames(
        val skinId: String,
        val imagePath: String,
        val chipId: String,
        val rows: Int,
        val cols: Int,
        val frames: Array<Array<Bitmap?>>
    )

    @Volatile
    private var activeFrames: LoadedSkinFrames? = null

    private val thumbCache = LruCache<String, Bitmap>(32)
    private val loadGeneration = AtomicLong(0L)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val workerExecutor: ExecutorService = Executors.newSingleThreadExecutor { r ->
        Thread(r, "OrbPet-SpriteWorker").apply { isDaemon = true }
    }

    /**
     * Pure O(1) lock-free memory lookup for PetOverlayView.onDraw().
     * Falls back safely to the previous loaded skin frames while a new skin/chip loads in background.
     */
    fun getCellFast(spec: SkinSpec, row: Int, frame: Int, chip: ColorChip): Bitmap? {
        val loaded = activeFrames ?: return null
        val r = row.coerceIn(0, loaded.rows - 1)
        val c = ((frame % loaded.cols) + loaded.cols) % loaded.cols
        val rowArr = loaded.frames[r]
        return rowArr[c]
    }

    /**
     * Decodes and pre-slices the active skin sheet in background, applying StripGroundShadow and ColorChip once.
     */
    fun prepareActiveSkinAsync(spec: SkinSpec, chip: ColorChip, onReady: () -> Unit) {
        val current = activeFrames
        if (current != null &&
            current.skinId == spec.id &&
            current.imagePath == spec.imagePath &&
            current.chipId == chip.id
        ) {
            if (Looper.myLooper() == Looper.getMainLooper()) {
                onReady()
            } else {
                mainHandler.post(onReady)
            }
            return
        }

        val gen = loadGeneration.incrementAndGet()
        workerExecutor.execute {
            if (gen != loadGeneration.get()) return@execute
            val loaded = runCatching { decodeAndSliceSheet(spec, chip, gen) }.getOrNull() ?: return@execute
            if (gen != loadGeneration.get()) return@execute
            activeFrames = loaded
            mainHandler.post(onReady)
        }
    }

    fun getCachedThumbnail(spec: SkinSpec, chip: ColorChip = ColorChip.ORIGINAL, sizePx: Int = 128): Bitmap? {
        val key = thumbKey(spec, chip, sizePx)
        return thumbCache.get(key)?.takeIf { !it.isRecycled }
    }

    fun getThumbnailAsync(
        spec: SkinSpec,
        chip: ColorChip = ColorChip.ORIGINAL,
        sizePx: Int = 128,
        onLoaded: (Bitmap?) -> Unit
    ) {
        getCachedThumbnail(spec, chip, sizePx)?.let { cached ->
            if (Looper.myLooper() == Looper.getMainLooper()) {
                onLoaded(cached)
            } else {
                mainHandler.post { onLoaded(cached) }
            }
            return
        }

        val key = thumbKey(spec, chip, sizePx)
        workerExecutor.execute {
            val existing = thumbCache.get(key)?.takeIf { !it.isRecycled }
            if (existing != null) {
                mainHandler.post { onLoaded(existing) }
                return@execute
            }
            val cell = decodeSingleCellDirect(spec, 0, 0, chip)
            val scaled = if (cell != null) {
                val bmp = Bitmap.createScaledBitmap(cell, sizePx, sizePx, true)
                if (bmp != cell) cell.recycle()
                thumbCache.put(key, bmp)
                bmp
            } else {
                null
            }
            mainHandler.post { onLoaded(scaled) }
        }
    }

    fun clearAll() {
        loadGeneration.incrementAndGet()
        activeFrames = null
        thumbCache.evictAll()
    }

    fun clearThumbnails() {
        thumbCache.evictAll()
    }

    fun release() {
        clearAll()
        workerExecutor.shutdownNow()
    }

    private fun thumbKey(spec: SkinSpec, chip: ColorChip, sizePx: Int): String {
        return "${spec.id}:${spec.imagePath}:${chip.id}:$sizePx"
    }

    private fun decodeAndSliceSheet(spec: SkinSpec, chip: ColorChip, gen: Long): LoadedSkinFrames? {
        val bounds = readImageBounds(spec) ?: return null
        val origW = bounds.first
        val origH = bounds.second
        val sampleSize = SpriteBudget.computeSheetSampleSize(origW, origH)

        val decodeOpts = BitmapFactory.Options().apply {
            inScaled = false
            inPreferredConfig = Bitmap.Config.ARGB_8888
            inSampleSize = sampleSize
        }
        val sheet = openInputStream(spec)?.use { stream ->
            BitmapFactory.decodeStream(stream, null, decodeOpts)
        } ?: return null

        try {
            if (gen != loadGeneration.get()) return null

            val sw = sheet.width
            val sh = sheet.height
            if (sw <= 0 || sh <= 0) return null

            val rows = max(1, spec.rows)
            val cols = max(1, spec.cols)
            val scaleX = sw.toDouble() / origW.toDouble()
            val scaleY = sh.toDouble() / origH.toDouble()
            val cellW = max(1, (spec.cellSize * scaleX).roundToInt()).coerceAtMost(sw)
            val cellH = max(1, (spec.cellSize * scaleY).roundToInt()).coerceAtMost(sh)
            val targetCellW = SpriteBudget.computeTargetCellPx(cellW)
            val targetCellH = SpriteBudget.computeTargetCellPx(cellH)

            val needPixelPass = spec.stripGroundShadow || chip != ColorChip.ORIGINAL
            var pixelScratch: IntArray? = null
            val frames = Array(rows) { arrayOfNulls<Bitmap>(cols) }

            for (r in 0 until rows) {
                if (gen != loadGeneration.get()) return null
                val srcY = (r * cellH).coerceIn(0, max(0, sh - cellH))
                val ch = min(cellH, sh - srcY)
                for (c in 0 until cols) {
                    val srcX = (c * cellW).coerceIn(0, max(0, sw - cellW))
                    val cw = min(cellW, sw - srcX)
                    if (cw <= 0 || ch <= 0) continue

                    val sliced = Bitmap.createBitmap(sheet, srcX, srcY, cw, ch)
                    var cell = if (cw != targetCellW || ch != targetCellH) {
                        val dstW = max(1, (cw * targetCellW.toDouble() / cellW).roundToInt())
                        val dstH = max(1, (ch * targetCellH.toDouble() / cellH).roundToInt())
                        Bitmap.createScaledBitmap(sliced, dstW, dstH, true).also {
                            if (it != sliced) sliced.recycle()
                        }
                    } else {
                        sliced
                    }

                    if (needPixelPass) {
                        if (!cell.isMutable || cell.config != Bitmap.Config.ARGB_8888) {
                            val copy = cell.copy(Bitmap.Config.ARGB_8888, true)
                            cell.recycle()
                            cell = copy
                        }
                        val pw = cell.width
                        val ph = cell.height
                        val needLen = pw * ph
                        val buf = pixelScratch?.takeIf { it.size >= needLen }
                            ?: IntArray(needLen).also { pixelScratch = it }
                        cell.getPixels(buf, 0, pw, 0, 0, pw, ph)
                        if (spec.stripGroundShadow) {
                            PixelEffects.stripGroundShadow(buf, pw, ph)
                        }
                        if (chip != ColorChip.ORIGINAL) {
                            PixelEffects.applyColorChip(buf, pw, ph, chip)
                        }
                        cell.setPixels(buf, 0, pw, 0, 0, pw, ph)
                    }

                    cell.prepareToDraw()
                    frames[r][c] = cell
                }
            }

            return LoadedSkinFrames(
                skinId = spec.id,
                imagePath = spec.imagePath,
                chipId = chip.id,
                rows = rows,
                cols = cols,
                frames = frames
            )
        } finally {
            if (!sheet.isRecycled) {
                sheet.recycle()
            }
        }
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
