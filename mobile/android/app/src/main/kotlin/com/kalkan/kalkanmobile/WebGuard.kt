package com.kalkan.kalkanmobile

import android.content.ComponentName
import android.content.Context
import android.provider.Settings
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/**
 * Web korumasının sunucu sorgusu ve uyarı metinleri. Alan adı hiçbir yere
 * yazılmaz ve loglanmaz; yalnızca bellekte kısa süre tutulur.
 */
object WebGuard {
    private const val TIMEOUT_MS = 3000

    sealed interface Result {
        /** Listede yok. Hiçbir şey söylenmez; bu, adresin sorunsuz olduğu anlamına gelmez. */
        object Clear : Result

        /** [kind]: `listed` (zararlı adres listesinde) ya da `similar` (benziyor). */
        class Flagged(val kind: String, val institution: String?) : Result

        /** Sunucuya ulaşılamadı, giriş yok ya da cevap anlaşılmadı: uyarı gösterilmez. */
        object Failed : Result
    }

    /** Hizmet Android ayarlarında açık mı. */
    fun isEnabled(context: Context): Boolean {
        val enabled = Settings.Secure.getString(
            context.contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
        ) ?: return false
        val mine = ComponentName(context, WebGuardService::class.java)
        return enabled.split(':').any { ComponentName.unflattenFromString(it) == mine }
    }

    fun lookup(context: Context, host: String): Result {
        val base = CallCheck.apiUrl(context) ?: return Result.Failed
        val token = CallCheck.token(context) ?: return Result.Failed
        return try {
            val connection = URL("$base/url/check").openConnection() as HttpURLConnection
            try {
                connection.requestMethod = "POST"
                connection.connectTimeout = TIMEOUT_MS
                connection.readTimeout = TIMEOUT_MS
                connection.doOutput = true
                connection.setRequestProperty("Content-Type", "application/json")
                connection.setRequestProperty("Authorization", "Bearer $token")
                connection.outputStream.use {
                    it.write(JSONObject().put("domain", host).toString().toByteArray())
                }
                if (connection.responseCode != 200) return Result.Failed
                val body = JSONObject(connection.inputStream.bufferedReader().use { it.readText() })
                if (!body.optBoolean("flagged")) return Result.Clear
                Result.Flagged(
                    kind = body.optString("kind", "listed"),
                    institution = if (body.isNull("institution")) null
                    else body.optString("institution").takeIf { it.isNotBlank() },
                )
            } finally {
                connection.disconnect()
            }
        } catch (_: Exception) {
            Result.Failed
        }
    }

    /** Dil olgusaldır: siteye "dolandırıcı" denmez, "güvenli" de denmez. */
    fun reason(flagged: Result.Flagged) = when {
        flagged.institution != null -> "Bu, resmî ${flagged.institution} sitesi değil."
        flagged.kind == "similar" -> "Bu adres, zararlı bir adrese benziyor."
        else -> "Bu adres zararlı adres listesinde."
    }
}
