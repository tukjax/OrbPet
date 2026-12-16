package com.orbpet.android.core

import org.json.JSONArray
import org.json.JSONObject

object CoreConstants {
    const val VERSION = "1.0.1"
    const val DEFAULT_BUILT_IN_SKIN_ID = "starlight_orb"
}

data class SkinDialogue(
    val roam: List<String>? = null,
    val roamTier0: List<String>? = null,
    val roamTier1: List<String>? = null,
    val roamTier2: List<String>? = null,
    val roamTier3: List<String>? = null,
    val click: List<String>? = null,
    val clickWarm: List<String>? = null,
    val typing: List<String>? = null,
    val typingWarm: List<String>? = null,
    val rest: List<String>? = null,
    val welcomeBack: List<String>? = null,
    val lateNight: List<String>? = null,
    val lateNightTier01: List<String>? = null,
    val lateNightTier2: List<String>? = null,
    val lateNightTier3: List<String>? = null,
    val followOn: String? = null,
    val waterTitle: String? = null,
    val waterBody: String? = null,
    val standupTitle: String? = null,
    val standupBody: String? = null
) {
    companion object {
        fun fromJson(obj: JSONObject?): SkinDialogue? {
            if (obj == null) return null
            return SkinDialogue(
                roam = obj.optStringList("roam"),
                roamTier0 = obj.optStringList("roamTier0"),
                roamTier1 = obj.optStringList("roamTier1"),
                roamTier2 = obj.optStringList("roamTier2"),
                roamTier3 = obj.optStringList("roamTier3"),
                click = obj.optStringList("click"),
                clickWarm = obj.optStringList("clickWarm"),
                typing = obj.optStringList("typing"),
                typingWarm = obj.optStringList("typingWarm"),
                rest = obj.optStringList("rest"),
                welcomeBack = obj.optStringList("welcomeBack"),
                lateNight = obj.optStringList("lateNight"),
                lateNightTier01 = obj.optStringList("lateNightTier01"),
                lateNightTier2 = obj.optStringList("lateNightTier2"),
                lateNightTier3 = obj.optStringList("lateNightTier3"),
                followOn = obj.optNullableString("followOn"),
                waterTitle = obj.optNullableString("waterTitle"),
                waterBody = obj.optNullableString("waterBody"),
                standupTitle = obj.optNullableString("standupTitle"),
                standupBody = obj.optNullableString("standupBody")
            )
        }
    }
}

internal fun JSONObject.optNullableString(key: String): String? {
    if (!has(key) || isNull(key)) return null
    return optString(key)
}

internal fun JSONObject.optStringList(key: String): List<String>? {
    if (!has(key) || isNull(key)) return null
    val arr: JSONArray = optJSONArray(key) ?: return null
    val out = ArrayList<String>(arr.length())
    for (i in 0 until arr.length()) {
        if (!arr.isNull(i)) {
            out.add(arr.optString(i, ""))
        }
    }
    return out
}

internal fun JSONObject.optNullableInt(key: String): Int? {
    if (!has(key) || isNull(key)) return null
    return optInt(key)
}

internal fun JSONObject.optNullableDouble(key: String): Double? {
    if (!has(key) || isNull(key)) return null
    val d = optDouble(key)
    return if (d.isNaN()) null else d
}

internal fun JSONObject.optNullableBoolean(key: String): Boolean? {
    if (!has(key) || isNull(key)) return null
    return optBoolean(key)
}

object DialogueResolver {
    val defaultRoamLinesTier0 = listOf(
        "星光充能完毕，随时陪你一起工作 ✨",
        "状态满分，今天也要保持好心情哦~",
        "悬浮核心平稳运行中，桌面巡航模式已开启！",
        "累了的话可以轻轻点我一下放松片刻 ✨",
        "桌面秩序良好，请放心专注手头的事情吧~",
        "微风拂过屏幕，陪你度过高效的一天 🌟"
    )
    val defaultRoamLinesTier1 = listOf(
        "和你待在一起，桌面都变得暖融融的呢~",
        "刚刚巡逻了一圈，一切井井有条 ✨"
    )
    val defaultRoamLinesTier2 = listOf(
        "刚才认真做事的样子超赞的！",
        "需要一点灵感吗？把幸运星光分给你 🌟"
    )
    val defaultRoamLinesTier3 = listOf(
        "有你在屏幕前，每一秒都闪闪发光 ✨",
        "无论多忙，我都会安静陪在你的桌面上~",
        "今天也是元气满满的好日子呀 💖"
    )
    val defaultClickLinesBase = listOf(
        "嗨~ 找我有什么事吗？",
        "收到信号！星核能量满格 ✨",
        "嘿嘿，被轻轻戳了一下，好开心~"
    )
    val defaultClickLinesWarm = listOf(
        "贴贴指尖~ 能量瞬间充满 ✨",
        "最喜欢你偶尔来打招呼啦 💖"
    )
    val defaultTypingCareLinesBase = listOf(
        "检测到你正在专注使用，我在角落安静陪你 ✨",
        "思路全开！已为你开启安静护航模式~"
    )
    val defaultTypingCareLinesWarm = listOf(
        "状态好流畅，今天超棒！",
        "专注的时光最闪耀，我在一旁替你加油 🌟"
    )
    val defaultRestYawnLines = listOf(
        "呼~ 离开一会儿休息了吗？我也轻轻打个盹 💤",
        "记得远眺放松一下眼睛哦，我先帮你守着屏幕 💤"
    )
    val defaultWelcomeBackLines = listOf(
        "欢迎回来！休息好了就继续出发吧 ✨",
        "回来啦！我已经准备好继续陪伴咯 🌟"
    )
    val defaultLateNightLinesTier01 = listOf(
        "这么晚还在忙呀，辛苦了！记得早点休息哦 🌙",
        "夜色很深啦，要注意身体，别熬太晚 🌙"
    )
    val defaultLateNightLinesTier2 = listOf(
        "夜深啦~ 忙完这一段就去好好睡一觉吧 🌙"
    )
    val defaultLateNightLinesTier3 = listOf(
        "星光都快睡着啦，我陪你收尾这一段，早点休息哟 🌙✨"
    )

    const val DEFAULT_FOLLOW_ON_LINE = "跟随模式已开启，紧跟你的指尖咯~"
    const val DEFAULT_WATER_TITLE = "💧 OrbPet · 喝水提醒"
    const val DEFAULT_WATER_BODY = "辛苦啦！喝口温水润润喉，补充一下水分吧~"
    const val DEFAULT_STANDUP_TITLE = "🧍 OrbPet · 起身提醒"
    const val DEFAULT_STANDUP_BODY = "久坐容易累哦~ 站起来舒展肩颈，活动两分钟吧！"

    fun nonEmptyLines(list: List<String>?): List<String>? {
        if (list.isNullOrEmpty()) return null
        val out = list.filter { it.trim().isNotEmpty() }
        return if (out.isEmpty()) null else out
    }

    fun nonEmptyText(text: String?): String? {
        if (text == null || text.trim().isEmpty()) return null
        return text
    }

    private fun firstLines(a: List<String>?, b: List<String>?): List<String>? {
        return nonEmptyLines(a) ?: nonEmptyLines(b)
    }

    private fun firstText(a: String?, b: String?): String? {
        return nonEmptyText(a) ?: nonEmptyText(b)
    }

    fun mergeDialogues(base: SkinDialogue?, override: SkinDialogue?): SkinDialogue? {
        if (base == null) return override
        if (override == null) return base

        val oRoam = nonEmptyLines(override.roam)
        val oRoamT0 = nonEmptyLines(override.roamTier0)
        val mergedRoam = oRoam ?: nonEmptyLines(base.roam)
        val mergedRoamT0 = when {
            oRoamT0 != null -> oRoamT0
            oRoam == null -> nonEmptyLines(base.roamTier0)
            else -> null
        }

        val oLate = nonEmptyLines(override.lateNight)
        val oLateT01 = nonEmptyLines(override.lateNightTier01)
        val mergedLate = oLate ?: nonEmptyLines(base.lateNight)
        val mergedLateT01 = when {
            oLateT01 != null -> oLateT01
            oLate == null -> nonEmptyLines(base.lateNightTier01)
            else -> null
        }

        return SkinDialogue(
            roam = mergedRoam,
            roamTier0 = mergedRoamT0,
            roamTier1 = firstLines(override.roamTier1, base.roamTier1),
            roamTier2 = firstLines(override.roamTier2, base.roamTier2),
            roamTier3 = firstLines(override.roamTier3, base.roamTier3),
            click = firstLines(override.click, base.click),
            clickWarm = firstLines(override.clickWarm, base.clickWarm),
            typing = firstLines(override.typing, base.typing),
            typingWarm = firstLines(override.typingWarm, base.typingWarm),
            rest = firstLines(override.rest, base.rest),
            welcomeBack = firstLines(override.welcomeBack, base.welcomeBack),
            lateNight = mergedLate,
            lateNightTier01 = mergedLateT01,
            lateNightTier2 = firstLines(override.lateNightTier2, base.lateNightTier2),
            lateNightTier3 = firstLines(override.lateNightTier3, base.lateNightTier3),
            followOn = firstText(override.followOn, base.followOn),
            waterTitle = firstText(override.waterTitle, base.waterTitle),
            waterBody = firstText(override.waterBody, base.waterBody),
            standupTitle = firstText(override.standupTitle, base.standupTitle),
            standupBody = firstText(override.standupBody, base.standupBody)
        )
    }

    private fun resolvedLines(custom: List<String>?, fallback: List<String>): List<String> {
        return nonEmptyLines(custom) ?: fallback
    }

    private fun resolvedText(custom: String?, fallback: String): String {
        return nonEmptyText(custom) ?: fallback
    }

    fun resolveRoamPool(d: SkinDialogue?, tier: Int): List<String> {
        val customT0 = if (d != null) nonEmptyLines(d.roamTier0) ?: nonEmptyLines(d.roam) else null
        val pool = ArrayList(customT0 ?: defaultRoamLinesTier0)
        if (tier >= 1) pool.addAll(resolvedLines(d?.roamTier1, defaultRoamLinesTier1))
        if (tier >= 2) pool.addAll(resolvedLines(d?.roamTier2, defaultRoamLinesTier2))
        if (tier >= 3) pool.addAll(resolvedLines(d?.roamTier3, defaultRoamLinesTier3))
        return pool
    }

    fun resolveClickPool(d: SkinDialogue?, tier: Int): List<String> {
        val base = resolvedLines(d?.click, defaultClickLinesBase)
        if (tier >= 2) {
            return base + resolvedLines(d?.clickWarm, defaultClickLinesWarm)
        }
        return base
    }

    fun resolveTypingPool(d: SkinDialogue?, tier: Int): List<String> {
        val base = resolvedLines(d?.typing, defaultTypingCareLinesBase)
        if (tier >= 2) {
            return base + resolvedLines(d?.typingWarm, defaultTypingCareLinesWarm)
        }
        return base
    }

    fun resolveRestLines(d: SkinDialogue?): List<String> {
        return resolvedLines(d?.rest, defaultRestYawnLines)
    }

    fun resolveWelcomeBackLines(d: SkinDialogue?): List<String> {
        return resolvedLines(d?.welcomeBack, defaultWelcomeBackLines)
    }

    fun resolveLateNightPool(d: SkinDialogue?, tier: Int): List<String> {
        val t01 = if (d != null) {
            nonEmptyLines(d.lateNightTier01) ?: nonEmptyLines(d.lateNight) ?: defaultLateNightLinesTier01
        } else {
            defaultLateNightLinesTier01
        }
        val t2 = resolvedLines(d?.lateNightTier2, defaultLateNightLinesTier2)
        val t3 = resolvedLines(d?.lateNightTier3, defaultLateNightLinesTier3)

        return when {
            tier >= 3 -> t3 + t2
            tier == 2 -> t2 + t01
            else -> t01
        }
    }

    fun resolveFollowOn(d: SkinDialogue?): String {
        return resolvedText(d?.followOn, DEFAULT_FOLLOW_ON_LINE)
    }

    fun resolveReminderTitle(d: SkinDialogue?, kind: ReminderKind): String {
        return if (kind == ReminderKind.WATER) {
            resolvedText(d?.waterTitle, DEFAULT_WATER_TITLE)
        } else {
            resolvedText(d?.standupTitle, DEFAULT_STANDUP_TITLE)
        }
    }

    fun resolveReminderBody(d: SkinDialogue?, kind: ReminderKind): String {
        return if (kind == ReminderKind.WATER) {
            resolvedText(d?.waterBody, DEFAULT_WATER_BODY)
        } else {
            resolvedText(d?.standupBody, DEFAULT_STANDUP_BODY)
        }
    }
}

data class SkinGroupEntry(
    val id: String,
    val title: String
)

data class PackSkinEntry(
    val id: String,
    val name: String,
    val group: String? = null,
    val image: String? = null,
    val cellSize: Int? = null,
    val cols: Int? = null,
    val rows: Int? = null,
    val rowNames: List<String>? = null,
    val scaleFactor: Double? = null,
    val fps: Double? = null,
    val stripGroundShadow: Boolean? = null,
    val dialogue: SkinDialogue? = null
)

data class SkinPackManifest(
    val packName: String? = null,
    val cellSize: Int? = null,
    val cols: Int? = null,
    val rows: Int? = null,
    val rowNames: List<String>? = null,
    val fps: Double? = null,
    val spritesDir: String? = null,
    val soundsDir: String? = null,
    val stripGroundShadow: Boolean? = null,
    val dialogue: SkinDialogue? = null,
    val groups: List<SkinGroupEntry> = emptyList(),
    val skins: List<PackSkinEntry> = emptyList()
)

data class ExternalSkinPackMeta(
    val id: String,
    val name: String,
    val groups: List<SkinGroupEntry>,
    val skinIds: List<String>,
    val dirPath: String
)

data class ExternalSkinManifest(
    val id: String? = null,
    val name: String? = null,
    val group: String? = null,
    val image: String? = null,
    val cellSize: Int? = null,
    val cols: Int? = null,
    val rows: Int? = null,
    val rowNames: List<String>? = null,
    val scaleFactor: Double? = null,
    val fps: Double? = null,
    val stripGroundShadow: Boolean? = null,
    val dialogue: SkinDialogue? = null
)

data class SkinSpec(
    val id: String,
    val name: String,
    val isBuiltIn: Boolean,
    val packId: String = "",
    val packName: String = "",
    val groupId: String = "",
    val imagePath: String,
    val soundsDir: String = "",
    val sourceFolderPath: String = "",
    val cellSize: Int,
    val cols: Int,
    val rows: Int,
    val rowNames: List<String>,
    val scaleFactor: Double,
    val fps: Double, // 0 means default (24)
    val stripGroundShadow: Boolean,
    val dialogue: SkinDialogue?
) {
    fun effectiveFps(): Double = if (fps > 0.0) fps else 24.0
}

enum class ColorChip(val id: String, val title: String) {
    ORIGINAL("original", "原色"),
    SNOW_WHITE("white", "雪绒白"),
    OBSIDIAN_BLACK("black", "曜石黑"),
    AURORA_BLUE("blue", "极光蓝"),
    CRIMSON("crimson", "绯红");

    companion object {
        fun parse(raw: String?): ColorChip {
            val normalized = raw?.trim()?.lowercase() ?: return ORIGINAL
            return entries.firstOrNull { it.id == normalized } ?: ORIGINAL
        }
    }
}

enum class MovementMode(val id: String) {
    ROAM("roam"),
    FOLLOW("follow");

    companion object {
        fun parse(raw: String?): MovementMode {
            return if (raw?.trim()?.lowercase() == FOLLOW.id) FOLLOW else ROAM
        }
    }
}

enum class WorkContext(val id: String) {
    NORMAL("normal"),
    TYPING("typing"),
    REST("rest"),
    LATE_NIGHT("latenight")
}

enum class BehaviorIntent(val id: String, val minimumBondTier: Int) {
    ROAM("roam", 0),
    HOVER("hover", 0),
    JUMP("jump", 0),
    SPIN("spin", 0),
    SCAN("scan", 0),
    ORBIT("orbit", 0),
    CHARGE_AURA("charge_aura", 0),
    FIGURE8("figure8", 1),
    WALL_SLIDE("wall_slide", 1),
    DIVE_PULLUP("dive_pullup", 2),
    PEEK_NOD("peek_nod", 2),
    CURIOUS_APPROACH("curious_approach", 2),
    DOUBLE_HOP_CHEER("double_hop_cheer", 3),
    SPIRAL_STAR("spiral_star", 3),
    HEART_SPARK("heart_spark", 3);

    companion object {
        fun allowed(tier: Int): List<BehaviorIntent> = entries.filter { it.minimumBondTier <= tier }
    }
}

enum class ReminderKind(val id: String) {
    WATER("water"),
    STANDUP("standup");

    fun soundKey(): String = id
}

data class ScalePreset(val label: String, val value: Double)

object OrbPetPresets {
    val scalePresets = listOf(
        ScalePreset("小巧 (0.55x)", 0.55),
        ScalePreset("紧凑 (0.65x)", 0.65),
        ScalePreset("标准高清 (0.72x)", 0.72),
        ScalePreset("偏大 (0.95x)", 0.95),
        ScalePreset("超大 (1.25x)", 1.25)
    )

    val reminderIntervalOptions = listOf(15, 30, 45, 60, 90)
}
