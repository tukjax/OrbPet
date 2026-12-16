package com.orbpet.android.core

import java.util.Random
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.pow
import kotlin.math.sin

enum class SparkKind {
    GLOW,
    STAR,
    HEART
}

data class Spark(
    var x: Double,
    var y: Double,
    var vx: Double,
    var vy: Double,
    var life: Double,
    var size: Double,
    val kind: SparkKind
)

data class EnergyRing(
    var radius: Double,
    val maxRadius: Double,
    var life: Double,
    val warm: Boolean
)

data class WorkBounds(
    val minX: Double,
    val minY: Double,
    val maxX: Double,
    val maxY: Double
)

/**
 * 60Hz pet physics, 15 autonomous behaviors, drag/throw momentum, bond progression,
 * work context awareness, and speech bubble scheduling in logical dp coordinates.
 */
class PetEngine(
    bounds: WorkBounds,
    canvasW: Int,
    canvasH: Int,
    var activeSkin: SkinSpec?,
    seed: Long = System.nanoTime(),
    nowMs: Long = System.currentTimeMillis()
) {
    var bounds: WorkBounds = if (bounds.maxX <= bounds.minX || bounds.maxY <= bounds.minY) {
        WorkBounds(0.0, 0.0, 390.0, 800.0)
    } else {
        bounds
    }
        private set

    var canvasW: Int = max(64, canvasW)
        private set
    var canvasH: Int = max(64, canvasH)
        private set

    var x: Double
    var y: Double
    var vx: Double = 0.0
    var vy: Double = 0.0

    var mode: MovementMode = MovementMode.ROAM
    var paused: Boolean = false
    var dragging: Boolean = false
    var sleepy: Boolean = false
    var facingLeft: Boolean = false

    // Animation state
    var row: Int = 0
        private set
    var frame: Int = 0
        private set
    private var frameAccum: Double = 0.0
    var hoverPhase: Double = 0.0
        private set
    var hoverOffsetY: Double = 0.0
        private set
    var auraAlpha: Double = 0.55
        private set

    // Behavior state machine
    var activeBehavior: BehaviorIntent = BehaviorIntent.ROAM
        private set
    private var behaviorElapsed: Double = 0.0
    private var behaviorDuration: Double = 3.5
    private var behaviorOriginX: Double = 0.0
    private var behaviorOriginY: Double = 0.0
    private var behaviorDir: Double = 1.0
    private var nextIntentAtMs: Long = nowMs + 2000L

    // Bond & work context
    var bondScore: Int = 0
    var workContext: WorkContext = WorkContext.NORMAL

    // Speech bubble state
    var bubbleText: String = ""
        private set
    private var bubbleUntilMs: Long = 0L
    var nextSpeechAtMs: Long = nowMs + 36_000L

    // Visual particles
    val sparks: MutableList<Spark> = ArrayList()
    val rings: MutableList<EnergyRing> = ArrayList()

    // Pointer / follow target
    var cursorX: Double = 0.0
    var cursorY: Double = 0.0
    var hasCursor: Boolean = false

    // Drag throw tracking
    private var dragLastX: Double = 0.0
    private var dragLastY: Double = 0.0

    private val rng = Random(seed)

    init {
        x = max(this.bounds.minX, this.bounds.maxX - this.canvasW - 16.0)
        y = max(this.bounds.minY, this.bounds.maxY - this.canvasH - 48.0)
        clampToBounds()
    }

    fun bondTier(): Int = when {
        bondScore >= 60 -> 3
        bondScore >= 25 -> 2
        bondScore >= 8 -> 1
        else -> 0
    }

    fun setCanvasSize(w: Int, h: Int) {
        val safeW = max(64, w)
        val safeH = max(64, h)
        val cx = x + canvasW * 0.5
        val cy = y + canvasH * 0.5
        canvasW = safeW
        canvasH = safeH
        x = cx - safeW * 0.5
        y = cy - safeH * 0.5
        clampToBounds()
    }

    fun updateBounds(newBounds: WorkBounds) {
        if (newBounds.maxX <= newBounds.minX || newBounds.maxY <= newBounds.minY) return
        bounds = newBounds
        clampToBounds()
    }

    fun setCursor(cx: Double, cy: Double) {
        cursorX = cx
        cursorY = cy
        hasCursor = true
    }

    fun setMovementMode(nextMode: MovementMode, nowMs: Long = System.currentTimeMillis()): String {
        mode = nextMode
        paused = false
        sleepy = false
        if (nextMode == MovementMode.FOLLOW) {
            spawnRing(warm = false)
            val line = DialogueResolver.resolveFollowOn(activeDialogue())
            showBubble(line, 4000L, nowMs)
            return line
        }
        pickNextBehavior(nowMs)
        return ""
    }

    private fun activeDialogue(): SkinDialogue? = activeSkin?.dialogue

    fun showBubble(text: String, durationMs: Long, nowMs: Long = System.currentTimeMillis()) {
        if (text.isEmpty()) return
        bubbleText = text
        bubbleUntilMs = nowMs + durationMs
    }

    fun clearBubble() {
        bubbleText = ""
        bubbleUntilMs = 0L
    }

    fun onTap(nowMs: Long = System.currentTimeMillis()): String {
        bondScore++
        sleepy = false
        spawnRing(warm = true)
        spawnSparks(SparkKind.STAR, 6)
        if (bondTier() >= 2) {
            spawnSparks(SparkKind.HEART, 3)
        }
        triggerBehavior(BehaviorIntent.JUMP, nowMs)
        val pool = DialogueResolver.resolveClickPool(activeDialogue(), bondTier())
        val line = pool[rng.nextInt(pool.size)]
        showBubble(line, 4000L, nowMs)
        return line
    }

    fun onShake(nowMs: Long = System.currentTimeMillis()): String {
        bondScore++
        sleepy = false
        spawnRing(warm = false)
        spawnSparks(SparkKind.STAR, 8)
        triggerBehavior(BehaviorIntent.DOUBLE_HOP_CHEER, nowMs)
        val pool = DialogueResolver.resolveClickPool(activeDialogue(), bondTier())
        val line = pool[rng.nextInt(pool.size)]
        showBubble(line, 4000L, nowMs)
        return line
    }

    fun onDragStart(screenX: Double, screenY: Double) {
        dragging = true
        sleepy = false
        vx = 0.0
        vy = 0.0
        dragLastX = screenX
        dragLastY = screenY
    }

    fun onDragMove(screenX: Double, screenY: Double, dt: Double) {
        if (!dragging) return
        val dx = screenX - dragLastX
        val dy = screenY - dragLastY
        x += dx
        y += dy
        if (dt > 0.001) {
            val instVX = (dx / dt).coerceIn(-1200.0, 1200.0)
            val instVY = (dy / dt).coerceIn(-1200.0, 1200.0)
            vx = vx * 0.45 + instVX * 0.55
            vy = vy * 0.45 + instVY * 0.55
        }
        if (dx < -1.5) {
            facingLeft = true
        } else if (dx > 1.5) {
            facingLeft = false
        }
        dragLastX = screenX
        dragLastY = screenY
        clampToBounds()
    }

    fun onDragEnd(nowMs: Long = System.currentTimeMillis()) {
        if (!dragging) return
        dragging = false
        activeBehavior = BehaviorIntent.ROAM
        behaviorElapsed = 0.0
        behaviorDuration = 1.4
        nextIntentAtMs = nowMs + 1400L
    }

    fun triggerBehavior(intent: BehaviorIntent, nowMs: Long = System.currentTimeMillis()) {
        activeBehavior = intent
        behaviorElapsed = 0.0
        behaviorOriginX = x
        behaviorOriginY = y
        behaviorDir = if (rng.nextBoolean()) 1.0 else -1.0

        when (intent) {
            BehaviorIntent.HOVER -> {
                behaviorDuration = 2.6 + rng.nextDouble() * 1.8
                vx *= 0.2
                vy *= 0.2
            }
            BehaviorIntent.JUMP -> behaviorDuration = 1.0
            BehaviorIntent.SPIN -> behaviorDuration = 1.6
            BehaviorIntent.SCAN -> behaviorDuration = 2.4
            BehaviorIntent.ORBIT -> behaviorDuration = 3.2
            BehaviorIntent.CHARGE_AURA -> {
                behaviorDuration = 2.2
                spawnRing(warm = false)
                spawnSparks(SparkKind.GLOW, 8)
            }
            BehaviorIntent.FIGURE8 -> behaviorDuration = 4.0
            BehaviorIntent.WALL_SLIDE -> behaviorDuration = 2.8
            BehaviorIntent.DIVE_PULLUP -> behaviorDuration = 2.0
            BehaviorIntent.PEEK_NOD -> behaviorDuration = 2.0
            BehaviorIntent.CURIOUS_APPROACH -> behaviorDuration = 2.8
            BehaviorIntent.DOUBLE_HOP_CHEER -> {
                behaviorDuration = 1.5
                spawnSparks(SparkKind.STAR, 7)
            }
            BehaviorIntent.SPIRAL_STAR -> {
                behaviorDuration = 2.8
                spawnSparks(SparkKind.STAR, 10)
            }
            BehaviorIntent.HEART_SPARK -> {
                behaviorDuration = 2.2
                spawnRing(warm = true)
                spawnSparks(SparkKind.HEART, 8)
            }
            BehaviorIntent.ROAM -> {
                behaviorDuration = 3.2 + rng.nextDouble() * 3.0
                val angle = rng.nextDouble() * PI * 2.0
                val speed = 65.0 + rng.nextDouble() * 65.0
                vx = cos(angle) * speed
                vy = sin(angle) * speed * 0.65
            }
        }
        nextIntentAtMs = nowMs + (behaviorDuration * 1000.0).toLong()
    }

    private fun pickNextBehavior(nowMs: Long) {
        val allowed = BehaviorIntent.allowed(bondTier())
        if (workContext == WorkContext.TYPING && rng.nextDouble() < 0.65) {
            triggerBehavior(BehaviorIntent.HOVER, nowMs)
            return
        }
        if (rng.nextDouble() < 0.42) {
            triggerBehavior(BehaviorIntent.ROAM, nowMs)
            return
        }
        val choice = allowed[rng.nextInt(allowed.size)]
        triggerBehavior(choice, nowMs)
    }

    fun updateWorkContext(idleSec: Double, localHour: Int, nowMs: Long = System.currentTimeMillis()): String {
        val prev = workContext
        val next = if (idleSec >= 180.0) {
            sleepy = true
            WorkContext.REST
        } else {
            sleepy = false
            when {
                localHour >= 23 || localHour < 5 -> WorkContext.LATE_NIGHT
                idleSec < 4.0 -> WorkContext.TYPING
                else -> WorkContext.NORMAL
            }
        }
        workContext = next
        if (prev == next) return ""

        val pool: List<String> = when {
            prev == WorkContext.REST && next != WorkContext.REST ->
                DialogueResolver.resolveWelcomeBackLines(activeDialogue())
            next == WorkContext.REST ->
                DialogueResolver.resolveRestLines(activeDialogue())
            next == WorkContext.LATE_NIGHT ->
                DialogueResolver.resolveLateNightPool(activeDialogue(), bondTier())
            next == WorkContext.TYPING && rng.nextDouble() < 0.35 ->
                DialogueResolver.resolveTypingPool(activeDialogue(), bondTier())
            else -> emptyList()
        }
        if (pool.isNotEmpty()) {
            val line = pool[rng.nextInt(pool.size)]
            showBubble(line, 5000L, nowMs)
            return line
        }
        return ""
    }

    fun step(dtRaw: Double, nowMs: Long = System.currentTimeMillis()) {
        if (dtRaw <= 0.0) return
        val dt = minOf(dtRaw, 0.1)

        hoverPhase += dt * 3.2
        hoverOffsetY = if (sleepy) {
            sin(hoverPhase * 0.45) * 2.5
        } else {
            sin(hoverPhase) * 5.0
        }

        if (bubbleText.isNotEmpty() && bubbleUntilMs > 0L && nowMs > bubbleUntilMs) {
            clearBubble()
        }

        if (!paused && !dragging && !sleepy && bubbleText.isEmpty() && nowMs > nextSpeechAtMs) {
            val pool = if (workContext == WorkContext.LATE_NIGHT) {
                DialogueResolver.resolveLateNightPool(activeDialogue(), bondTier())
            } else {
                DialogueResolver.resolveRoamPool(activeDialogue(), bondTier())
            }
            if (pool.isNotEmpty()) {
                showBubble(pool[rng.nextInt(pool.size)], 4500L, nowMs)
            }
            nextSpeechAtMs = nowMs + (48 + rng.nextInt(36)) * 1000L
        }

        stepParticles(dt)

        if (dragging) {
            updateAnimation(dt, walking = false)
            return
        }

        if (paused || sleepy) {
            val decay = 0.86.pow(dt * 60.0)
            vx *= decay
            vy *= decay
            x += vx * dt
            y += vy * dt
            clampToBounds()
            auraAlpha = 0.35 + 0.15 * sin(hoverPhase * 0.6)
            updateAnimation(dt * 0.5, walking = false)
            return
        }

        if (mode == MovementMode.FOLLOW && hasCursor) {
            val targetX = cursorX - canvasW * 0.5
            val targetY = cursorY - canvasH * 0.5
            val dx = targetX - x
            val dy = targetY - y
            val dist = hypot(dx, dy)
            if (dist > 42.0) {
                val speed = (dist * 2.8).coerceIn(70.0, 420.0)
                vx = (dx / dist) * speed
                vy = (dy / dist) * speed
            } else {
                val decay = 0.84.pow(dt * 60.0)
                vx *= decay
                vy *= decay
            }
            x += vx * dt
            y += vy * dt
            clampToBounds()
            auraAlpha = 0.65 + 0.2 * sin(hoverPhase)
            updateDirectionAndAnim(dt)
            return
        }

        behaviorElapsed += dt
        if (nowMs >= nextIntentAtMs || behaviorElapsed >= behaviorDuration) {
            pickNextBehavior(nowMs)
        }

        stepBehavior(dt)
        clampToBounds()
        updateDirectionAndAnim(dt)
    }

    private fun stepBehavior(dt: Double) {
        val t = behaviorElapsed
        val p = if (behaviorDuration > 0.0) (t / behaviorDuration).coerceIn(0.0, 1.0) else 0.0
        auraAlpha = 0.50 + 0.18 * sin(hoverPhase)

        when (activeBehavior) {
            BehaviorIntent.HOVER -> {
                val decay = 0.90.pow(dt * 60.0)
                vx *= decay
                vy *= decay
                x += vx * dt
                y += vy * dt
            }
            BehaviorIntent.JUMP -> {
                hoverOffsetY -= abs(sin(p * PI)) * 34.0
                x += vx * 0.35 * dt
                vx *= 0.94.pow(dt * 60.0)
            }
            BehaviorIntent.DOUBLE_HOP_CHEER -> {
                hoverOffsetY -= abs(sin(p * PI * 2.0)) * 28.0
                auraAlpha = 0.85
            }
            BehaviorIntent.SPIN -> {
                if ((t * 10.0).toInt() % 2 == 0) {
                    facingLeft = !facingLeft
                }
                hoverOffsetY -= sin(p * PI) * 14.0
            }
            BehaviorIntent.SCAN -> {
                facingLeft = sin(p * PI * 2.0) < 0.0
                vx = cos(p * PI * 2.0) * 32.0
                x += vx * dt
            }
            BehaviorIntent.ORBIT -> {
                val ang = p * PI * 2.0 * behaviorDir
                vx = -sin(ang) * 95.0
                vy = cos(ang) * 55.0
                x += vx * dt
                y += vy * dt
            }
            BehaviorIntent.CHARGE_AURA -> {
                auraAlpha = 0.65 + 0.35 * sin(p * PI * 4.0)
                hoverOffsetY -= sin(p * PI) * 10.0
            }
            BehaviorIntent.FIGURE8 -> {
                val ang = p * PI * 2.0
                vx = cos(ang) * 115.0 * behaviorDir
                vy = cos(2.0 * ang) * 65.0
                x += vx * dt
                y += vy * dt
            }
            BehaviorIntent.WALL_SLIDE -> {
                vx = 40.0 * behaviorDir
                vy = sin(p * PI * 2.0) * 85.0
                x += vx * dt
                y += vy * dt
            }
            BehaviorIntent.DIVE_PULLUP -> {
                vx = 135.0 * behaviorDir
                vy = cos(p * PI) * 120.0
                x += vx * dt
                y += vy * dt
            }
            BehaviorIntent.PEEK_NOD -> {
                hoverOffsetY += sin(p * PI * 4.0) * 8.0
                vx *= 0.90.pow(dt * 60.0)
            }
            BehaviorIntent.CURIOUS_APPROACH -> {
                if (hasCursor) {
                    val tx = cursorX - canvasW * 0.5
                    val ty = cursorY - canvasH * 0.5
                    val dx = tx - x
                    val dy = ty - y
                    val dist = hypot(dx, dy)
                    if (dist > 110.0) {
                        vx = (dx / dist) * 120.0
                        vy = (dy / dist) * 120.0
                    } else {
                        vx *= 0.88
                        vy *= 0.88
                    }
                }
                x += vx * dt
                y += vy * dt
            }
            BehaviorIntent.SPIRAL_STAR -> {
                val ang = p * PI * 4.0 * behaviorDir
                val r = 70.0 * (1.0 - 0.5 * p)
                vx = -sin(ang) * r
                vy = cos(ang) * r * 0.65
                x += vx * dt
                y += vy * dt
                auraAlpha = 0.85
            }
            BehaviorIntent.HEART_SPARK -> {
                hoverOffsetY -= abs(sin(p * PI * 2.0)) * 18.0
                auraAlpha = 0.90
            }
            BehaviorIntent.ROAM -> {
                x += vx * dt
                y += vy * dt
                val speed = hypot(vx, vy)
                if (speed > 165.0) {
                    val decay = 0.94.pow(dt * 60.0)
                    vx *= decay
                    vy *= decay
                }
            }
        }
    }

    private fun clampToBounds() {
        val maxX = max(bounds.minX, bounds.maxX - canvasW)
        val maxY = max(bounds.minY, bounds.maxY - canvasH)
        if (x < bounds.minX) {
            x = bounds.minX
            if (vx < 0.0) vx = -vx * 0.72
        } else if (x > maxX) {
            x = maxX
            if (vx > 0.0) vx = -vx * 0.72
        }
        if (y < bounds.minY) {
            y = bounds.minY
            if (vy < 0.0) vy = -vy * 0.72
        } else if (y > maxY) {
            y = maxY
            if (vy > 0.0) vy = -vy * 0.72
        }
    }

    private fun updateDirectionAndAnim(dt: Double) {
        if (vx < -8.0) {
            facingLeft = true
        } else if (vx > 8.0) {
            facingLeft = false
        }
        val speed = hypot(vx, vy)
        val walking = speed > 22.0
        val rows = max(1, activeSkin?.rows ?: 1)

        row = when {
            rows >= 6 -> {
                var baseRow = 0
                if (abs(vx) > 12.0 || abs(vy) > 12.0) {
                    if (vy < -24.0) {
                        baseRow = 2
                    } else if (abs(vx) > 18.0) {
                        baseRow = 1
                    }
                }
                if (walking) baseRow + 3 else baseRow
            }
            rows == 2 -> if (walking) 1 else 0
            else -> 0
        }

        updateAnimation(dt, walking)
    }

    private fun updateAnimation(dt: Double, walking: Boolean) {
        val cols = max(1, activeSkin?.cols ?: 1)
        var fps = activeSkin?.effectiveFps() ?: 24.0
        if (walking) fps *= 1.15
        if (fps < 1.0) fps = 1.0
        frameAccum += dt * fps
        if (frameAccum >= 1.0) {
            val steps = frameAccum.toInt()
            frameAccum -= steps
            frame = (frame + steps) % cols
        }
    }

    fun spawnSparks(kind: SparkKind, count: Int) {
        repeat(count) {
            val ang = rng.nextDouble() * PI * 2.0
            val spd = 28.0 + rng.nextDouble() * 55.0
            sparks.add(
                Spark(
                    x = cos(ang) * 14.0,
                    y = sin(ang) * 14.0,
                    vx = cos(ang) * spd,
                    vy = sin(ang) * spd - 22.0,
                    life = 1.0,
                    size = 3.5 + rng.nextDouble() * 3.0,
                    kind = kind
                )
            )
        }
        if (sparks.size > 48) {
            val drop = sparks.size - 48
            repeat(drop) { sparks.removeAt(0) }
        }
    }

    fun spawnRing(warm: Boolean) {
        rings.add(
            EnergyRing(
                radius = 18.0,
                maxRadius = canvasW * 0.44,
                life = 1.0,
                warm = warm
            )
        )
        if (rings.size > 8) {
            val drop = rings.size - 8
            repeat(drop) { rings.removeAt(0) }
        }
    }

    private fun stepParticles(dt: Double) {
        if (sparks.isNotEmpty()) {
            val it = sparks.iterator()
            while (it.hasNext()) {
                val sp = it.next()
                sp.x += sp.vx * dt
                sp.y += sp.vy * dt
                sp.vy += 28.0 * dt
                sp.life -= dt * 1.15
                if (sp.life <= 0.0) {
                    it.remove()
                }
            }
        }
        if (rings.isNotEmpty()) {
            val it = rings.iterator()
            while (it.hasNext()) {
                val rg = it.next()
                rg.radius += (rg.maxRadius - rg.radius) * (dt * 4.5).coerceIn(0.0, 1.0)
                rg.life -= dt * 1.3
                if (rg.life <= 0.0) {
                    it.remove()
                }
            }
        }
    }
}
