package com.smarthaptic.alert
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val VIBRATION_CHANNEL = "com.smarthaptic.alert/vibration"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, VIBRATION_CHANNEL)
            .setMethodCallHandler { call, result ->
                handleVibrationMethod(call, result)
            }
    }

    private fun getVibrator(): Vibrator? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val manager = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
            manager?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
    }

    private fun handleVibrationMethod(call: MethodCall, result: MethodChannel.Result) {
        val vibrator = getVibrator()
        when (call.method) {
            "getCapabilities" -> {
                if (vibrator == null) {
                    result.success(
                        mapOf(
                            "hasVibrator" to false,
                            "hasAmplitudeControl" to false,
                            "hasCustomVibrationsSupport" to false,
                            "sdkInt" to Build.VERSION.SDK_INT
                        )
                    )
                    return
                }
                val hasVib = vibrator.hasVibrator()
                val hasAmp = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vibrator.hasAmplitudeControl()
                } else {
                    false
                }
                result.success(
                    mapOf(
                        "hasVibrator" to hasVib,
                        "hasAmplitudeControl" to hasAmp,
                        "hasCustomVibrationsSupport" to hasVib,
                        "sdkInt" to Build.VERSION.SDK_INT
                    )
                )
            }

            "vibratePattern" -> {
                if (vibrator == null || !vibrator.hasVibrator()) {
                    result.error("NO_VIBRATOR", "Device does not have a hardware vibration motor.", null)
                    return
                }

                val rawTimings = call.argument<List<Number>>("timings")
                if (rawTimings.isNullOrEmpty()) {
                    result.error("INVALID_ARGS", "Vibration timings list cannot be empty.", null)
                    return
                }

                val timings = LongArray(rawTimings.size) { idx -> rawTimings[idx].toLong().coerceAtLeast(0L) }
                val rawAmplitudes = call.argument<List<Number>>("amplitudes")
                val isCritical = call.argument<Boolean>("isCritical") ?: false

                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        val hasAmp = vibrator.hasAmplitudeControl()
                        val effect = if (hasAmp && rawAmplitudes != null && rawAmplitudes.size == timings.size) {
                            val amps = IntArray(rawAmplitudes.size) { idx ->
                                val raw = rawAmplitudes[idx].toInt()
                                if (idx % 2 == 0) 0 else raw.coerceIn(1, 255)
                            }
                            VibrationEffect.createWaveform(timings, amps, -1)
                        } else {
                            VibrationEffect.createWaveform(timings, -1)
                        }

                        vibrateWithAttributes(vibrator, effect, isCritical)
                    } else {
                        vibrator.cancel()
                        @Suppress("DEPRECATION")
                        val audioAttrs = AudioAttributes.Builder()
                            .setUsage(
                                if (isCritical) AudioAttributes.USAGE_ALARM
                                else AudioAttributes.USAGE_NOTIFICATION_EVENT
                            )
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build()
                        @Suppress("DEPRECATION")
                        vibrator.vibrate(timings, -1, audioAttrs)
                    }

                    result.success(true)
                } catch (e: SecurityException) {
                    result.error("PERMISSION_DENIED", "Missing VIBRATE permission: ${e.message}", null)
                } catch (e: Exception) {
                    result.error("VIBRATION_FAILED", "Native vibration execution failed: ${e.message}", null)
                }
            }

            "vibrateDuration" -> {
                if (vibrator == null || !vibrator.hasVibrator()) {
                    result.error("NO_VIBRATOR", "Device does not have a hardware vibration motor.", null)
                    return
                }

                val durationMs = (call.argument<Number>("durationMs")?.toLong() ?: 300L).coerceAtLeast(10L)
                val amplitude = (call.argument<Number>("amplitude")?.toInt() ?: 255).coerceIn(1, 255)
                val isCritical = call.argument<Boolean>("isCritical") ?: false

                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        val effAmp = if (vibrator.hasAmplitudeControl()) {
                            amplitude
                        } else {
                            VibrationEffect.DEFAULT_AMPLITUDE
                        }
                        val effect = VibrationEffect.createOneShot(durationMs, effAmp)
                        vibrateWithAttributes(vibrator, effect, isCritical)
                    } else {
                        vibrator.cancel()
                        @Suppress("DEPRECATION")
                        val audioAttrs = AudioAttributes.Builder()
                            .setUsage(
                                if (isCritical) AudioAttributes.USAGE_ALARM
                                else AudioAttributes.USAGE_NOTIFICATION_EVENT
                            )
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build()
                        @Suppress("DEPRECATION")
                        vibrator.vibrate(durationMs, audioAttrs)
                    }

                    result.success(true)
                } catch (e: SecurityException) {
                    result.error("PERMISSION_DENIED", "Missing VIBRATE permission: ${e.message}", null)
                } catch (e: Exception) {
                    result.error("VIBRATION_FAILED", "Native duration vibration failed: ${e.message}", null)
                }
            }

            "cancel" -> {
                try {
                    vibrator?.cancel()
                    result.success(true)
                } catch (e: Exception) {
                    result.error("CANCEL_FAILED", "Failed to cancel vibration: ${e.message}", null)
                }
            }

            "getAudioState" -> {
                // Read-only diagnostic check: NEVER modifies ringer mode, volume, or audio mode.
                try {
                    val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                    val ringerName = when (audioManager?.ringerMode) {
                        AudioManager.RINGER_MODE_SILENT -> "SILENT"
                        AudioManager.RINGER_MODE_VIBRATE -> "VIBRATE"
                        AudioManager.RINGER_MODE_NORMAL -> "NORMAL"
                        else -> "UNKNOWN"
                    }
                    val audioModeName = when (audioManager?.mode) {
                        AudioManager.MODE_NORMAL -> "MODE_NORMAL"
                        AudioManager.MODE_RINGTONE -> "MODE_RINGTONE"
                        AudioManager.MODE_IN_CALL -> "MODE_IN_CALL"
                        AudioManager.MODE_IN_COMMUNICATION -> "MODE_IN_COMMUNICATION"
                        else -> "UNKNOWN"
                    }
                    result.success(
                        mapOf(
                            "ringerMode" to ringerName,
                            "audioMode" to audioModeName,
                            "ringVolume" to (audioManager?.getStreamVolume(AudioManager.STREAM_RING) ?: -1),
                            "notificationVolume" to (audioManager?.getStreamVolume(AudioManager.STREAM_NOTIFICATION) ?: -1)
                        )
                    )
                } catch (e: Exception) {
                    result.error("AUDIO_STATE_FAILED", "Failed to read audio state: ${e.message}", null)
                }
            }

            else -> result.notImplemented()
        }
    }

    private fun vibrateWithAttributes(vibrator: Vibrator, effect: VibrationEffect, isCritical: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val usage = if (isCritical) {
                VibrationAttributes.USAGE_ALARM
            } else {
                VibrationAttributes.USAGE_NOTIFICATION
            }
            val vibAttrs = VibrationAttributes.Builder()
                .setUsage(usage)
                .build()
            vibrator.vibrate(effect, vibAttrs)
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val audioAttrs = AudioAttributes.Builder()
                .setUsage(
                    if (isCritical) AudioAttributes.USAGE_ALARM
                    else AudioAttributes.USAGE_NOTIFICATION_EVENT
                )
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            @Suppress("DEPRECATION")
            vibrator.vibrate(effect, audioAttrs)
        }
    }
}
