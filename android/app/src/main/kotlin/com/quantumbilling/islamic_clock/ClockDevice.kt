package com.quantumbilling.islamic_clock

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PowerManager
import android.provider.Settings

/**
 * Options for a phone or tablet used only as a wall clock (both off by default):
 * - [boot]: open the clock after the phone restarts, shown over the lock screen;
 * - [relaunch]: reopen it within a minute if it was closed or crashed
 *   (a repeating alarm checks whether the clock is still on screen).
 * Android lets an app open itself from the background only with the
 * "display over other apps" permission, so both need it.
 */
object ClockDevice {
    private const val PREFS = "device"
    private const val ACTION_CHECK = "com.quantumbilling.islamic_clock.CHECK"
    private const val CHECK_EVERY_MS = 60_000L

    fun boot(c: Context) = prefs(c).getBoolean("boot", false)
    fun relaunch(c: Context) = prefs(c).getBoolean("relaunch", false)

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun set(c: Context, boot: Boolean, relaunch: Boolean) {
        prefs(c).edit().putBoolean("boot", boot).putBoolean("relaunch", relaunch).commit()
        if (relaunch) armCheck(c) else cancelCheck(c)
    }

    fun canOverlay(c: Context) =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(c)

    /** Opens the clock (from a receiver: needs the overlay permission on Android 10+). */
    fun openClock(c: Context) {
        try {
            c.startActivity(
                Intent(c, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            )
        } catch (_: Exception) { }
    }

    private fun checkIntent(c: Context): PendingIntent = PendingIntent.getBroadcast(
        c, 9, Intent(c, CheckReceiver::class.java).setAction(ACTION_CHECK),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    /** Next watchdog check in [delay] ms. */
    fun armCheck(c: Context, delay: Long = CHECK_EVERY_MS) {
        val am = c.getSystemService(AlarmManager::class.java)
        val at = System.currentTimeMillis() + delay
        try {
            if (AzanScheduler.canExact(c)) am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, checkIntent(c))
            else am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, checkIntent(c))
        } catch (_: SecurityException) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, checkIntent(c))
        }
    }

    private fun cancelCheck(c: Context) {
        c.getSystemService(AlarmManager::class.java).cancel(checkIntent(c))
    }

    /** Called by the watchdog alarm. */
    fun check(c: Context) {
        if (!relaunch(c)) return
        armCheck(c)
        if (MainActivity.onScreen) return
        // Screen off with the clock still open: nothing to do until it wakes.
        val interactive = c.getSystemService(PowerManager::class.java).isInteractive
        if (!interactive && MainActivity.alive) return
        openClock(c)
    }

    class CheckReceiver : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) = check(c)
    }
}
