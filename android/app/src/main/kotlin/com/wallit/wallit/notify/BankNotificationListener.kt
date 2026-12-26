package com.wallit.wallit.notify

import android.app.Notification
import android.content.Context
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import androidx.core.app.NotificationManagerCompat
import org.json.JSONArray
import org.json.JSONObject

/**
 * إشعارات التطبيقات المالية (InstaPay، المحافظ، تطبيقات البنوك، valU...): بنحفظ اللي شكله عملية
 * (فيه رقم وعملة) عشان التطبيق يقراه زي رسايل البنك. مفيش حاجة بتطلع برّه الموبايل.
 * المستخدم بيفعّلها بنفسه من إعدادات "الوصول للإشعارات".
 */
class BankNotificationListener : NotificationListenerService() {
    override fun onNotificationPosted(sbn: StatusBarNotification) {
        try {
            if (sbn.packageName == packageName || sbn.isOngoing) return
            val extras = sbn.notification.extras
            val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
            val text = (extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
                ?: extras.getCharSequence(Notification.EXTRA_TEXT))?.toString().orEmpty()
            val body = listOf(title, text).filter { it.isNotBlank() }.joinToString(" - ")
            if (!looksLikeTransaction(body)) return
            val label = try {
                packageManager.getApplicationLabel(packageManager.getApplicationInfo(sbn.packageName, 0)).toString()
            } catch (e: Exception) {
                sbn.packageName
            }
            store(this, label, body, sbn.postTime)
        } catch (_: Exception) {
        }
    }

    companion object {
        private const val PREFS = "wallit_notifications"
        private const val KEY = "items"
        private const val MAX = 300
        private val money = Regex("(EGP|LE|L\\.E|جم|ج\\.م|جنيه|جنية)", RegexOption.IGNORE_CASE)
        private val digit = Regex("[0-9٠-٩]")

        fun looksLikeTransaction(s: String) = s.length in 10..1000 && money.containsMatchIn(s) && digit.containsMatchIn(s)

        fun isEnabled(context: Context) =
            NotificationManagerCompat.getEnabledListenerPackages(context).contains(context.packageName)

        @Synchronized
        fun store(context: Context, sender: String, body: String, date: Long) {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val arr = JSONArray(prefs.getString(KEY, "[]"))
            // نفس الإشعار ممكن يتحدّث كذا مرة.
            for (i in 0 until arr.length()) {
                val o = arr.getJSONObject(i)
                if (o.optString("body") == body && Math.abs(o.optLong("date") - date) < 120_000) return
            }
            arr.put(JSONObject().put("sender", sender).put("body", body).put("date", date))
            val start = maxOf(0, arr.length() - MAX)
            val kept = JSONArray()
            for (i in start until arr.length()) kept.put(arr.get(i))
            prefs.edit().putString(KEY, kept.toString()).apply()
        }

        /** الإشعارات المحفوظة من [since] (ملي ثانية). */
        @Synchronized
        fun read(context: Context, since: Long): List<Map<String, Any>> {
            val arr = JSONArray(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, "[]"))
            val out = ArrayList<Map<String, Any>>()
            for (i in 0 until arr.length()) {
                val o = arr.getJSONObject(i)
                val date = o.optLong("date")
                if (date > since) out.add(mapOf("sender" to o.optString("sender"), "body" to o.optString("body"), "date" to date))
            }
            return out
        }
    }
}
