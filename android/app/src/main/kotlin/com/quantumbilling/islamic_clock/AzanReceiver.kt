package com.quantumbilling.islamic_clock

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import kotlin.math.abs

/** Azan alarm, boot, app update and clock/time-zone changes. */
class AzanReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        if (i.action == AzanScheduler.ACTION_AZAN) {
            val t = i.getLongExtra(AzanScheduler.EXTRA_TIME, 0L)
            // Skip an azan that is long overdue (phone was off, alarm delayed).
            if (abs(System.currentTimeMillis() - t) < 15 * 60_000L) {
                AzanService.start(
                    c,
                    i.getStringExtra(AzanScheduler.EXTRA_LABEL) ?: "",
                    i.getStringExtra(AzanScheduler.EXTRA_SOUND) ?: "",
                    i.getStringExtra(AzanScheduler.EXTRA_KIND) ?: "a",
                )
            }
            AzanScheduler.armNext(c, maxOf(t, System.currentTimeMillis()))
        } else {
            AzanScheduler.armNext(c)
            if (i.action == Intent.ACTION_BOOT_COMPLETED) {
                if (ClockDevice.relaunch(c)) ClockDevice.armCheck(c, 5_000L)
                if (ClockDevice.boot(c)) ClockDevice.openClock(c)
            } else if (i.action == Intent.ACTION_MY_PACKAGE_REPLACED && ClockDevice.relaunch(c)) {
                ClockDevice.armCheck(c, 5_000L)
            }
        }
    }
}
