package com.kalkan.kalkanmobile

import android.app.Activity
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.SystemClock

/**
 * Şikâyet edilen numara ararken ekrana gelen büyük uyarı.
 * Aramaya karışmaz: "Kapat" yalnızca bu ekranı kapatır.
 */
class CallWarningActivity : Activity() {
    /** Ekranda gösterilen şikâyet sayısı; aynı uyarı yinelenirse ekran yeniden kurulmaz. */
    private var shown = -1

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }
        show(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        show(intent)
    }

    private fun show(intent: Intent) {
        val reports = intent.getIntExtra(EXTRA_REPORTS, 0)
        if (reports == shown) return
        shown = reports
        setContentView(
            WarningScreen.build(
                context = this,
                chip = "DİKKAT",
                headline = CallCheck.reportText(reports),
                subject = null,
                points = listOf(
                    WarningScreen.Point(R.drawable.ic_block, "Para, altın ya da kod vermeyin."),
                    WarningScreen.Point(R.drawable.ic_info, "Telefonu açmak zorunda değilsiniz."),
                ),
                primary = WarningScreen.Action("Kapat") {
                    lastClosed = SystemClock.elapsedRealtime()
                    finish()
                },
                secondary = null,
                // Üstte Android'in arama bildirimine (Reddet/Yanıtla) yer kalır.
                topSpaceDp = 208,
                compact = true,
            ),
        )
    }

    companion object {
        const val EXTRA_REPORTS = "reports"

        /** Kullanıcının uyarıyı en son kapattığı an; kapatılmışsa yeniden öne getirilmez. */
        @Volatile
        var lastClosed = 0L
    }
}
