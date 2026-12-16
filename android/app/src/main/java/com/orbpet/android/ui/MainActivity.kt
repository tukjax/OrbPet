package com.orbpet.android.ui

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.provider.Settings
import android.view.View
import android.widget.ImageView
import android.widget.TextView
import android.widget.Toast
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AlertDialog
import androidx.appcompat.app.AppCompatActivity
import androidx.core.content.ContextCompat
import androidx.recyclerview.widget.LinearLayoutManager
import androidx.recyclerview.widget.RecyclerView
import com.google.android.material.button.MaterialButton
import com.google.android.material.card.MaterialCardView
import com.google.android.material.chip.Chip
import com.google.android.material.chip.ChipGroup
import com.google.android.material.materialswitch.MaterialSwitch
import com.orbpet.android.R
import com.orbpet.android.core.ColorChip
import com.orbpet.android.core.ExternalSkinPackMeta
import com.orbpet.android.core.OrbPetPresets
import com.orbpet.android.core.SkinRegistry
import com.orbpet.android.core.SkinSpec
import com.orbpet.android.core.UserSettings
import com.orbpet.android.data.AppRepository
import com.orbpet.android.overlay.PetOverlayService
import com.orbpet.android.render.SpriteCellCache
import java.util.concurrent.Executors
import kotlin.math.abs

class MainActivity : AppCompatActivity() {

    private lateinit var repository: AppRepository
    private lateinit var spriteCache: SpriteCellCache
    private lateinit var skinAdapter: SkinAdapter

    private lateinit var ivActivePreview: ImageView
    private lateinit var tvActiveSkinName: TextView
    private lateinit var tvBondStatus: TextView
    private lateinit var tvServiceStatus: TextView
    private lateinit var switchOverlay: MaterialSwitch

    private lateinit var cardPermissions: MaterialCardView
    private lateinit var tvPermissionHint: TextView
    private lateinit var btnGrantOverlay: MaterialButton
    private lateinit var btnGrantNotify: MaterialButton

    private lateinit var btnImportZip: MaterialButton
    private lateinit var btnReloadSkins: MaterialButton
    private lateinit var rvSkins: RecyclerView

    private lateinit var chipGroupColor: ChipGroup
    private lateinit var chipGroupScale: ChipGroup
    private lateinit var switchPause: MaterialSwitch
    private lateinit var switchMute: MaterialSwitch
    private lateinit var switchRemindersPaused: MaterialSwitch
    private lateinit var chipGroupWater: ChipGroup
    private lateinit var chipGroupStandup: ChipGroup
    private lateinit var btnTestWater: MaterialButton
    private lateinit var btnTestStandup: MaterialButton

    private lateinit var settings: UserSettings
    private lateinit var registry: SkinRegistry
    private var updatingUi = false

    private val ioExecutor = Executors.newSingleThreadExecutor()

    private val overlayPermissionLauncher = registerForActivityResult(
        ActivityResultContracts.StartActivityForResult()
    ) {
        refreshPermissionsUi()
        if (Settings.canDrawOverlays(this) && !PetOverlayService.isRunning) {
            PetOverlayService.start(this)
        }
        refreshUi()
    }

    private val notifyPermissionLauncher = registerForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) {
        refreshPermissionsUi()
    }

    private val zipPickerLauncher = registerForActivityResult(
        ActivityResultContracts.OpenDocument()
    ) { uri ->
        if (uri != null) {
            importZipUri(uri)
        }
    }

    private val stateReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action == PetOverlayService.ACTION_STATE_CHANGED) {
                refreshUi()
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        repository = AppRepository(applicationContext)
        spriteCache = SpriteCellCache(applicationContext)

        bindViews()
        setupChips()
        setupListeners()

        skinAdapter = SkinAdapter(
            spriteCache = spriteCache,
            onSelectSkin = { spec -> selectSkin(spec) },
            onDeleteStandalone = { spec -> confirmDeleteSkin(spec) },
            onDeletePack = { pack -> confirmDeletePack(pack) }
        )
        rvSkins.layoutManager = LinearLayoutManager(this)
        rvSkins.adapter = skinAdapter

        refreshUi()
    }

    override fun onStart() {
        super.onStart()
        ContextCompat.registerReceiver(
            this,
            stateReceiver,
            IntentFilter(PetOverlayService.ACTION_STATE_CHANGED),
            ContextCompat.RECEIVER_NOT_EXPORTED
        )
        refreshUi()
    }

    override fun onStop() {
        runCatching { unregisterReceiver(stateReceiver) }
        super.onStop()
    }

    override fun onDestroy() {
        ioExecutor.shutdownNow()
        spriteCache.release()
        super.onDestroy()
    }

    private fun bindViews() {
        ivActivePreview = findViewById(R.id.ivActivePreview)
        tvActiveSkinName = findViewById(R.id.tvActiveSkinName)
        tvBondStatus = findViewById(R.id.tvBondStatus)
        tvServiceStatus = findViewById(R.id.tvServiceStatus)
        switchOverlay = findViewById(R.id.switchOverlay)

        cardPermissions = findViewById(R.id.cardPermissions)
        tvPermissionHint = findViewById(R.id.tvPermissionHint)
        btnGrantOverlay = findViewById(R.id.btnGrantOverlay)
        btnGrantNotify = findViewById(R.id.btnGrantNotify)

        btnImportZip = findViewById(R.id.btnImportZip)
        btnReloadSkins = findViewById(R.id.btnReloadSkins)
        rvSkins = findViewById(R.id.rvSkins)

        chipGroupColor = findViewById(R.id.chipGroupColor)
        chipGroupScale = findViewById(R.id.chipGroupScale)
        switchPause = findViewById(R.id.switchPause)
        switchMute = findViewById(R.id.switchMute)
        switchRemindersPaused = findViewById(R.id.switchRemindersPaused)
        chipGroupWater = findViewById(R.id.chipGroupWater)
        chipGroupStandup = findViewById(R.id.chipGroupStandup)
        btnTestWater = findViewById(R.id.btnTestWater)
        btnTestStandup = findViewById(R.id.btnTestStandup)
    }

    private fun setupChips() {
        for (chipEnum in ColorChip.entries) {
            val chip = Chip(this).apply {
                text = chipEnum.title
                isCheckable = true
                tag = chipEnum.id
            }
            chipGroupColor.addView(chip)
        }

        for (preset in OrbPetPresets.scalePresets) {
            val chip = Chip(this).apply {
                text = preset.label
                isCheckable = true
                tag = preset.value
            }
            chipGroupScale.addView(chip)
        }

        for (mins in OrbPetPresets.reminderIntervalOptions) {
            chipGroupWater.addView(
                Chip(this).apply {
                    text = "${mins}分钟"
                    isCheckable = true
                    tag = mins
                }
            )
            chipGroupStandup.addView(
                Chip(this).apply {
                    text = "${mins}分钟"
                    isCheckable = true
                    tag = mins
                }
            )
        }
    }

    private fun setupListeners() {
        switchOverlay.setOnCheckedChangeListener { _, isChecked ->
            if (updatingUi) return@setOnCheckedChangeListener
            if (isChecked) {
                if (!Settings.canDrawOverlays(this)) {
                    updatingUi = true
                    switchOverlay.isChecked = false
                    updatingUi = false
                    requestOverlayPermission()
                    return@setOnCheckedChangeListener
                }
                ensureNotificationPermissionIfNeeded()
                PetOverlayService.start(this)
            } else {
                PetOverlayService.stop(this)
            }
            refreshServiceStatusText()
        }

        btnGrantOverlay.setOnClickListener { requestOverlayPermission() }
        btnGrantNotify.setOnClickListener { ensureNotificationPermissionIfNeeded() }

        btnImportZip.setOnClickListener {
            zipPickerLauncher.launch(arrayOf("application/zip", "application/x-zip-compressed", "application/octet-stream", "*/*"))
        }

        btnReloadSkins.setOnClickListener {
            spriteCache.clearAll()
            refreshUi()
            PetOverlayService.sendAction(this, PetOverlayService.ACTION_RELOAD)
            Toast.makeText(this, "已重新扫描皮肤目录", Toast.LENGTH_SHORT).show()
        }

        chipGroupColor.setOnCheckedStateChangeListener { group, checkedIds ->
            if (updatingUi || checkedIds.isEmpty()) return@setOnCheckedStateChangeListener
            val chip = group.findViewById<Chip>(checkedIds.first()) ?: return@setOnCheckedStateChangeListener
            settings.colorChip = chip.tag as String
            persistAndNotifyService(reload = false)
            refreshPreviewAndSkinList()
        }

        chipGroupScale.setOnCheckedStateChangeListener { group, checkedIds ->
            if (updatingUi || checkedIds.isEmpty()) return@setOnCheckedStateChangeListener
            val chip = group.findViewById<Chip>(checkedIds.first()) ?: return@setOnCheckedStateChangeListener
            settings.scale = chip.tag as Double
            persistAndNotifyService(reload = false)
        }

        switchPause.setOnCheckedChangeListener { _, isChecked ->
            if (updatingUi) return@setOnCheckedChangeListener
            settings.paused = isChecked
            persistAndNotifyService(reload = false)
        }

        switchMute.setOnCheckedChangeListener { _, isChecked ->
            if (updatingUi) return@setOnCheckedChangeListener
            settings.muted = isChecked
            persistAndNotifyService(reload = false)
        }

        switchRemindersPaused.setOnCheckedChangeListener { _, isChecked ->
            if (updatingUi) return@setOnCheckedChangeListener
            settings.remindersPaused = isChecked
            persistAndNotifyService(reload = false)
        }

        chipGroupWater.setOnCheckedStateChangeListener { group, checkedIds ->
            if (updatingUi || checkedIds.isEmpty()) return@setOnCheckedStateChangeListener
            val chip = group.findViewById<Chip>(checkedIds.first()) ?: return@setOnCheckedStateChangeListener
            settings.waterIntervalMin = chip.tag as Int
            persistAndNotifyService(reload = false)
        }

        chipGroupStandup.setOnCheckedStateChangeListener { group, checkedIds ->
            if (updatingUi || checkedIds.isEmpty()) return@setOnCheckedStateChangeListener
            val chip = group.findViewById<Chip>(checkedIds.first()) ?: return@setOnCheckedStateChangeListener
            settings.standupIntervalMin = chip.tag as Int
            persistAndNotifyService(reload = false)
        }

        btnTestWater.setOnClickListener {
            if (!PetOverlayService.isRunning) {
                Toast.makeText(this, "请先开启顶部「悬浮桌宠」开关", Toast.LENGTH_SHORT).show()
                return@setOnClickListener
            }
            PetOverlayService.sendAction(this, PetOverlayService.ACTION_TRIGGER_WATER)
        }

        btnTestStandup.setOnClickListener {
            if (!PetOverlayService.isRunning) {
                Toast.makeText(this, "请先开启顶部「悬浮桌宠」开关", Toast.LENGTH_SHORT).show()
                return@setOnClickListener
            }
            PetOverlayService.sendAction(this, PetOverlayService.ACTION_TRIGGER_STANDUP)
        }
    }

    private fun refreshUi() {
        updatingUi = true
        try {
            settings = repository.loadSettings()
            registry = repository.loadRegistry()
            val activeSkin = repository.resolveActiveSkin(registry, settings.skinId)
            settings.skinId = activeSkin.id

            switchOverlay.isChecked = PetOverlayService.isRunning
            refreshServiceStatusText()
            refreshPermissionsUi()

            val bondTier = when {
                settings.bondScore >= 60 -> 3
                settings.bondScore >= 25 -> 2
                settings.bondScore >= 8 -> 1
                else -> 0
            }
            tvActiveSkinName.text = activeSkin.name
            tvBondStatus.text = "羁绊 Lv.$bondTier (${settings.bondScore}) · 喝水 ${settings.waterCountToday} · 起身 ${settings.standupCountToday}"

            selectChipByTag(chipGroupColor, settings.colorChip)
            selectScaleChip(settings.scale)
            selectChipByTag(chipGroupWater, settings.waterIntervalMin)
            selectChipByTag(chipGroupStandup, settings.standupIntervalMin)

            switchPause.isChecked = settings.paused
            switchMute.isChecked = settings.muted
            switchRemindersPaused.isChecked = settings.remindersPaused

            refreshPreviewAndSkinList()
        } finally {
            updatingUi = false
        }
    }

    private fun refreshPreviewAndSkinList() {
        val activeSkin = repository.resolveActiveSkin(registry, settings.skinId)
        val chip = ColorChip.parse(settings.colorChip)
        val previewTag = "${activeSkin.id}:${chip.id}"
        ivActivePreview.tag = previewTag
        val cachedPreview = spriteCache.getCachedThumbnail(activeSkin, chip, 128)
        if (cachedPreview != null) {
            ivActivePreview.setImageBitmap(cachedPreview)
        } else {
            spriteCache.getThumbnailAsync(activeSkin, chip, 128) { bmp ->
                if (ivActivePreview.tag == previewTag && bmp != null) {
                    ivActivePreview.setImageBitmap(bmp)
                }
            }
        }
        tvActiveSkinName.text = activeSkin.name

        val listItems = buildSkinListItems(registry)
        skinAdapter.submitData(listItems, activeSkin.id, chip)
    }

    private fun buildSkinListItems(reg: SkinRegistry): List<SkinListItem> {
        val items = ArrayList<SkinListItem>()

        if (reg.builtInSkins.isNotEmpty()) {
            items.add(SkinListItem.Header("内置原创皮肤 (${reg.builtInSkins.size})"))
            reg.builtInSkins.forEach { items.add(SkinListItem.SkinRow(it, canDeleteStandalone = false)) }
        }

        for (pack in reg.externalPacks) {
            val packSkins = pack.skinIds.mapNotNull { reg.byId[it] }
            if (packSkins.isEmpty()) continue
            items.add(SkinListItem.Header("合集包 · ${pack.name} (${packSkins.size})", packToDelete = pack))

            val groupedIds = HashSet<String>()
            val nonEmptyGroups = pack.groups.filter { grp ->
                packSkins.any { it.groupId == grp.id }
            }
            if (nonEmptyGroups.size >= 2) {
                for (grp in nonEmptyGroups) {
                    val members = packSkins.filter { it.groupId == grp.id }
                    items.add(SkinListItem.Header("  └ ${grp.title} (${members.size})"))
                    members.forEach {
                        groupedIds.add(it.id)
                        items.add(SkinListItem.SkinRow(it, canDeleteStandalone = false))
                    }
                }
                val ungrouped = packSkins.filter { !groupedIds.contains(it.id) }
                ungrouped.forEach { items.add(SkinListItem.SkinRow(it, canDeleteStandalone = false)) }
            } else {
                packSkins.forEach { items.add(SkinListItem.SkinRow(it, canDeleteStandalone = false)) }
            }
        }

        val standaloneExternal = reg.externalSkins.filter { it.packId.isEmpty() }
        if (standaloneExternal.isNotEmpty()) {
            items.add(SkinListItem.Header("独立导入皮肤 (${standaloneExternal.size})"))
            standaloneExternal.forEach { items.add(SkinListItem.SkinRow(it, canDeleteStandalone = true)) }
        }

        return items
    }

    private fun selectSkin(spec: SkinSpec) {
        settings.skinId = spec.id
        persistAndNotifyService(reload = true)
        refreshPreviewAndSkinList()
    }

    private fun persistAndNotifyService(reload: Boolean) {
        repository.saveSettings(settings)
        PetOverlayService.sendAction(
            this,
            if (reload) PetOverlayService.ACTION_RELOAD else PetOverlayService.ACTION_UPDATE_SETTINGS
        )
    }

    private fun importZipUri(uri: Uri) {
        btnImportZip.isEnabled = false
        val suggested = queryFileName(uri) ?: "skin_pack.zip"
        ioExecutor.execute {
            val result = runCatching {
                contentResolver.openInputStream(uri)?.use { stream ->
                    repository.importSkinZip(stream, suggested)
                } ?: error("无法读取所选文件")
            }
            runOnUiThread {
                btnImportZip.isEnabled = true
                result.onSuccess { imported ->
                    spriteCache.clearAll()
                    val firstId = imported.importedSkinIds.firstOrNull()
                    if (firstId != null) {
                        settings.skinId = firstId
                        repository.saveSettings(settings)
                    }
                    refreshUi()
                    PetOverlayService.sendAction(this, PetOverlayService.ACTION_RELOAD)
                    val label = imported.packName ?: imported.folderName
                    Toast.makeText(
                        this,
                        "导入成功：$label（${imported.importedSkinIds.size} 款皮肤）",
                        Toast.LENGTH_LONG
                    ).show()
                }.onFailure { err ->
                    Toast.makeText(
                        this,
                        "导入失败：${err.message ?: "请检查压缩包内是否包含 skin.json 或 pack.json"}",
                        Toast.LENGTH_LONG
                    ).show()
                }
            }
        }
    }

    private fun confirmDeleteSkin(spec: SkinSpec) {
        AlertDialog.Builder(this)
            .setTitle("删除皮肤")
            .setMessage("确定要删除已导入的皮肤「${spec.name}」吗？")
            .setNegativeButton("取消", null)
            .setPositiveButton("删除") { _, _ ->
                if (repository.deleteExternalSkinFolder(spec)) {
                    spriteCache.clearAll()
                    refreshUi()
                    PetOverlayService.sendAction(this, PetOverlayService.ACTION_RELOAD)
                }
            }
            .show()
    }

    private fun confirmDeletePack(pack: ExternalSkinPackMeta) {
        AlertDialog.Builder(this)
            .setTitle("删除合集包")
            .setMessage("确定要删除整个皮肤合集「${pack.name}」（共 ${pack.skinIds.size} 款）吗？")
            .setNegativeButton("取消", null)
            .setPositiveButton("删除") { _, _ ->
                if (repository.deleteExternalPack(pack)) {
                    spriteCache.clearAll()
                    refreshUi()
                    PetOverlayService.sendAction(this, PetOverlayService.ACTION_RELOAD)
                }
            }
            .show()
    }

    private fun refreshPermissionsUi() {
        val hasOverlay = Settings.canDrawOverlays(this)
        val needsNotify = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED

        if (hasOverlay && !needsNotify) {
            cardPermissions.visibility = View.GONE
            return
        }
        cardPermissions.visibility = View.VISIBLE
        btnGrantOverlay.visibility = if (hasOverlay) View.GONE else View.VISIBLE
        btnGrantNotify.visibility = if (needsNotify) View.VISIBLE else View.GONE
        tvPermissionHint.text = when {
            !hasOverlay -> "需要「显示在其他应用上层」权限才能让桌宠悬浮在桌面与其它应用上方。"
            else -> "建议授予通知权限，用于展示桌宠常驻状态栏控制条。"
        }
    }

    private fun refreshServiceStatusText() {
        tvServiceStatus.text = if (PetOverlayService.isRunning) {
            "悬浮桌宠运行中 · 长按桌宠返回此页"
        } else {
            "悬浮桌宠未开启 · 打开右侧开关即可召唤"
        }
    }

    private fun requestOverlayPermission() {
        val intent = Intent(
            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
            Uri.parse("package:$packageName")
        )
        overlayPermissionLauncher.launch(intent)
    }

    private fun ensureNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            notifyPermissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
    }

    private fun selectChipByTag(group: ChipGroup, targetTag: Any) {
        for (i in 0 until group.childCount) {
            val child = group.getChildAt(i) as? Chip ?: continue
            if (child.tag == targetTag) {
                child.isChecked = true
                return
            }
        }
    }

    private fun selectScaleChip(scale: Double) {
        var bestChip: Chip? = null
        var bestDiff = Double.MAX_VALUE
        for (i in 0 until chipGroupScale.childCount) {
            val child = chipGroupScale.getChildAt(i) as? Chip ?: continue
            val v = child.tag as? Double ?: continue
            val diff = abs(v - scale)
            if (diff < bestDiff) {
                bestDiff = diff
                bestChip = child
            }
        }
        bestChip?.isChecked = true
    }

    private fun queryFileName(uri: Uri): String? {
        return runCatching {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) cursor.getString(idx) else null
                } else {
                    null
                }
            }
        }.getOrNull()
    }
}
