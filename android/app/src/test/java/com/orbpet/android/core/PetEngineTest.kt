package com.orbpet.android.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PetEngineTest {
    private val sixRowSkin = SkinSpec(
        id = "starlight_orb",
        name = "星核球",
        isBuiltIn = true,
        imagePath = "sprites/starlight_orb.png",
        cellSize = 256,
        cols = 24,
        rows = 6,
        rowNames = listOf("down", "rightdown", "rightup", "downWalk", "rightdownWalk", "rightupWalk"),
        scaleFactor = 1.0,
        fps = 24.0,
        stripGroundShadow = false,
        dialogue = null
    )

    @Test
    fun testAll15BehaviorsAndBoundsClamping() {
        val bounds = WorkBounds(0.0, 0.0, 400.0, 800.0)
        val engine = PetEngine(bounds, 120, 120, sixRowSkin, seed = 42L, nowMs = 1_000_000L)
        engine.setCursor(200.0, 400.0)

        var now = 1_000_000L
        for (intent in BehaviorIntent.entries) {
            engine.triggerBehavior(intent, now)
            assertEquals(intent, engine.activeBehavior)
            repeat(15) {
                now += 16L
                engine.step(0.016, now)
                assertTrue(engine.x >= bounds.minX && engine.x <= bounds.maxX - engine.canvasW)
                assertTrue(engine.y >= bounds.minY && engine.y <= bounds.maxY - engine.canvasH)
            }
        }
    }

    @Test
    fun testTapDragThrowAndBondTiers() {
        val bounds = WorkBounds(0.0, 0.0, 400.0, 800.0)
        val engine = PetEngine(bounds, 120, 120, sixRowSkin, seed = 7L, nowMs = 10_000L)

        assertEquals(0, engine.bondTier())
        val line = engine.onTap(10_000L)
        assertTrue(line.isNotEmpty())
        assertEquals(1, engine.bondScore)
        assertTrue(engine.sparks.isNotEmpty())
        assertTrue(engine.rings.isNotEmpty())

        engine.bondScore = 25
        assertEquals(2, engine.bondTier())
        engine.bondScore = 60
        assertEquals(3, engine.bondTier())

        // Drag and throw left into wall -> bounce velocity becomes positive
        engine.onDragStart(200.0, 300.0)
        assertTrue(engine.dragging)
        engine.onDragMove(10.0, 300.0, 0.05)
        engine.onDragMove(-100.0, 300.0, 0.05)
        engine.onDragEnd(11_000L)
        assertFalse(engine.dragging)
        engine.step(0.05, 11_050L)
        assertTrue(engine.x >= bounds.minX)
    }

    @Test
    fun testWorkContextTransitions() {
        val bounds = WorkBounds(0.0, 0.0, 400.0, 800.0)
        val engine = PetEngine(bounds, 120, 120, sixRowSkin, seed = 9L, nowMs = 50_000L)

        val restMsg = engine.updateWorkContext(idleSec = 200.0, localHour = 14, nowMs = 51_000L)
        assertTrue(engine.sleepy)
        assertEquals(WorkContext.REST, engine.workContext)
        assertTrue(restMsg.isNotEmpty())

        val backMsg = engine.updateWorkContext(idleSec = 1.0, localHour = 14, nowMs = 52_000L)
        assertFalse(engine.sleepy)
        assertEquals(WorkContext.TYPING, engine.workContext)
        assertTrue(backMsg.isNotEmpty())

        val nightMsg = engine.updateWorkContext(idleSec = 10.0, localHour = 23, nowMs = 53_000L)
        assertEquals(WorkContext.LATE_NIGHT, engine.workContext)
        assertTrue(nightMsg.isNotEmpty())
    }
}
