package com.orbpet.android.overlay

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.content.res.Configuration
import android.graphics.PixelFormat
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.view.Choreographer
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import com.orbpet.android.R
import com.orbpet.android.audio.SoundEngine
import com.orbpet.android.core.ColorChip
import com.orbpet.android.core.DialogueResolver
import com.orbpet.android.core.PetEngine
import com.orbpet.android.core.ReminderKind
import com.orbpet.android.core.ReminderScheduler
import com.orbpet.android.core.SkinSpec
import com.orbpet.android.core.UserSettings
import com.orbpet.android.core.WorkBounds
import com.orbpet.android.data.AppRepository
import com.orbpet.android.render.SpriteCellCache
import com.orbpet.android.ui.MainActivity
import java.util.Calendar
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlin.math.sqrt

class PetOverlayService : Service(), Choreographer.FrameCallback, SensorEventListener {

    companion object {
        const val ACTION_START = "com.orbpet.android.action.START"
        const val ACTION_STOP = "com.orbpet.android.action.STOP"
        const val ACTION_RELOAD = "com.orbpet.android.action.RELOAD"
        const val ACTION_UPDATE_SETTINGS = "com.orbpet.android.action.UPDATE_SETTINGS"
        const val ACTION_TOGGLE_PAUSE = "com.orbpet.android.action.TOGGLE_PAUSE"
        const val ACTION_TRIGGER_WATER = "com.orbpet.android.action.TRIGGER_WATER"
        const val ACTION_TRIGGER_STANDUP = "com.orbpet.android.action.TRIGGER_STANDUP"
        const val ACTION_STATE_CHANGED = "com.orbpet.android.action.STATE_CHANGED"

        private const val CHANNEL_ID = "orbpet_service"
        private const val NOTIF_ID = 1001
        private const val BASE_SPRITE_DP = 136.0
        private const val BASE_CANVAS_DP = 176.0
        private const val MIN_FRAME_INTERVAL_NS = 15_000_000L // cap overlay updates to ~60Hz

        @Volatile
        var isRunning: Boolean = false
            private set

        fun start(context: Context) {
            val intent = Intent(context, PetOverlayService::class.java).apply { action = ACTION_START }
            ContextCompat.startForegroundService(context, intent)
        }

        fun stop(context: Context) {
            val intent = Intent(context, PetOverlayService::class.java).apply { action = ACTION_STOP }
            context.startService(intent)
        }

        fun sendAction(context: Context, action: String) {
            if (!isRunning && action != ACTION_START) return
            val intent = Intent(context, PetOverlayService::class.java).apply { this.action = action }
            context.startService(intent)
        }
    }

    private lateinit var windowManager: WindowManager
    private lateinit var repository: AppRepository
    private lateinit var spriteCache: SpriteCellCache
    private lateinit var soundEngine: SoundEngine

    private lateinit var settings: UserSettings
    private lateinit var activeSkin: SkinSpec
    private lateinit var engine: PetEngine
    private lateinit var scheduler: ReminderScheduler

    private var petView: PetOverlayView? = null
    private var petParams: WindowManager.LayoutParams? = null
    private var bubbleView: BubbleOverlayView? = null
    private var bubbleParams: WindowManager.LayoutParams? = null
    private var reminderView: ReminderCardView? = null
    private var reminderParams: WindowManager.LayoutParams? = null

    private var density: Float = 1f
    private var screenWidthDp: Double = 390.0
    private var screenHeightDp: Double = 800.0

    private var lastFrameNs: Long = 0L
    private var lastPetLayoutX: Int = Int.MIN_VALUE
    private var lastPetLayoutY: Int = Int.MIN_VALUE
    private var lastBubbleShown: String = ""
    private var lastScreenOffMs: Long = 0L
    private var screenInteractive: Boolean = true
    private var choreographerActive: Boolean = false

    private var sensorManager: SensorManager? = null
    private var accelerometer: Sensor? = null
    private var lastShakeMs: Long = 0L

    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor: ExecutorService = Executors.newSingleThreadExecutor { r ->
        Thread(r, "OrbPet-IO").apply { isDaemon = true }
    }
    private val periodicCheckRunnable = object : Runnable {
        override fun run() {
            if (isRunning && screenInteractive) {
                onPeriodicTick()
            }
            mainHandler.postDelayed(this, 1000L)
        }
    }

    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            when (intent?.action) {
                Intent.ACTION_SCREEN_OFF -> {
                    screenInteractive = false
                    lastScreenOffMs = System.currentTimeMillis()
                    stopFrameLoop()
                    unregisterShakeListener()
                }
                Intent.ACTION_SCREEN_ON, Intent.ACTION_USER_PRESENT -> {
                    val wasOff = !screenInteractive
                    screenInteractive = true
                    if (wasOff && lastScreenOffMs > 0L) {
                        val idleSec = (System.currentTimeMillis() - lastScreenOffMs) / 1000.0
                        val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
                        engine.updateWorkContext(idleSec, hour, System.currentTimeMillis())
                    }
                    startFrameLoop()
                    registerShakeListener()
                }
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        windowManager = getSystemService(WINDOW_SERVICE) as WindowManager
        repository = AppRepository(applicationContext)
        spriteCache = SpriteCellCache(applicationContext)
        soundEngine = SoundEngine(applicationContext)
        sensorManager = getSystemService(SENSOR_SERVICE) as? SensorManager
        accelerometer = sensorManager?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)

        createNotificationChannel()
        startAsForeground()

        if (!Settings.canDrawOverlays(this)) {
            stopSelf()
            return
        }

        refreshDisplayMetrics()
        settings = repository.loadSettings()
        val registry = repository.loadRegistry()
        activeSkin = repository.resolveActiveSkin(registry, settings.skinId)
        settings.skinId = activeSkin.id

        val (canvasDp, spritePx) = computeSizing(activeSkin, settings.scale)
        engine = PetEngine(
            bounds = currentWorkBounds(),
            canvasW = canvasDp,
            canvasH = canvasDp,
            activeSkin = activeSkin,
            nowMs = System.currentTimeMillis()
        ).apply {
            paused = settings.paused
            bondScore = settings.bondScore
        }
        scheduler = ReminderScheduler(settings)
        soundEngine.muted = settings.muted
        soundEngine.updateSkinSounds(activeSkin)

        createOverlayWindows(canvasDp, spritePx)
        spriteCache.prepareActiveSkinAsync(activeSkin, ColorChip.parse(settings.colorChip)) {
            petView?.invalidate()
        }
        registerScreenReceiver()

        isRunning = true
        notifyStateChanged()
        startFrameLoop()
        registerShakeListener()
        mainHandler.postDelayed(periodicCheckRunnable, 1000L)
        soundEngine.play("greet")
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (!Settings.canDrawOverlays(this)) {
            stopSelf()
            return START_NOT_STICKY
        }

        when (intent?.action) {
            ACTION_STOP -> {
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_RELOAD -> reloadAll(playSwitchSound = true)
            ACTION_UPDATE_SETTINGS -> reloadAll(playSwitchSound = false)
            ACTION_TOGGLE_PAUSE -> {
                settings.paused = !settings.paused
                engine.paused = settings.paused
                saveSettingsAsync()
                updateNotification()
                notifyStateChanged()
            }
            ACTION_TRIGGER_WATER -> triggerReminder(ReminderKind.WATER)
            ACTION_TRIGGER_STANDUP -> triggerReminder(ReminderKind.STANDUP)
        }
        return START_STICKY
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        refreshDisplayMetrics()
        if (::engine.isInitialized) {
            engine.updateBounds(currentWorkBounds())
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        isRunning = false
        mainHandler.removeCallbacksAndMessages(null)
        stopFrameLoop()
        unregisterShakeListener()
        runCatching { unregisterReceiver(screenReceiver) }
        removeOverlayWindows()
        if (::settings.isInitialized && ::engine.isInitialized) {
            settings.bondScore = engine.bondScore
            runCatching { repository.saveSettings(settings.copy()) }
        }
        ioExecutor.shutdown()
        if (::spriteCache.isInitialized) spriteCache.release()
        if (::soundEngine.isInitialized) soundEngine.release()
        notifyStateChanged()
        super.onDestroy()
    }

    override fun doFrame(frameTimeNanos: Long) {
        if (!choreographerActive || !isRunning) return

        if (lastFrameNs != 0L && (frameTimeNanos - lastFrameNs) < MIN_FRAME_INTERVAL_NS) {
            Choreographer.getInstance().postFrameCallback(this)
            return
        }

        val dt = if (lastFrameNs == 0L) {
            0.016
        } else {
            ((frameTimeNanos - lastFrameNs) / 1_000_000_000.0).coerceIn(0.001, 0.08)
        }
        lastFrameNs = frameTimeNanos

        val nowMs = System.currentTimeMillis()
        engine.step(dt, nowMs)

        val pv = petView
        val pp = petParams
        if (pv != null && pp != null && pv.isAttachedToWindow) {
            val nextX = (engine.x * density).roundToInt()
            val nextY = (engine.y * density).roundToInt()
            if (abs(nextX - lastPetLayoutX) >= 1 || abs(nextY - lastPetLayoutY) >= 1) {
                pp.x = nextX
                pp.y = nextY
                lastPetLayoutX = nextX
                lastPetLayoutY = nextY
                runCatching { windowManager.updateViewLayout(pv, pp) }
            }
            pv.invalidate()
        }

        syncBubbleOverlay()
        Choreographer.getInstance().postFrameCallback(this)
    }

    private fun startFrameLoop() {
        if (choreographerActive || !isRunning) return
        choreographerActive = true
        lastFrameNs = 0L
        Choreographer.getInstance().postFrameCallback(this)
    }

    private fun stopFrameLoop() {
        choreographerActive = false
        Choreographer.getInstance().removeFrameCallback(this)
    }

    private fun reloadAll(playSwitchSound: Boolean) {
        if (!::engine.isInitialized) return
        val prevSkinId = activeSkin.id
        settings = repository.loadSettings()
        val registry = repository.loadRegistry()
        activeSkin = repository.resolveActiveSkin(registry, settings.skinId)
        settings.skinId = activeSkin.id

        val (canvasDp, spritePx) = computeSizing(activeSkin, settings.scale)
        engine.activeSkin = activeSkin
        engine.paused = settings.paused
        engine.setCanvasSize(canvasDp, canvasDp)
        scheduler.settings = settings
        soundEngine.muted = settings.muted
        soundEngine.updateSkinSounds(activeSkin)

        val chip = ColorChip.parse(settings.colorChip)
        petView?.let { pv ->
            pv.colorChip = chip
            pv.spriteSizePx = spritePx
            petParams?.let { pp ->
                val sizePx = (canvasDp * density).roundToInt()
                pp.width = sizePx
                pp.height = sizePx
                pp.x = (engine.x * density).roundToInt()
                pp.y = (engine.y * density).roundToInt()
                runCatching { windowManager.updateViewLayout(pv, pp) }
            }
            pv.invalidate()
        }

        spriteCache.prepareActiveSkinAsync(activeSkin, chip) {
            petView?.invalidate()
        }
        if (playSwitchSound || prevSkinId != activeSkin.id) {
            soundEngine.play("switch")
        }
        updateNotification()
        notifyStateChanged()
    }

    private fun onPeriodicTick() {
        val nowMs = System.currentTimeMillis()
        val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
        engine.updateWorkContext(idleSec = 10.0, localHour = hour, nowMs = nowMs)

        val due = scheduler.checkDue(nowMs)
        if (due != null) {
            showReminderOverlay(due)
        }
    }

    private fun triggerReminder(kind: ReminderKind) {
        val nowMs = System.currentTimeMillis()
        scheduler.triggerNow(kind, nowMs)
        showReminderOverlay(kind)
    }

    private fun showReminderOverlay(kind: ReminderKind) {
        val rv = reminderView ?: return
        val rp = reminderParams ?: return
        val dlg = activeSkin.dialogue
        val title = DialogueResolver.resolveReminderTitle(dlg, kind)
        val body = DialogueResolver.resolveReminderBody(dlg, kind)
        val summary = if (kind == ReminderKind.WATER) {
            "今日已完成喝水打卡：${scheduler.settings.waterCountToday} 次"
        } else {
            "今日已完成起身活动：${scheduler.settings.standupCountToday} 次"
        }
        rv.bind(title, body, summary)
        rv.visibility = View.VISIBLE
        runCatching { windowManager.updateViewLayout(rv, rp) }
        soundEngine.play(kind.soundKey())
    }

    private fun hideReminderOverlay() {
        reminderView?.let { rv ->
            rv.visibility = View.GONE
            reminderParams?.let { rp -> runCatching { windowManager.updateViewLayout(rv, rp) } }
        }
    }

    private fun syncBubbleOverlay() {
        val bv = bubbleView ?: return
        val bp = bubbleParams ?: return
        val text = engine.bubbleText

        if (text.isEmpty()) {
            if (bv.visibility == View.VISIBLE) {
                bv.visibility = View.GONE
                lastBubbleShown = ""
            }
            return
        }

        if (text != lastBubbleShown) {
            bv.setBubbleText(text)
            lastBubbleShown = text
            bv.measure(
                View.MeasureSpec.makeMeasureSpec((240 * density).roundToInt(), View.MeasureSpec.AT_MOST),
                View.MeasureSpec.makeMeasureSpec((160 * density).roundToInt(), View.MeasureSpec.AT_MOST)
            )
        }
        if (bv.visibility != View.VISIBLE) {
            bv.visibility = View.VISIBLE
        }

        val bw = bv.measuredWidth.coerceAtLeast((120 * density).roundToInt())
        val bh = bv.measuredHeight.coerceAtLeast((36 * density).roundToInt())
        val petCenterX = ((engine.x + engine.canvasW * 0.5) * density).roundToInt()
        val petTopY = (engine.y * density).roundToInt()
        val petBottomY = ((engine.y + engine.canvasH) * density).roundToInt()
        val screenWPx = (screenWidthDp * density).roundToInt()
        val screenHPx = (screenHeightDp * density).roundToInt()
        val marginPx = (8 * density).roundToInt()

        val bx = (petCenterX - bw / 2).coerceIn(marginPx, (screenWPx - bw - marginPx).coerceAtLeast(marginPx))
        val aboveY = petTopY - bh - (4 * density).roundToInt()
        val by = if (aboveY >= marginPx) {
            aboveY
        } else {
            (petBottomY + (4 * density).roundToInt()).coerceAtMost((screenHPx - bh - marginPx).coerceAtLeast(marginPx))
        }

        if (bp.x != bx || bp.y != by) {
            bp.x = bx
            bp.y = by
            runCatching { windowManager.updateViewLayout(bv, bp) }
        }
    }

    private fun createOverlayWindows(canvasDp: Int, spritePx: Int) {
        val sizePx = (canvasDp * density).roundToInt()
        val pv = PetOverlayView(
            context = this,
            spriteCache = spriteCache,
            onTapCallback = {
                engine.onTap(System.currentTimeMillis())
                settings.bondScore = engine.bondScore
                saveSettingsAsync()
                soundEngine.play("greet")
                notifyStateChanged()
            },
            onDoubleTapCallback = {
                settings.paused = !settings.paused
                engine.paused = settings.paused
                saveSettingsAsync()
                engine.showBubble(if (settings.paused) "先休息一下~" else "继续巡航出发 ✨", 2200L)
                updateNotification()
                notifyStateChanged()
            },
            onLongPressCallback = {
                openControlPanel()
            },
            onDragStartCallback = { rawX, rawY ->
                engine.onDragStart((rawX / density).toDouble(), (rawY / density).toDouble())
            },
            onDragMoveCallback = { rawX, rawY, dt ->
                engine.onDragMove((rawX / density).toDouble(), (rawY / density).toDouble(), dt)
            },
            onDragEndCallback = {
                engine.onDragEnd(System.currentTimeMillis())
            }
        ).apply {
            this.engine = this@PetOverlayService.engine
            this.colorChip = ColorChip.parse(settings.colorChip)
            this.spriteSizePx = spritePx
        }

        val pp = WindowManager.LayoutParams(
            sizePx,
            sizePx,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = (engine.x * density).roundToInt()
            y = (engine.y * density).roundToInt()
        }
        windowManager.addView(pv, pp)
        petView = pv
        petParams = pp

        val bv = BubbleOverlayView(this).apply { visibility = View.GONE }
        val bp = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
        }
        windowManager.addView(bv, bp)
        bubbleView = bv
        bubbleParams = bp

        val rv = ReminderCardView(
            context = this,
            onComplete = {
                scheduler.completeActive(System.currentTimeMillis())
                settings = scheduler.settings
                engine.bondScore += 2
                settings.bondScore = engine.bondScore
                engine.spawnSparks(com.orbpet.android.core.SparkKind.HEART, 8)
                engine.spawnRing(warm = true)
                saveSettingsAsync()
                soundEngine.play("reward")
                hideReminderOverlay()
                notifyStateChanged()
            },
            onSnooze = {
                scheduler.snoozeActive(System.currentTimeMillis(), 10 * 60_000L)
                settings = scheduler.settings
                saveSettingsAsync()
                hideReminderOverlay()
            },
            onSkipToday = {
                scheduler.skipToday(System.currentTimeMillis())
                settings = scheduler.settings
                saveSettingsAsync()
                hideReminderOverlay()
            }
        ).apply { visibility = View.GONE }

        val cardWidthPx = ((screenWidthDp - 32.0).coerceIn(260.0, 360.0) * density).roundToInt()
        val rp = WindowManager.LayoutParams(
            cardWidthPx,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
            y = (64 * density).roundToInt()
        }
        windowManager.addView(rv, rp)
        reminderView = rv
        reminderParams = rp
    }

    private fun removeOverlayWindows() {
        petView?.let { runCatching { windowManager.removeView(it) } }
        bubbleView?.let { runCatching { windowManager.removeView(it) } }
        reminderView?.let { runCatching { windowManager.removeView(it) } }
        petView = null
        bubbleView = null
        reminderView = null
    }

    private fun refreshDisplayMetrics() {
        val dm = resources.displayMetrics
        density = dm.density.coerceAtLeast(1f)
        screenWidthDp = dm.widthPixels / density.toDouble()
        screenHeightDp = dm.heightPixels / density.toDouble()
    }

    private fun currentWorkBounds(): WorkBounds {
        return WorkBounds(0.0, 24.0, screenWidthDp, (screenHeightDp - 32.0).coerceAtLeast(120.0))
    }

    private fun computeSizing(spec: SkinSpec, userScale: Double): Pair<Int, Int> {
        val effective = userScale * spec.scaleFactor
        val spriteDp = (BASE_SPRITE_DP * effective).coerceIn(56.0, 240.0)
        val canvasDp = (BASE_CANVAS_DP * effective).coerceIn(72.0, 290.0).roundToInt()
        val spritePx = (spriteDp * density).roundToInt()
        return Pair(canvasDp, spritePx)
    }

    private fun openControlPanel() {
        val intent = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        startActivity(intent)
    }

    private fun createNotificationChannel() {
        val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        val channel = NotificationChannel(
            CHANNEL_ID,
            getString(R.string.notification_channel_name),
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = getString(R.string.notification_channel_desc)
            setShowBadge(false)
        }
        nm.createNotificationChannel(channel)
    }

    private fun startAsForeground() {
        val notif = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(NOTIF_ID, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(NOTIF_ID, notif)
        }
    }

    private fun updateNotification() {
        val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(NOTIF_ID, buildNotification())
    }

    private fun buildNotification(): Notification {
        val openIntent = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val toggleIntent = PendingIntent.getService(
            this,
            1,
            Intent(this, PetOverlayService::class.java).apply { action = ACTION_TOGGLE_PAUSE },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val stopIntent = PendingIntent.getService(
            this,
            2,
            Intent(this, PetOverlayService::class.java).apply { action = ACTION_STOP },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val skinLabel = if (::activeSkin.isInitialized) activeSkin.name else getString(R.string.app_name)
        val pausedState = if (::settings.isInitialized && settings.paused) "（已暂停）" else "（陪伴中）"
        val toggleLabel = if (::settings.isInitialized && settings.paused) "继续" else "暂停"

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle("OrbPet · $skinLabel")
            .setContentText("悬浮桌宠运行中 $pausedState · 长按桌宠打开控制台")
            .setOngoing(true)
            .setContentIntent(openIntent)
            .addAction(0, toggleLabel, toggleIntent)
            .addAction(0, "关闭", stopIntent)
            .build()
    }

    private fun registerScreenReceiver() {
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_USER_PRESENT)
        }
        ContextCompat.registerReceiver(this, screenReceiver, filter, ContextCompat.RECEIVER_NOT_EXPORTED)
    }

    private fun registerShakeListener() {
        val acc = accelerometer ?: return
        sensorManager?.registerListener(this, acc, SensorManager.SENSOR_DELAY_UI)
    }

    private fun unregisterShakeListener() {
        sensorManager?.unregisterListener(this)
    }

    override fun onSensorChanged(event: SensorEvent?) {
        if (event == null || !isRunning || settings.paused) return
        val x = event.values[0]
        val y = event.values[1]
        val z = event.values[2]
        val gForce = sqrt(x * x + y * y + z * z) - SensorManager.GRAVITY_EARTH
        if (gForce > 16.5f) {
            val now = System.currentTimeMillis()
            if (now - lastShakeMs > 2200L) {
                lastShakeMs = now
                engine.onShake(now)
                settings.bondScore = engine.bondScore
                saveSettingsAsync()
                soundEngine.play("cheer")
                notifyStateChanged()
            }
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    private fun saveSettingsAsync() {
        val snapshot = settings.copy()
        if (!ioExecutor.isShutdown) {
            ioExecutor.execute {
                runCatching { repository.saveSettings(snapshot) }
            }
        }
    }

    private fun notifyStateChanged() {
        sendBroadcast(Intent(ACTION_STATE_CHANGED).setPackage(packageName))
    }
}
