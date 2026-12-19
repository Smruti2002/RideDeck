package app.ridedeck.ridedeck

import android.Manifest
import android.app.KeyguardManager
import android.content.ComponentName
import android.content.pm.PackageManager
import android.content.Intent
import android.content.IntentFilter
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.speech.tts.TextToSpeech
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/** Native bridge: thermal status, battery temperature, media session, brightness, speech. */
class MainActivity : FlutterActivity() {
    private var tts: TextToSpeech? = null
    private var ttsReady = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        tts = TextToSpeech(this) { status ->
            ttsReady = status == TextToSpeech.SUCCESS
            if (ttsReady) tts?.language = Locale.getDefault()
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ridedeck/platform")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getThermalStatus" -> {
                        val pm = getSystemService(POWER_SERVICE) as PowerManager
                        result.success(if (Build.VERSION.SDK_INT >= 29) pm.currentThermalStatus else 0)
                    }
                    "getBatteryTempC" -> {
                        val i = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
                        val t = i?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, Int.MIN_VALUE)
                        result.success(if (t == null || t == Int.MIN_VALUE) null else t / 10.0)
                    }
                    "setBrightness" -> {
                        val v = (call.argument<Double>("value") ?: -1.0).toFloat()
                        val lp = window.attributes
                        lp.screenBrightness = if (v < 0) WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE else v
                        window.attributes = lp
                        result.success(null)
                    }
                    "speak" -> {
                        if (ttsReady) tts?.speak(call.argument<String>("text") ?: "", TextToSpeech.QUEUE_FLUSH, null, "ridedeck")
                        result.success(null)
                    }
                    "hasMediaAccess" -> {
                        val enabled = Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
                        result.success(enabled?.contains(packageName) == true)
                    }
                    "openMediaAccessSettings" -> {
                        startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(null)
                    }
                    "getMediaInfo" -> result.success(mediaInfo())
                    "askNotificationPermission" -> {
                        if (Build.VERSION.SDK_INT >= 33 &&
                            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                        ) {
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 41)
                        }
                        result.success(null)
                    }
                    "isDeviceSecure" -> {
                        val km = getSystemService(KEYGUARD_SERVICE) as KeyguardManager
                        result.success(km.isDeviceSecure)
                    }
                    "openSecuritySettings" -> {
                        startActivity(Intent(Settings.ACTION_SECURITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(null)
                    }
                    "getFreeBytes" -> result.success(android.os.StatFs(filesDir.path).availableBytes)
                    "mediaCommand" -> {
                        val c = activeController()
                        when (call.argument<String>("command")) {
                            "playPause" -> if (c?.playbackState?.state == PlaybackState.STATE_PLAYING) c.transportControls.pause() else c?.transportControls?.play()
                            "next" -> c?.transportControls?.skipToNext()
                            "previous" -> c?.transportControls?.skipToPrevious()
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun activeController(): MediaController? = try {
        val msm = getSystemService(MEDIA_SESSION_SERVICE) as MediaSessionManager
        msm.getActiveSessions(ComponentName(this, RideDeckNotificationListener::class.java)).firstOrNull()
    } catch (e: SecurityException) {
        null // notification access not granted yet
    }

    private fun mediaInfo(): Map<String, Any?>? {
        val c = activeController() ?: return null
        val md = c.metadata
        return mapOf(
            "title" to md?.getString(android.media.MediaMetadata.METADATA_KEY_TITLE),
            "artist" to md?.getString(android.media.MediaMetadata.METADATA_KEY_ARTIST),
            "playing" to (c.playbackState?.state == PlaybackState.STATE_PLAYING),
        )
    }

    override fun onDestroy() {
        tts?.shutdown()
        super.onDestroy()
    }
}
