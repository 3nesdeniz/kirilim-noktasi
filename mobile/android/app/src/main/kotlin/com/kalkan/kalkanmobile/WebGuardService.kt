package com.kalkan.kalkanmobile

import android.accessibilityservice.AccessibilityService
import android.graphics.PixelFormat
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import java.util.concurrent.Executors

/**
 * Chrome'un adres çubuğundaki alan adını okur; zararlı adres listesindeyse
 * tam ekran uyarı gösterir. Sayfa içeriğine, parolaya ya da yazılanlara
 * bakılmaz. Alan adı saklanmaz; yalnızca bellekte kısa süre tutulur.
 *
 * Hata, ağ kesintisi ya da giriş yokken hiçbir şey gösterilmez: tarayıcı
 * her zaman olduğu gibi çalışır.
 */
class WebGuardService : AccessibilityService() {
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()

    /** Alan adı -> (geçerlilik sonu, sonuç). Yalnızca bellekte, en çok 100 kayıt. */
    private val cache = object : LinkedHashMap<String, Pair<Long, WebGuard.Result>>(64, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Pair<Long, WebGuard.Result>>?) =
            size > 100
    }
    private val asking = HashSet<String>()
    private val allowedUntil = HashMap<String, Long>()
    private val quietUntil = HashMap<String, Long>()

    private var latestHost: String? = null
    private var lastRead = 0L
    private var overlay: android.view.View? = null
    private var overlayHost: String? = null

    override fun onServiceConnected() {
        instance = this
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent) {
        val pkg = event.packageName?.toString() ?: return
        if (pkg !in CHROME) {
            // Kullanıcı başka bir uygulamaya geçtiyse uyarı ekranı telefonu kilitlemesin.
            // Klavye ve bildirim paneli gibi pencereler uygulama değişimi sayılmaz:
            // karar, odaktaki pencerenin hangi uygulamaya ait olduğuna göre verilir.
            if (overlay != null && event.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
                val active = rootInActiveWindow?.packageName?.toString()
                if (active != null && active != packageName && active !in CHROME && active != SYSTEM_UI) {
                    hideOverlay()
                }
            }
            return
        }
        val now = SystemClock.uptimeMillis()
        if (now - lastRead < MIN_GAP_MS) return
        lastRead = now

        val root = rootInActiveWindow ?: return
        if (root.packageName?.toString() != pkg) return
        val bar = root.findAccessibilityNodeInfosByViewId("$pkg:id/url_bar").firstOrNull() ?: return
        // Kullanıcı yazarken adres yarımdır; sayfa açılınca bakılır.
        if (bar.isFocused) return

        if (overlay != null) {
            // Chrome'da başka sayfaya geçildiyse (ör. geri tuşu) uyarı kapanır.
            val text = bar.text?.toString()
            if (!text.isNullOrBlank() && UrlBar.hostOf(text, skipCommon = false) != overlayHost) {
                latestHost = null
                hideOverlay()
            }
            return
        }
        val host = UrlBar.hostOf(bar.text?.toString()) ?: return
        if (host == latestHost) return
        // Bastırılan adres "görüldü" sayılmaz: süre bitince aynı sayfa yeniden kontrol edilir.
        if ((allowedUntil[host] ?: 0L) > now || (quietUntil[host] ?: 0L) > now) return
        latestHost = host
        check(host, now)
    }

    private fun check(host: String, now: Long, attempt: Int = 0) {
        cache[host]?.let { (until, result) ->
            if (until > now) {
                if (result is WebGuard.Result.Flagged) show(host, result)
                return
            }
        }
        if (!asking.add(host)) return

        val context = applicationContext
        worker.execute {
            val result = WebGuard.lookup(context, host)
            main.post {
                asking.remove(host)
                // Sunucunun ilk sorgusu bazen süreyi aşar; sonuç sunucuda hazırlanır ve
                // yinelenince hemen gelir. Kullanıcı hâlâ aynı sayfadaysa birkaç kez denenir.
                if (result is WebGuard.Result.Failed && attempt < MAX_RETRIES && latestHost == host) {
                    main.postDelayed({
                        if (latestHost == host && overlay == null) {
                            check(host, SystemClock.uptimeMillis(), attempt + 1)
                        }
                    }, RETRY_MS)
                    return@post
                }
                val ttl = if (result is WebGuard.Result.Failed) FAILED_TTL_MS else TTL_MS
                cache[host] = SystemClock.uptimeMillis() + ttl to result
                // Kullanıcı bu arada başka sayfaya geçtiyse uyarılmaz.
                if (result is WebGuard.Result.Flagged && latestHost == host) show(host, result)
            }
        }
    }

    private fun show(host: String, flagged: WebGuard.Result.Flagged) {
        if (overlay != null) return
        val view = WebWarning.build(
            this,
            host,
            flagged,
            onBack = { goBack(host) },
            onContinue = { continueAnyway(host) },
        )
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS or
                // Odağı tutmaz: Ana ekran ve Geri tuşları normal çalışır, klavye karışmaz.
                // Dokunmalar yine uyarıya gider.
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.OPAQUE,
        )
        runCatching {
            getSystemService(WindowManager::class.java).addView(view, params)
            overlay = view
            overlayHost = host
        }
    }

    private fun hideOverlay() {
        val view = overlay ?: return
        overlay = null
        overlayHost = null
        // Kapanan uyarı "görüldü" sayılmaz: aynı adres yeniden açılırsa yeniden bakılır.
        latestHost = null
        runCatching { getSystemService(WindowManager::class.java).removeView(view) }
    }

    private fun goBack(host: String) {
        hideOverlay()
        // Tarayıcı geri dönene kadar aynı adres için yeniden uyarılmaz.
        quietUntil[host] = SystemClock.uptimeMillis() + QUIET_MS
        latestHost = null
        main.postDelayed({ performGlobalAction(GLOBAL_ACTION_BACK) }, 150)
    }

    private fun continueAnyway(host: String) {
        hideOverlay()
        allowedUntil[host] = SystemClock.uptimeMillis() + ALLOWED_MS
    }

    override fun onInterrupt() = hideOverlay()

    override fun onUnbind(intent: android.content.Intent?): Boolean {
        hideOverlay()
        instance = null
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        hideOverlay()
        worker.shutdownNow()
        cache.clear()
        super.onDestroy()
    }

    /** Kullanıcı uygulamadan kapatırsa Android ayarına gitmesine gerek kalmaz. */
    fun turnOff() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) disableSelf()
    }

    companion object {
        @Volatile
        var instance: WebGuardService? = null

        private val CHROME = setOf(
            "com.android.chrome", "com.chrome.beta", "com.chrome.dev", "com.chrome.canary",
        )
        private const val SYSTEM_UI = "com.android.systemui"
        private const val MIN_GAP_MS = 250L
        private const val TTL_MS = 10 * 60_000L
        private const val FAILED_TTL_MS = 30_000L
        private const val RETRY_MS = 3_000L
        private const val MAX_RETRIES = 2
        private const val ALLOWED_MS = 15 * 60_000L
        private const val QUIET_MS = 4_000L
    }
}
