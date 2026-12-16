package com.orbpet.android.audio

import android.content.Context
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.SoundPool
import com.orbpet.android.core.SkinLoader
import com.orbpet.android.core.SkinSpec
import java.io.File
import java.util.concurrent.ConcurrentHashMap

class SoundEngine(private val context: Context) {
    private val soundPool: SoundPool
    private val defaultSampleIds = HashMap<String, Int>()
    private val overrideSampleIds = HashMap<String, Int>()
    private val overrideFiles = HashMap<String, File>()
    private val loadedSampleIds = ConcurrentHashMap.newKeySet<Int>()

    @Volatile
    var muted: Boolean = false

    private var activeSkinSoundsDir: String = ""

    init {
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        soundPool = SoundPool.Builder()
            .setMaxStreams(4)
            .setAudioAttributes(attrs)
            .build()

        soundPool.setOnLoadCompleteListener { _, sampleId, status ->
            if (status == 0) {
                loadedSampleIds.add(sampleId)
            }
        }

        for (key in SkinLoader.soundKeys) {
            runCatching {
                context.assets.openFd("sounds/$key.wav").use { afd ->
                    val id = soundPool.load(afd, 1)
                    if (id > 0) defaultSampleIds[key] = id
                }
            }
        }
    }

    fun updateSkinSounds(spec: SkinSpec?) {
        val nextDir = spec?.soundsDir.orEmpty()
        if (nextDir == activeSkinSoundsDir) return
        activeSkinSoundsDir = nextDir

        for (id in overrideSampleIds.values) {
            soundPool.unload(id)
            loadedSampleIds.remove(id)
        }
        overrideSampleIds.clear()
        overrideFiles.clear()

        val resolved = SkinLoader.resolveExternalSounds(nextDir)
        for ((key, file) in resolved) {
            overrideFiles[key] = file
            val ext = file.extension.lowercase()
            if (ext == "wav") {
                runCatching {
                    val id = soundPool.load(file.absolutePath, 1)
                    if (id > 0) overrideSampleIds[key] = id
                }
            }
        }
    }

    fun play(key: String) {
        if (muted) return

        val overrideId = overrideSampleIds[key]
        if (overrideId != null && loadedSampleIds.contains(overrideId)) {
            soundPool.play(overrideId, 0.85f, 0.85f, 1, 0, 1.0f)
            return
        }

        val overrideFile = overrideFiles[key]
        if (overrideFile != null && overrideFile.isFile) {
            playFileViaMediaPlayer(overrideFile)
            return
        }

        val defaultId = defaultSampleIds[key] ?: return
        if (loadedSampleIds.contains(defaultId)) {
            soundPool.play(defaultId, 0.85f, 0.85f, 1, 0, 1.0f)
        }
    }

    private fun playFileViaMediaPlayer(file: File) {
        runCatching {
            val mp = MediaPlayer()
            mp.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            mp.setDataSource(file.absolutePath)
            mp.setOnCompletionListener { it.release() }
            mp.setOnErrorListener { player, _, _ ->
                player.release()
                true
            }
            mp.setOnPreparedListener { it.start() }
            mp.prepareAsync()
        }
    }

    fun release() {
        soundPool.release()
        loadedSampleIds.clear()
        defaultSampleIds.clear()
        overrideSampleIds.clear()
        overrideFiles.clear()
    }
}
