package app.ridedeck.ridedeck

import android.Manifest
import android.app.Activity
import android.app.KeyguardManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.Ringtone
import android.media.RingtoneManager
import android.net.Uri
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.ContactsContract
import android.telephony.SmsManager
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

private const val REQ_SMS = 42
private const val REQ_CONTACT = 43
private const val ACTION_SMS_SENT = "app.ridedeck.ridedeck.SMS_SENT"

/** Native bridge: thermal status, battery temperature, media session, brightness, speech, and the safety kit's SMS, alarm, lock-screen display and contact picker. */
class MainActivity : FlutterActivity() {
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var channel: MethodChannel? = null
    private var smsRequest = 1000

    /**
     * Android's verdict on each SMS part (sent to the network, or failed with
     * no service, radio off, …). Passed to Dart, which retries failures.
     */
    private val smsSent = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            channel?.invokeMethod(
                "smsResult",
                mapOf(
                    "id" to intent.getStringExtra("id"),
                    "to" to intent.getStringExtra("to"),
                    "part" to intent.getIntExtra("part", 0),
                    "parts" to intent.getIntExtra("parts", 1),
                    "ok" to (resultCode == Activity.RESULT_OK),
                    "code" to resultCode,
                ),
            )
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        tts = TextToSpeech(this) { status ->
            ttsReady = status == TextToSpeech.SUCCESS
            if (ttsReady) tts?.language = Locale.getDefault()
        }
        val filter = IntentFilter(ACTION_SMS_SENT)
        if (Build.VERSION.SDK_INT >= 33) {
            registerReceiver(smsSent, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag") registerReceiver(smsSent, filter)
        }
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ridedeck/platform")
        channel!!.setMethodCallHandler { call, result ->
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
                    "hasSmsPermission" -> result.success(
                        checkSelfPermission(Manifest.permission.SEND_SMS) == PackageManager.PERMISSION_GRANTED
                    )
                    "askSmsPermission" -> {
                        if (checkSelfPermission(Manifest.permission.SEND_SMS) == PackageManager.PERMISSION_GRANTED) {
                            result.success(true)
                        } else {
                            pendingSms = result
                            requestPermissions(arrayOf(Manifest.permission.SEND_SMS), REQ_SMS)
                        }
                    }
                    "sendSms" -> {
                        val to = call.argument<List<String>>("to") ?: emptyList()
                        val text = call.argument<String>("text") ?: ""
                        result.success(sendSms(to, text, call.argument<String>("id") ?: ""))
                    }
                    "openSmsComposer" -> {
                        val to = call.argument<List<String>>("to") ?: emptyList()
                        val text = call.argument<String>("text") ?: ""
                        val i = Intent(Intent.ACTION_SENDTO, Uri.parse("smsto:" + to.joinToString(";")))
                            .putExtra("sms_body", text)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        try {
                            startActivity(i)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    "startAlarm" -> {
                        startAlarm()
                        result.success(null)
                    }
                    "stopAlarm" -> {
                        stopAlarm()
                        result.success(null)
                    }
                    "setShowWhenLocked" -> {
                        val on = call.argument<Boolean>("on") ?: false
                        if (Build.VERSION.SDK_INT >= 27) {
                            setShowWhenLocked(on)
                            setTurnScreenOn(on)
                        }
                        result.success(null)
                    }
                    "pickContact" -> {
                        pendingContact = result
                        try {
                            startActivityForResult(
                                Intent(Intent.ACTION_PICK, ContactsContract.CommonDataKinds.Phone.CONTENT_URI),
                                REQ_CONTACT,
                            )
                        } catch (e: Exception) {
                            pendingContact = null
                            result.success(null)
                        }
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

    private var pendingSms: MethodChannel.Result? = null
    private var pendingContact: MethodChannel.Result? = null
    private var alarm: Ringtone? = null
    private var vibrator: Vibrator? = null

    /** Sends through the phone's own SMS; queued by Android with no signal. */
    private fun sendSms(to: List<String>, text: String, id: String): Map<String, Any> {
        if (checkSelfPermission(Manifest.permission.SEND_SMS) != PackageManager.PERMISSION_GRANTED) {
            return mapOf("sent" to 0, "error" to "no permission")
        }
        val sms = if (Build.VERSION.SDK_INT >= 31) getSystemService(SmsManager::class.java) else @Suppress("DEPRECATION") SmsManager.getDefault()
        var sent = 0
        var error = ""
        for (n in to) {
            try {
                val parts = sms.divideMessage(text)
                val sentIntents = ArrayList<PendingIntent>()
                for (i in parts.indices) {
                    val intent = Intent(ACTION_SMS_SENT).setPackage(packageName)
                        .putExtra("id", id).putExtra("to", n)
                        .putExtra("part", i).putExtra("parts", parts.size)
                    sentIntents.add(
                        PendingIntent.getBroadcast(
                            this, smsRequest++, intent,
                            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_ONE_SHOT,
                        ),
                    )
                }
                sms.sendMultipartTextMessage(n, null, parts, sentIntents, null)
                sent++
            } catch (e: Exception) {
                error = e.javaClass.simpleName
            }
        }
        return mapOf("sent" to sent, "error" to error)
    }

    /** Loud alarm on the alarm stream (plays even on silent), plus vibration. */
    private fun startAlarm() {
        stopAlarm()
        val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
        alarm = RingtoneManager.getRingtone(this, uri)?.apply {
            audioAttributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            if (Build.VERSION.SDK_INT >= 28) isLooping = true
            play()
        }
        vibrator = if (Build.VERSION.SDK_INT >= 31) {
            (getSystemService(VIBRATOR_MANAGER_SERVICE) as VibratorManager).defaultVibrator
        } else {
            @Suppress("DEPRECATION") getSystemService(VIBRATOR_SERVICE) as Vibrator
        }
        vibrator?.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 800, 400), 0))
    }

    private fun stopAlarm() {
        alarm?.stop()
        alarm = null
        vibrator?.cancel()
        vibrator = null
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_SMS) {
            pendingSms?.success(grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED)
            pendingSms = null
        }
    }

    @Deprecated("Activity result API needs AndroidX; this activity is plain.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQ_CONTACT) return
        val r = pendingContact ?: return
        pendingContact = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            r.success(null)
            return
        }
        // The picker grants read access to this one contact only: no
        // contacts permission needed.
        contentResolver.query(
            uri,
            arrayOf(
                ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                ContactsContract.CommonDataKinds.Phone.NUMBER,
            ),
            null, null, null,
        )?.use { c ->
            if (c.moveToFirst()) {
                r.success(mapOf("name" to c.getString(0), "number" to c.getString(1)))
                return
            }
        }
        r.success(null)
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
        try {
            unregisterReceiver(smsSent)
        } catch (e: IllegalArgumentException) {
        }
        channel = null
        stopAlarm()
        tts?.shutdown()
        super.onDestroy()
    }
}
