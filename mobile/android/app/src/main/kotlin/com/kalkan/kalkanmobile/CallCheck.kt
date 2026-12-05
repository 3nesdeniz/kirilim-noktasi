package com.kalkan.kalkanmobile

import android.annotation.TargetApi
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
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
    private const val SCREEN = "screen"
    private const val TOKEN = "token"
    private const val CHANNEL = "call_warnings"
    private const val NOTIFICATION_ID = 4101
    private const val TIMEOUT_MS = 4000
    private val RELAUNCH_DELAYS_MS = longArrayOf(1000, 2500)

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun isEnabled(context: Context) = prefs(context).getBoolean(ENABLED, false)

    fun setEnabled(context: Context, enabled: Boolean, apiUrl: String? = null) {
        val editor = prefs(context).edit().putBoolean(ENABLED, enabled)
        if (apiUrl != null) editor.putString(API_URL, apiUrl.trimEnd('/'))
        editor.apply()
    }

    /** Sunucuya girişten sonraki anahtar ve API adresi. Çıkışta anahtar silinir. */
    fun setToken(context: Context, token: String?, apiUrl: String? = null) {
        val editor = prefs(context).edit()
        if (token.isNullOrEmpty()) editor.remove(TOKEN) else editor.putString(TOKEN, token)
        if (!apiUrl.isNullOrEmpty()) editor.putString(API_URL, apiUrl.trimEnd('/'))
        editor.apply()
    }

    fun token(context: Context): String? = prefs(context).getString(TOKEN, null)

    fun apiUrl(context: Context): String? = prefs(context).getString(API_URL, null)

    /** Uyarı ekranı seçili mi ve Android buna izin veriyor mu. */
    fun showsScreen(context: Context) =
        prefs(context).getBoolean(SCREEN, false) && Settings.canDrawOverlays(context)

    fun setShowsScreen(context: Context, value: Boolean) =
        prefs(context).edit().putBoolean(SCREEN, value).apply()

    /** Dil olgusaldır: numaraya "dolandırıcı" denmez. */
    fun reportText(reports: Int) = "Bu numara $reports ailede şikâyet edildi."

    /** Bildirim her zaman gider; seçiliyse uyarı ekranı da açılır. */
    @TargetApi(Build.VERSION_CODES.O)
    fun alert(context: Context, reports: Int) {
        warn(context, reports)
        // Arka plandan ekran açmaya "üstte göster" izni olanlar yetkilidir.
        if (showsScreen(context)) {
            val started = SystemClock.elapsedRealtime()
            showWarning(context, reports)
            // Kilitli ekranda Telefon uygulaması tam ekran açılır ve uyarının üstüne
            // çıkabilir. Uyarı kapatılmadıysa kısa süre sonra yeniden öne getirilir.
            val handler = Handler(Looper.getMainLooper())
            for (delay in RELAUNCH_DELAYS_MS) {
                handler.postDelayed({
                    if (CallWarningActivity.lastClosed < started) showWarning(context, reports)
                }, delay)
            }
        }
    }

    private fun showWarning(context: Context, reports: Int) {
        runCatching {
            context.startActivity(
                Intent(context, CallWarningActivity::class.java)
                    .putExtra(CallWarningActivity.EXTRA_REPORTS, reports)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            )
        }
    }

    /** Numarayı "+905XXXXXXXXX" biçimine getirir; rakam yoksa null. */
    /** Sunucuya numaranın kendisi değil SHA-256 özeti gider (onaltılık, küçük harf). */
    fun hashOf(number: String): String = MessageDigest.getInstance("SHA-256")
        .digest(number.toByteArray())
        .joinToString("") { "%02x".format(it) }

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
        val hash = hashOf(number)
        return try {
            val connection = URL("$base/numbers/check").openConnection() as HttpURLConnection
            try {
                connection.requestMethod = "POST"
                connection.connectTimeout = TIMEOUT_MS
                connection.readTimeout = TIMEOUT_MS
                connection.doOutput = true
                connection.setRequestProperty("Content-Type", "application/json")
                prefs(context).getString(TOKEN, null)?.let {
                    connection.setRequestProperty("Authorization", "Bearer $it")
                }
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

    @TargetApi(Build.VERSION_CODES.O)
    private fun warn(context: Context, reports: Int) {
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
        val text = "${reportText(reports)} Para, altın ya da kod vermeyin."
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
