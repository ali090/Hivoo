package com.me.hivvo

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.Locale

/** Set by MainActivity so the service stays quiet while the app is on screen. */
object HivvoState {
    @Volatile var foreground = false
}

/**
 * Keeps a light loop running (foreground service) that asks the Worker every ~30 s whether
 * anything new arrived (GET /api/inbox) and shows a notification. No Firebase needed.
 */
class NotifierService : Service() {
    @Volatile private var running = false
    private var worker: Thread? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        createChannels()
        val ar = Locale.getDefault().language == "ar"
        val ongoing = builder(CH_SERVICE)
            .setSmallIcon(android.R.drawable.stat_notify_chat)
            .setContentTitle(if (ar) "هيڤو يستقبل الرسائل" else "Hivvo is listening for messages")
            .setOngoing(true)
            .setContentIntent(openApp())
            .build()
        try {
            if (Build.VERSION.SDK_INT >= 34) {
                // FOREGROUND_SERVICE_TYPE_SPECIAL_USE = 1 shl 30
                startForeground(ONGOING_ID, ongoing, 0x40000000)
            } else {
                startForeground(ONGOING_ID, ongoing)
            }
        } catch (e: Exception) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (!running) {
            running = true
            worker = Thread { loop() }.also { it.isDaemon = true; it.start() }
        }
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        worker?.interrupt()
        super.onDestroy()
    }

    private fun prefs() = getSharedPreferences("hivvo", MODE_PRIVATE)

    private fun loop() {
        while (running) {
            val p = prefs()
            val token = p.getString("token", null)
            if (token == null || p.getString("notify", "false") != "true") {
                stopSelf()
                return
            }
            var wait = 30_000L
            try {
                val after = p.getLong("notifyAfter", 0L)
                val conn = URL("$BASE/api/inbox?after=$after").openConnection() as HttpURLConnection
                conn.connectTimeout = 15_000
                conn.readTimeout = 15_000
                conn.setRequestProperty("Authorization", "Bearer $token")
                conn.setRequestProperty("x-hivvo-background", "1")
                when (conn.responseCode) {
                    200 -> {
                        val json = JSONObject(conn.inputStream.bufferedReader().readText())
                        handle(json)
                        p.edit().putLong("notifyAfter", json.getLong("now")).apply()
                    }
                    401 -> {
                        stopSelf()
                        return
                    }
                    else -> wait = 60_000L
                }
                conn.disconnect()
            } catch (e: InterruptedException) {
                return
            } catch (e: Exception) {
                wait = 60_000L // offline: try again later
            }
            try {
                Thread.sleep(wait)
            } catch (e: InterruptedException) {
                return
            }
        }
    }

    private fun mutedIds(): Set<String> {
        val raw = prefs().getString("chanPrefs", null) ?: return emptySet()
        return try {
            val arr = JSONObject(raw).optJSONArray("mute") ?: return emptySet()
            (0 until arr.length()).map { arr.getString(it) }.toSet()
        } catch (e: Exception) {
            emptySet()
        }
    }

    private fun handle(json: JSONObject) {
        if (HivvoState.foreground) return
        val items = json.optJSONArray("items") ?: return
        val muted = mutedIds()
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        for (i in 0 until items.length()) {
            val item = items.getJSONObject(i)
            val id = item.getString("id")
            val mention = item.optBoolean("mention", false)
            if (id in muted && !mention) continue
            val who = item.optString("username")
            val text = "$who: ${item.optString("preview")}"
            val n = builder(CH_MESSAGES)
                .setSmallIcon(android.R.drawable.stat_notify_chat)
                .setContentTitle(item.optString("title"))
                .setContentText(text)
                .setStyle(Notification.BigTextStyle().bigText(text))
                .setAutoCancel(true)
                .setContentIntent(openApp())
                .build()
            nm.notify(id.hashCode(), n)
        }
    }

    private fun openApp(): PendingIntent {
        val intent = Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    @Suppress("DEPRECATION")
    private fun builder(channel: String): Notification.Builder =
        if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, channel) else Notification.Builder(this)

    private fun createChannels() {
        if (Build.VERSION.SDK_INT < 26) return
        val ar = Locale.getDefault().language == "ar"
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.createNotificationChannel(
            NotificationChannel(CH_SERVICE, if (ar) "الخدمة الخلفية" else "Background service", NotificationManager.IMPORTANCE_MIN),
        )
        nm.createNotificationChannel(
            NotificationChannel(CH_MESSAGES, if (ar) "الرسائل" else "Messages", NotificationManager.IMPORTANCE_HIGH),
        )
    }

    companion object {
        private const val BASE = "https://hivvo.luyaluya131.workers.dev"
        private const val CH_SERVICE = "hivvo_service"
        private const val CH_MESSAGES = "hivvo_messages"
        private const val ONGOING_ID = 1

        fun start(context: Context) {
            val i = Intent(context, NotifierService::class.java)
            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(i) else context.startService(i)
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, NotifierService::class.java))
        }
    }
}

/** Restarts the notifier after a reboot when the user turned notifications on. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return
        val p = context.getSharedPreferences("hivvo", Context.MODE_PRIVATE)
        if (p.getString("notify", "false") == "true" && p.getString("token", null) != null) {
            try {
                NotifierService.start(context)
            } catch (e: Exception) {
                // Not allowed to start from the background on this device: ignore.
            }
        }
    }
}
