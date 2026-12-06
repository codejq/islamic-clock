package com.quantumbilling.islamic_clock

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray

/**
 * Keeps the list of upcoming azan times (computed by the Flutter side for the
 * next weeks) and arms one exact alarm for the next one. After each azan, a
 * reboot or a clock change, the next alarm is armed again from the list.
 */
object AzanScheduler {
    private const val PREFS = "azan"
    private const val KEY_LIST = "list"
    const val ACTION_AZAN = "com.quantumbilling.islamic_clock.AZAN"
    const val EXTRA_TIME = "t"
    const val EXTRA_LABEL = "l"
    const val EXTRA_SOUND = "s"
    const val EXTRA_KIND = "k"

    /** One alarm: time, prayer name, sound (raw resource name), kind ("a" azan, "i" iqama). */
    data class Entry(val t: Long, val label: String, val sound: String, val kind: String)

    fun save(c: Context, json: String) {
        c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY_LIST, json).commit()
    }

    /** The first entry strictly after [after] (epoch ms). */
    private fun next(c: Context, after: Long): Entry? {
        val raw = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY_LIST, null) ?: return null
        return try {
            val a = JSONArray(raw)
            var best: Entry? = null
            for (i in 0 until a.length()) {
                val o = a.getJSONObject(i)
                val t = o.getLong("t")
                if (t > after && (best == null || t < best.t)) {
                    best = Entry(t, o.optString("l"), o.optString("s"), o.optString("k", "a"))
                }
            }
            best
        } catch (_: Exception) { null }
    }

    fun canExact(c: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        return c.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()
    }

    private fun pending(c: Context, e: Entry?): PendingIntent =
        PendingIntent.getBroadcast(
            c, 7,
            Intent(c, AzanReceiver::class.java).setAction(ACTION_AZAN).apply {
                if (e != null) {
                    putExtra(EXTRA_TIME, e.t).putExtra(EXTRA_LABEL, e.label)
                        .putExtra(EXTRA_SOUND, e.sound).putExtra(EXTRA_KIND, e.kind)
                }
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

    /** Arms the alarm for the next azan after [after]. Returns its time, or 0. */
    fun armNext(c: Context, after: Long = System.currentTimeMillis()): Long {
        val am = c.getSystemService(AlarmManager::class.java)
        val n = next(c, after)
        if (n == null) {
            am.cancel(pending(c, null))
            return 0
        }
        val t = n.t
        val pi = pending(c, n)
        try {
            if (canExact(c)) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, t, pi)
            } else {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, t, pi)
            }
        } catch (_: SecurityException) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, t, pi)
        }
        return t
    }
}
