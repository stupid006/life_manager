package com.lifemanager.life_manager

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import org.json.JSONArray
import org.json.JSONObject

/** Preferences contain only IDs and wall-clock times, never record titles or notes. */
object ReminderScheduler {
    const val CHANNEL = "task_reminders"
    private const val PREFS = "task_reminder_schedule"
    private const val KEY = "entries"
    private const val ACTION = "com.lifemanager.app.TASK_REMINDER"

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private fun read(context: Context) = JSONArray(prefs(context).getString(KEY, "[]"))
    private fun write(context: Context, entries: JSONArray) {
        check(prefs(context).edit().putString(KEY, entries.toString()).commit())
    }
    private fun token(entry: JSONObject) = "${entry.getString("date")}/${entry.getInt("minute")}"
    private fun alarm(context: Context, id: String, token: String): PendingIntent {
        val intent = Intent(context, ReminderReceiver::class.java).setAction(ACTION)
            .setData(Uri.Builder().scheme("lifemanager").authority("reminder").appendPath(id).build())
            .putExtra("id", id).putExtra("token", token)
        return PendingIntent.getBroadcast(context, 0, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun enabled(context: Context): Boolean {
        if (Build.VERSION.SDK_INT >= 33 && ContextCompat.checkSelfPermission(context,
                Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return false
        if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT >= 26) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (manager.getNotificationChannel(CHANNEL)?.importance == NotificationManager.IMPORTANCE_NONE) return false
        }
        return true
    }

    fun createChannel(context: Context) {
        if (Build.VERSION.SDK_INT >= 26) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(NotificationChannel(CHANNEL, "计划提醒",
                NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "仅对手动开启提醒的计划发送通用通知"
                lockscreenVisibility = NotificationCompat.VISIBILITY_PRIVATE
            })
        }
    }

    @Synchronized
    fun sync(context: Context, incoming: List<Map<String, Any?>>): Boolean {
        val old = read(context)
        val previous = mutableMapOf<String, JSONObject>()
        for (i in 0 until old.length()) {
            val e = old.getJSONObject(i)
            previous[e.getString("id")] = e
        }
        val entries = JSONArray()
        val replacements = mutableMapOf<String, JSONObject>()
        // Validate the complete replacement before cancelling anything.
        val ids = mutableSetOf<String>()
        for (item in incoming) {
            val id = item["id"] as String
            val date = item["date"] as String
            val minute = (item["minute"] as Number).toInt()
            require(id.isNotEmpty() && ids.add(id))
            ReminderTime.millis(date, minute)
            val e = JSONObject().put("id", id).put("date", date).put("minute", minute)
            val prior = previous[id]
            e.put("delivered", prior != null && token(prior) == token(e) && prior.optBoolean("delivered"))
            entries.put(e)
            replacements[id] = e
        }
        // Commit the new truth first: stale broadcasts will be rejected even if
        // cancellation fails. A failed sync is reported to Flutter for retry.
        write(context, entries)
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        for (e in previous.values) {
            manager.cancel(alarm(context, e.getString("id"), token(e)))
            val replacement = replacements[e.getString("id")]
            if (replacement == null || token(replacement) != token(e)) {
                NotificationManagerCompat.from(context).cancel(e.getString("id"), 1)
            }
        }
        restore(context)
        return enabled(context)
    }

    @Synchronized
    fun restore(context: Context) {
        val entries = read(context)
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val now = System.currentTimeMillis()
        createChannel(context)
        for (i in 0 until entries.length()) {
            val e = entries.getJSONObject(i)
            val pending = alarm(context, e.getString("id"), token(e))
            manager.cancel(pending)
            val target = ReminderTime.millis(e.getString("date"), e.getInt("minute"))
            // Expired reminders are not replayed on launch, boot or backup import.
            if (e.optBoolean("delivered") || target <= now || !enabled(context)) continue
            if (Build.VERSION.SDK_INT >= 23) {
                manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, target, pending)
            } else {
                manager.set(AlarmManager.RTC_WAKEUP, target, pending)
            }
        }
    }

    @Synchronized
    fun deliver(context: Context, intent: Intent) {
        if (intent.action != ACTION) return
        val id = intent.getStringExtra("id") ?: return
        val entries = read(context)
        for (i in 0 until entries.length()) {
            val e = entries.getJSONObject(i)
            if (e.getString("id") != id || token(e) != intent.getStringExtra("token")) continue
            val target = ReminderTime.millis(e.getString("date"), e.getInt("minute"))
            if (!ReminderTime.shouldDeliver(target, System.currentTimeMillis(), e.optBoolean("delivered"))) return
            e.put("delivered", true)
            write(context, entries)
            if (!enabled(context)) return
            createChannel(context)
            val open = Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            val pending = PendingIntent.getActivity(context, 0, open,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val notification = NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(android.R.drawable.ic_popup_reminder)
                .setContentTitle("计划提醒")
                .setContentText("有一项计划到了提醒时间，打开 Life Manager 查看。")
                .setContentIntent(pending).setAutoCancel(true)
                .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setPriority(NotificationCompat.PRIORITY_DEFAULT)
                .setDefaults(NotificationCompat.DEFAULT_SOUND)
                .build()
            NotificationManagerCompat.from(context).notify(id, 1, notification)
            return
        }
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        try { ReminderScheduler.deliver(context, intent) } catch (_: Exception) {
            // Never crash the app/receiver or reveal record data on a platform error.
        }
    }
}

class ReminderRestoreReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action !in setOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
                Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED)) return
        try { ReminderScheduler.restore(context) } catch (_: Exception) {
            // App resume retries reconciliation and presents failures to the user.
        }
    }
}
