package com.quantumbilling.islamic_clock

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.WindowManager
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Date

class MainActivity : FlutterActivity() {
    private var pendingLocation: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "islamic_clock/native")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "schedule" -> {
                        AzanScheduler.save(this, call.argument<String>("json") ?: "[]")
                        result.success(AzanScheduler.armNext(this))
                    }
                    "testAzan" -> {
                        AzanService.start(
                            this,
                            call.argument<String>("label") ?: "",
                            call.argument<String>("sound") ?: "",
                            call.argument<String>("kind") ?: "a",
                        )
                        result.success(null)
                    }
                    "stopAzan" -> { AzanService.stop(this); result.success(null) }
                    "isPlaying" -> result.success(AzanService.playing)
                    "canExact" -> result.success(AzanScheduler.canExact(this))
                    "openExactSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            open(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName")))
                        }
                        result.success(null)
                    }
                    "notificationsEnabled" ->
                        result.success(NotificationManagerCompat.from(this).areNotificationsEnabled())
                    "requestNotifications" -> {
                        if (Build.VERSION.SDK_INT >= 33 &&
                            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                        ) {
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 2)
                        } else if (!NotificationManagerCompat.from(this).areNotificationsEnabled()) {
                            open(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName))
                        }
                        result.success(null)
                    }
                    "hijri" -> result.success(hijri(call.argument<Number>("t")?.toLong() ?: System.currentTimeMillis()))
                    "keepScreenOn" -> {
                        if (call.argument<Boolean>("on") == true)
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        result.success(null)
                    }
                    "location" -> location(result, call.argument<Boolean>("ask") != false)
                    "placeName" -> placeName(
                        call.argument<Double>("lat") ?: 0.0, call.argument<Double>("lng") ?: 0.0, result
                    )
                    else -> result.notImplemented()
                }
            }
    }

    private fun open(i: Intent) {
        try { startActivity(i) } catch (_: Exception) {
            try {
                startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
            } catch (_: Exception) { }
        }
    }

    /** Hijri (Umm al-Qura) date in Arabic with Western digits, e.g. "15 جمادى الآخرة 1448". */
    private fun hijri(t: Long): String? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return null
        return try {
            val f = android.icu.text.SimpleDateFormat(
                "d MMMM y", android.icu.util.ULocale("ar@calendar=islamic-umalqura;numbers=latn")
            )
            f.format(Date(t)) + " هـ"
        } catch (_: Exception) { null }
    }

    // ---- location (approximate, one time, never leaves the phone) ----

    /** City name for a point, from the system geocoder (no internet permission needed here). */
    private fun placeName(lat: Double, lng: Double, result: MethodChannel.Result) {
        val main = Handler(Looper.getMainLooper())
        Thread {
            val name = try {
                if (!android.location.Geocoder.isPresent()) null else {
                    @Suppress("DEPRECATION")
                    val a = android.location.Geocoder(this, java.util.Locale("ar")).getFromLocation(lat, lng, 1)?.firstOrNull()
                    a?.locality ?: a?.subAdminArea ?: a?.adminArea
                }
            } catch (_: Exception) { null }
            main.post { result.success(name) }
        }.start()
    }

    /** [ask] = false: only use the permission if already granted (automatic refresh). */
    private fun location(result: MethodChannel.Result, ask: Boolean = true) {
        if (checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED) {
            fetchLocation(result)
        } else if (!ask) {
            result.success(null)
        } else {
            pendingLocation?.success(null)
            pendingLocation = result
            requestPermissions(arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION), 1)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 1) {
            val r = pendingLocation ?: return
            pendingLocation = null
            if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) fetchLocation(r)
            else r.success(null)
        }
    }

    private fun fetchLocation(result: MethodChannel.Result) {
        val lm = getSystemService(LocationManager::class.java)
        var best: Location? = null
        for (p in listOf(LocationManager.NETWORK_PROVIDER, LocationManager.PASSIVE_PROVIDER, LocationManager.GPS_PROVIDER)) {
            try {
                val l = lm.getLastKnownLocation(p)
                if (l != null && (best == null || l.time > best.time)) best = l
            } catch (_: Exception) { }
        }
        val fresh = best != null && System.currentTimeMillis() - best.time < 6 * 3600_000L
        if (fresh) { result.success(listOf(best!!.latitude, best.longitude)); return }

        var done = false
        val fallback = best
        fun finish(l: Location?) {
            if (done) return
            done = true
            val x = l ?: fallback
            result.success(if (x == null) null else listOf(x.latitude, x.longitude))
        }
        Handler(Looper.getMainLooper()).postDelayed({ finish(null) }, 20_000)
        try {
            val provider = if (lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER))
                LocationManager.NETWORK_PROVIDER else LocationManager.PASSIVE_PROVIDER
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                lm.getCurrentLocation(provider, null, mainExecutor) { finish(it) }
            } else {
                @Suppress("DEPRECATION")
                lm.requestSingleUpdate(provider, { finish(it) }, Looper.getMainLooper())
            }
        } catch (_: Exception) {
            finish(null)
        }
    }

    override fun onResume() {
        super.onResume()
        // Re-arm in case the exact-alarm permission was just granted.
        AzanScheduler.armNext(this)
    }
}
