package com.kalkan.kalkanmobile

import android.annotation.TargetApi
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

/**
 * Arama kontrolünün ayarı, numara sorgusu ve uyarı bildirimi.
 * Arayan numara hiçbir yere yazılmaz ve loglanmaz.
 */
object CallCheck {
    private const val PREFS = "call_check"
    private const val ENABLED = "enabled"
    private const val API_URL = "api_url"
    private const val CHANNEL = "call_warnings"
    private const val NOTIFICATION_ID = 4101
    private const val TIMEOUT_MS = 4000

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun isEnabled(context: Context) = prefs(context).getBoolean(ENABLED, false)

    fun setEnabled(context: Context, enabled: Boolean, apiUrl: String? = null) {
        val editor = prefs(context).edit().putBoolean(ENABLED, enabled)
        if (apiUrl != null) editor.putString(API_URL, apiUrl.trimEnd('/'))
        editor.apply()
    }

    /** Numarayı "+905XXXXXXXXX" biçimine getirir; rakam yoksa null. */
    fun normalize(raw: String): String? {
        val digits = raw.filter { it.isDigit() }
        return when {
            digits.isEmpty() -> null
            raw.trim().startsWith("+") -> "+$digits"
            digits.startsWith("00") -> "+${digits.drop(2)}"
            digits.length == 11 && digits.startsWith("0") -> "+90${digits.drop(1)}"
            digits.length == 10 && digits.startsWith("5") -> "+90$digits"
            else -> "+$digits"
        }
    }

    /**
     * Numara listedeyse kaç ailede şikâyet edildiğini döner.
     * Listede değilse ya da sunucuya ulaşılamazsa null: hiçbir şey söylenmez.
     * Sunucuya numaranın kendisi değil SHA-256 özeti gider.
     */
    fun reportsFor(context: Context, number: String): Int? {
        val base = prefs(context).getString(API_URL, null) ?: return null
        val hash = MessageDigest.getInstance("SHA-256")
            .digest(number.toByteArray())
            .joinToString("") { "%02x".format(it) }
        return try {
            val connection = URL("$base/numbers/check").openConnection() as HttpURLConnection
            try {
                connection.requestMethod = "POST"
                connection.connectTimeout = TIMEOUT_MS
                connection.readTimeout = TIMEOUT_MS
                connection.doOutput = true
                connection.setRequestProperty("Content-Type", "application/json")
                connection.outputStream.use {
                    it.write(JSONObject().put("number_sha256", hash).toString().toByteArray())
                }
                if (connection.responseCode != 200) return null
                val body = JSONObject(connection.inputStream.bufferedReader().use { it.readText() })
                if (body.optBoolean("flagged")) body.optInt("reports") else null
            } finally {
                connection.disconnect()
            }
        } catch (_: Exception) {
            null
        }
    }

    /** Dil olgusaldır: numaraya "dolandırıcı" denmez. */
    @TargetApi(Build.VERSION_CODES.O)
    fun warn(context: Context, reports: Int) {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, "Arama uyarıları", NotificationManager.IMPORTANCE_HIGH),
        )
        val open = PendingIntent.getActivity(
            context,
            0,
            Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val text = "Bu numara $reports ailede şikâyet edildi. Para, altın ya da kod vermeyin."
        manager.notify(
            NOTIFICATION_ID,
            Notification.Builder(context, CHANNEL)
                .setSmallIcon(android.R.drawable.stat_sys_warning)
                .setColor(0xFF9E2438.toInt())
                .setContentTitle("Dikkat: şikâyet edilen numara")
                .setContentText(text)
                .setStyle(Notification.BigTextStyle().bigText(text))
                .setContentIntent(open)
                // Metinde kişisel veri yok; kilit ekranında da okunsun.
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setAutoCancel(true)
                .build(),
        )
    }
}
