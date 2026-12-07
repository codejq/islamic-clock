package com.quantumbilling.islamic_clock

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat

/** Plays the azan aloud (foreground media playback) with a Stop button. */
class AzanService : Service() {
    companion object {
        private const val CHANNEL = "azan_playing"
        private const val NOTIFICATION_ID = 41
        private const val ACTION_STOP = "stop"

        /** Notifications clear themselves from the tray after this long. */
        private const val CLEAR_AFTER_MS = 30 * 60_000L

        @Volatile
        var playing = false
            private set

        /** [sound]: a raw resource name (offline, bundled); [kind]: "a" azan or "i" iqama. */
        fun start(c: Context, label: String, sound: String, kind: String) {
            val i = Intent(c, AzanService::class.java)
                .putExtra("l", label).putExtra("s", sound).putExtra("k", kind)
            try {
                ContextCompat.startForegroundService(c, i)
            } catch (_: Exception) {
                // The system refused to start playback in the background:
                // at least show the prayer-time notification.
                showMissed(c, label, kind)
            }
        }

        fun stop(c: Context) {
            if (playing) c.stopService(Intent(c, AzanService::class.java))
        }

        private fun channel(c: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val ch = NotificationChannel(CHANNEL, "الأذان", NotificationManager.IMPORTANCE_HIGH)
                ch.description = "يظهر أثناء تشغيل الأذان مع زر الإيقاف"
                ch.setSound(null, null)
                c.getSystemService(NotificationManager::class.java).createNotificationChannel(ch)
            }
        }

        private fun title(label: String, kind: String) = when {
            kind == "i" && label.isBlank() -> "الإقامة"
            kind == "i" -> "حان الآن موعد إقامة صلاة $label"
            label.isBlank() -> "الأذان"
            else -> "حان الآن موعد أذان $label"
        }

        private fun openApp(c: Context): PendingIntent = PendingIntent.getActivity(
            c, 0, Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        private fun showMissed(c: Context, label: String, kind: String) {
            channel(c)
            val n = NotificationCompat.Builder(c, CHANNEL)
                .setSmallIcon(R.drawable.ic_stat_azan)
                .setContentTitle(title(label, kind))
                .setContentIntent(openApp(c))
                .setAutoCancel(true)
                .setTimeoutAfter(CLEAR_AFTER_MS)
                .build()
            try {
                c.getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, n)
            } catch (_: SecurityException) { }
        }
    }

    private var player: MediaPlayer? = null
    private var focus: AudioFocusRequest? = null
    private val handler = android.os.Handler(android.os.Looper.getMainLooper())

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopSelf()
            return START_NOT_STICKY
        }
        val label = intent?.getStringExtra("l") ?: ""
        val sound = intent?.getStringExtra("s") ?: ""
        val kind = intent?.getStringExtra("k") ?: "a"
        channel(this)
        val stopPi = PendingIntent.getService(
            this, 1, Intent(this, AzanService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val n: Notification = NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_azan)
            .setContentTitle(title(label, kind))
            .setContentText(if (kind == "i") "اضغط إيقاف لإيقاف الإقامة" else "اضغط إيقاف لإيقاف الأذان")
            .setContentIntent(openApp(this))
            .setDeleteIntent(stopPi)
            .addAction(0, "إيقاف", stopPi)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setOngoing(true)
            .setTimeoutAfter(CLEAR_AFTER_MS)
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIFICATION_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        } else {
            startForeground(NOTIFICATION_ID, n)
        }
        play(sound)
        // Never keep playing or showing the notification longer than that.
        handler.removeCallbacksAndMessages(null)
        handler.postDelayed({ stopSelf() }, CLEAR_AFTER_MS)
        return START_NOT_STICKY
    }

    /** The bundled recording named [sound], else the default azan. */
    private fun soundRes(sound: String): Int {
        val id = if (sound.isBlank()) 0 else resources.getIdentifier(sound, "raw", packageName)
        return if (id != 0) id else R.raw.azan_makkah
    }

    private fun play(sound: String) {
        player?.release()
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
            .build()
        val am = getSystemService(AudioManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                .setAudioAttributes(attrs).build().also { am.requestAudioFocus(it) }
        }
        try {
            player = MediaPlayer().apply {
                setAudioAttributes(attrs)
                setWakeMode(this@AzanService, PowerManager.PARTIAL_WAKE_LOCK)
                val res = soundRes(sound)
                android.util.Log.i("Azan", "play sound=$sound res=${resources.getResourceEntryName(res)}")
                setDataSource(this@AzanService, Uri.parse("android.resource://$packageName/$res"))
                setOnCompletionListener { stopSelf() }
                setOnErrorListener { _, _, _ -> stopSelf(); true }
                prepare()
                start()
            }
            playing = true
        } catch (_: Exception) {
            stopSelf()
        }
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        playing = false
        player?.release()
        player = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focus?.let { getSystemService(AudioManager::class.java).abandonAudioFocusRequest(it) }
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION") stopForeground(true)
        }
        super.onDestroy()
    }
}
