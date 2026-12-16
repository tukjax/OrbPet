package com.orbpet.android.overlay

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.os.Handler
import android.os.Looper
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import com.orbpet.android.core.ColorChip
import com.orbpet.android.core.PetEngine
import com.orbpet.android.core.PixelEffects
import com.orbpet.android.core.SparkKind
import com.orbpet.android.render.SpriteCellCache
import kotlin.math.hypot
import kotlin.math.min

class PetOverlayView(
    context: Context,
    private val spriteCache: SpriteCellCache,
    private val onTapCallback: () -> Unit,
    private val onDoubleTapCallback: () -> Unit,
    private val onLongPressCallback: () -> Unit,
    private val onDragStartCallback: (Float, Float) -> Unit,
    private val onDragMoveCallback: (Float, Float, Double) -> Unit,
    private val onDragEndCallback: () -> Unit
) : View(context) {

    var engine: PetEngine? = null
    var colorChip: ColorChip = ColorChip.ORIGINAL
    var spriteSizePx: Int = 180

    private val density = resources.displayMetrics.density
    private val touchSlop = ViewConfiguration.get(context).scaledTouchSlop.toFloat()
    private val handler = Handler(Looper.getMainLooper())

    private val bitmapPaint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    private val auraPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val ringPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
    }
    private val sparkPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val drawMatrix = Matrix()
    private val heartPath = Path()
    private val starPath = Path()
    private val dstRect = RectF()

    private var cachedAuraChip: ColorChip? = null
    private var cachedAuraRadius: Float = -1f
    private var cachedAuraShader: Shader? = null

    private var downRawX = 0f
    private var downRawY = 0f
    private var lastMoveTimeNs = 0L
    private var isDragging = false
    private var longPressed = false
    private var lastTapUpTimeMs = 0L

    private val longPressRunnable = Runnable {
        if (!isDragging) {
            longPressed = true
            onLongPressCallback()
        }
    }

    init {
        setWillNotDraw(false)
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val eng = engine ?: return
        val spec = eng.activeSkin ?: return

        val cx = width * 0.5f
        val cy = height * 0.5f + (eng.hoverOffsetY * density).toFloat()

        // 1. Subtle hover aura
        val auraAlpha = eng.auraAlpha.coerceIn(0.0, 1.0)
        if (auraAlpha > 0.01) {
            val radius = spriteSizePx * 0.48f
            if (cachedAuraChip != colorChip || cachedAuraRadius != radius || cachedAuraShader == null) {
                val (r, g, b) = PixelEffects.chipAuraRgb(colorChip)
                cachedAuraChip = colorChip
                cachedAuraRadius = radius
                cachedAuraShader = RadialGradient(
                    0f, 0f, radius.coerceAtLeast(1f),
                    intArrayOf(
                        Color.argb(110, r, g, b),
                        Color.argb(40, r, g, b),
                        Color.argb(0, r, g, b)
                    ),
                    floatArrayOf(0f, 0.55f, 1f),
                    Shader.TileMode.CLAMP
                )
            }
            auraPaint.shader = cachedAuraShader
            auraPaint.alpha = (auraAlpha * 255).toInt().coerceIn(0, 255)
            canvas.save()
            canvas.translate(cx, cy + spriteSizePx * 0.06f)
            canvas.drawCircle(0f, 0f, radius, auraPaint)
            canvas.restore()
        }

        // 2. Energy rings
        for (ring in eng.rings) {
            if (ring.life <= 0.0) continue
            ringPaint.color = if (ring.warm) {
                Color.rgb(255, 190, 120)
            } else {
                Color.rgb(130, 220, 255)
            }
            ringPaint.alpha = (ring.life * 0.75 * 255).toInt().coerceIn(0, 255)
            ringPaint.strokeWidth = 2.2f * density
            canvas.drawCircle(cx, cy, (ring.radius * density).toFloat(), ringPaint)
        }

        // 3. Sprite cell bitmap (lock-free memory read + aspect-fit + optional horizontal mirror)
        val cell = spriteCache.getCellFast(spec, eng.row, eng.frame, colorChip)
        if (cell != null && !cell.isRecycled) {
            val cw = cell.width.toFloat().coerceAtLeast(1f)
            val ch = cell.height.toFloat().coerceAtLeast(1f)
            val fitScale = min(spriteSizePx / cw, spriteSizePx / ch)
            val dstW = cw * fitScale
            val dstH = ch * fitScale

            canvas.save()
            if (eng.facingLeft) {
                canvas.scale(-1f, 1f, cx, cy)
            }
            dstRect.set(cx - dstW * 0.5f, cy - dstH * 0.5f, cx + dstW * 0.5f, cy + dstH * 0.5f)
            drawMatrix.reset()
            drawMatrix.postScale(dstW / cw, dstH / ch)
            drawMatrix.postTranslate(dstRect.left, dstRect.top)
            canvas.drawBitmap(cell, drawMatrix, bitmapPaint)
            canvas.restore()
        }

        // 4. Particles (Glow / Star / Heart)
        for (sp in eng.sparks) {
            if (sp.life <= 0.0) continue
            val px = cx + (sp.x * density).toFloat()
            val py = cy + (sp.y * density).toFloat()
            val sz = (sp.size * density).toFloat()
            val alpha = (sp.life * 0.95 * 255).toInt().coerceIn(0, 255)
            sparkPaint.alpha = alpha
            when (sp.kind) {
                SparkKind.HEART -> {
                    sparkPaint.color = Color.rgb(255, 115, 165)
                    drawHeart(canvas, px, py, sz * 1.15f)
                }
                SparkKind.STAR -> {
                    sparkPaint.color = Color.rgb(255, 232, 130)
                    drawFourPointStar(canvas, px, py, sz * 1.3f)
                }
                SparkKind.GLOW -> {
                    sparkPaint.color = Color.rgb(145, 230, 255)
                    canvas.drawCircle(px, py, sz * 0.9f, sparkPaint)
                }
            }
        }
    }

    private fun drawFourPointStar(canvas: Canvas, cx: Float, cy: Float, r: Float) {
        val inner = r * 0.35f
        starPath.reset()
        starPath.moveTo(cx, cy - r)
        starPath.lineTo(cx + inner, cy - inner)
        starPath.lineTo(cx + r, cy)
        starPath.lineTo(cx + inner, cy + inner)
        starPath.lineTo(cx, cy + r)
        starPath.lineTo(cx - inner, cy + inner)
        starPath.lineTo(cx - r, cy)
        starPath.lineTo(cx - inner, cy - inner)
        starPath.close()
        canvas.drawPath(starPath, sparkPaint)
    }

    private fun drawHeart(canvas: Canvas, cx: Float, cy: Float, r: Float) {
        heartPath.reset()
        heartPath.moveTo(cx, cy + r * 0.7f)
        heartPath.cubicTo(cx - r * 1.1f, cy, cx - r * 0.8f, cy - r * 0.85f, cx, cy - r * 0.25f)
        heartPath.cubicTo(cx + r * 0.8f, cy - r * 0.85f, cx + r * 1.1f, cy, cx, cy + r * 0.7f)
        heartPath.close()
        canvas.drawPath(heartPath, sparkPaint)
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                downRawX = event.rawX
                downRawY = event.rawY
                lastMoveTimeNs = System.nanoTime()
                isDragging = false
                longPressed = false
                handler.removeCallbacks(longPressRunnable)
                handler.postDelayed(longPressRunnable, 450L)
                return true
            }
            MotionEvent.ACTION_MOVE -> {
                val dist = hypot(event.rawX - downRawX, event.rawY - downRawY)
                if (!isDragging && dist > touchSlop) {
                    isDragging = true
                    handler.removeCallbacks(longPressRunnable)
                    onDragStartCallback(downRawX, downRawY)
                }
                if (isDragging) {
                    val nowNs = System.nanoTime()
                    val dt = ((nowNs - lastMoveTimeNs) / 1_000_000_000.0).coerceIn(0.001, 0.1)
                    lastMoveTimeNs = nowNs
                    onDragMoveCallback(event.rawX, event.rawY, dt)
                }
                return true
            }
            MotionEvent.ACTION_UP -> {
                handler.removeCallbacks(longPressRunnable)
                if (isDragging) {
                    isDragging = false
                    onDragEndCallback()
                } else if (!longPressed) {
                    val nowMs = System.currentTimeMillis()
                    if (nowMs - lastTapUpTimeMs <= 270L) {
                        lastTapUpTimeMs = 0L
                        onDoubleTapCallback()
                    } else {
                        lastTapUpTimeMs = nowMs
                        onTapCallback()
                    }
                }
                return true
            }
            MotionEvent.ACTION_CANCEL -> {
                handler.removeCallbacks(longPressRunnable)
                if (isDragging) {
                    isDragging = false
                    onDragEndCallback()
                }
                return true
            }
        }
        return super.onTouchEvent(event)
    }

    override fun onDetachedFromWindow() {
        handler.removeCallbacks(longPressRunnable)
        super.onDetachedFromWindow()
    }
}
