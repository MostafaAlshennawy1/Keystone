package com.mostafaalshennawy.keystone

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.os.Build
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.Executors

/**
 * Pure native Android WAV playback engine for Keystone cues and gapless
 * ambient soundscape loops — zero external packages required.
 *
 * Parses standard PCM WAV headers (including the 16-bit mono 22050 Hz output
 * produced by `keystone_sound_synth.dart`).
 */
class KeystoneAudioPlayer(context: Context) {
    private val appContext = context.applicationContext
    private val audioManager =
        appContext.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
    private val executor = Executors.newSingleThreadExecutor()

    @Volatile
    private var ambientTrack: AudioTrack? = null
    private var ambientVolume: Float = 0.25f
    private var lastAmbientBytes: ByteArray? = null
    private var focusRequest: AudioFocusRequest? = null
    private var hasFocus = false
    private val cueTracks = mutableListOf<AudioTrack>()

    private val focusListener = AudioManager.OnAudioFocusChangeListener { change ->
        when (change) {
            AudioManager.AUDIOFOCUS_LOSS -> stopAmbient()
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
                try {
                    ambientTrack?.pause()
                } catch (_: Exception) {}
            }
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> {
                try {
                    ambientTrack?.setVolume(ambientVolume * 0.25f)
                } catch (_: Exception) {}
            }
            AudioManager.AUDIOFOCUS_GAIN -> {
                try {
                    ambientTrack?.setVolume(ambientVolume)
                    ambientTrack?.play()
                } catch (_: Exception) {}
            }
        }
    }

    private data class ParsedWav(
        val sampleRate: Int,
        val channels: Int,
        val bitsPerSample: Int,
        val pcmOffset: Int,
        val pcmLength: Int
    )

    private fun parseWav(bytes: ByteArray): ParsedWav? {
        if (bytes.size < 44) return null
        if (String(bytes, 0, 4) != "RIFF" || String(bytes, 8, 4) != "WAVE") return null
        val buf = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
        var pos = 12
        var sampleRate = 22050
        var channels = 1
        var bitsPerSample = 16
        var dataOffset = -1
        var dataLength = 0

        while (pos + 8 <= bytes.size) {
            val chunkId = String(bytes, pos, 4)
            val chunkSize = buf.getInt(pos + 4)
            val bodyStart = pos + 8
            if (chunkSize < 0 || bodyStart + chunkSize > bytes.size) break
            when (chunkId) {
                "fmt " -> {
                    if (chunkSize >= 16) {
                        channels = buf.getShort(bodyStart + 2).toInt().coerceAtLeast(1)
                        sampleRate = buf.getInt(bodyStart + 4).coerceAtLeast(8000)
                        bitsPerSample = buf.getShort(bodyStart + 14).toInt()
                    }
                }
                "data" -> {
                    dataOffset = bodyStart
                    dataLength = chunkSize
                    break
                }
            }
            pos = bodyStart + chunkSize + (chunkSize and 1)
        }
        if (dataOffset < 0 || dataLength <= 0) return null
        return ParsedWav(sampleRate, channels, bitsPerSample, dataOffset, dataLength)
    }

    private fun buildTrack(wav: ParsedWav, pcmBytes: ByteArray, mode: Int): AudioTrack? {
        val channelMask = if (wav.channels >= 2) {
            AudioFormat.CHANNEL_OUT_STEREO
        } else {
            AudioFormat.CHANNEL_OUT_MONO
        }
        val encoding = if (wav.bitsPerSample == 8) {
            AudioFormat.ENCODING_PCM_8BIT
        } else {
            AudioFormat.ENCODING_PCM_16BIT
        }
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val format = AudioFormat.Builder()
            .setSampleRate(wav.sampleRate)
            .setChannelMask(channelMask)
            .setEncoding(encoding)
            .build()

        val track = AudioTrack.Builder()
            .setAudioAttributes(attrs)
            .setAudioFormat(format)
            .setBufferSizeInBytes(pcmBytes.size.coerceAtLeast(1024))
            .setTransferMode(mode)
            .build()
        val written = track.write(pcmBytes, 0, pcmBytes.size)
        if (written <= 0) {
            track.release()
            return null
        }
        return track
    }

    fun playWav(wavBytes: ByteArray, volume: Double) {
        if (wavBytes.isEmpty()) return
        val clamped = volume.toFloat().coerceIn(0f, 1f)
        executor.execute {
            try {
                val wav = parseWav(wavBytes) ?: return@execute
                val pcm = wavBytes.copyOfRange(wav.pcmOffset, wav.pcmOffset + wav.pcmLength)
                val track = buildTrack(wav, pcm, AudioTrack.MODE_STATIC) ?: return@execute
                track.setVolume(clamped)
                synchronized(cueTracks) {
                    // Release finished tracks & cap pool size to avoid leaks.
                    val it = cueTracks.iterator()
                    while (it.hasNext()) {
                        val t = it.next()
                        if (t.playState != AudioTrack.PLAYSTATE_PLAYING) {
                            try { t.release() } catch (_: Exception) {}
                            it.remove()
                        }
                    }
                    while (cueTracks.size >= 4) {
                        val oldest = cueTracks.removeAt(0)
                        try { oldest.stop(); oldest.release() } catch (_: Exception) {}
                    }
                    cueTracks.add(track)
                }
                track.play()
            } catch (_: Exception) {}
        }
    }

    fun startAmbientLoop(wavBytes: ByteArray, volume: Double) {
        if (wavBytes.isEmpty()) {
            stopAmbient()
            return
        }
        val clamped = volume.toFloat().coerceIn(0f, 1f)
        executor.execute {
            stopAmbientInternal()
            try {
                val wav = parseWav(wavBytes) ?: return@execute
                val pcm = wavBytes.copyOfRange(wav.pcmOffset, wav.pcmOffset + wav.pcmLength)
                val bytesPerSample = (wav.bitsPerSample / 8).coerceAtLeast(1)
                val frameCount = pcm.size / (wav.channels * bytesPerSample)
                if (frameCount <= 0) return@execute

                requestAudioFocus()
                val track = buildTrack(wav, pcm, AudioTrack.MODE_STATIC) ?: return@execute
                track.setVolume(clamped)
                track.setLoopPoints(0, frameCount, -1)
                track.play()
                ambientTrack = track
                ambientVolume = clamped
                lastAmbientBytes = wavBytes
            } catch (_: Exception) {}
        }
    }

    fun stopAmbient() {
        executor.execute { stopAmbientInternal() }
    }

    private fun stopAmbientInternal() {
        val current = ambientTrack
        ambientTrack = null
        lastAmbientBytes = null
        if (current != null) {
            try {
                current.stop()
            } catch (_: Exception) {}
            try {
                current.release()
            } catch (_: Exception) {}
        }
        abandonAudioFocus()
    }

    private fun requestAudioFocus() {
        val mgr = audioManager ?: return
        if (hasFocus) return
        val res = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                .setOnAudioFocusChangeListener(focusListener)
                .build()
            focusRequest = req
            mgr.requestAudioFocus(req)
        } else {
            @Suppress("DEPRECATION")
            mgr.requestAudioFocus(
                focusListener,
                AudioManager.STREAM_MUSIC,
                AudioManager.AUDIOFOCUS_GAIN
            )
        }
        hasFocus = res == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
    }

    private fun abandonAudioFocus() {
        val mgr = audioManager ?: return
        if (!hasFocus) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focusRequest?.let { mgr.abandonAudioFocusRequest(it) }
            focusRequest = null
        } else {
            @Suppress("DEPRECATION")
            mgr.abandonAudioFocus(focusListener)
        }
        hasFocus = false
    }

    fun dispose() {
        stopAmbientInternal()
        synchronized(cueTracks) {
            for (t in cueTracks) {
                try { t.stop(); t.release() } catch (_: Exception) {}
            }
            cueTracks.clear()
        }
        executor.shutdownNow()
    }

    companion object {
        const val CHANNEL_NAME = "keystone/sound"
    }
}
