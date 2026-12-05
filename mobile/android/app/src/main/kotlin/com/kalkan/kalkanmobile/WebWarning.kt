package com.kalkan.kalkanmobile

import android.content.Context
import android.view.View

/** Zararlı bir adres açılınca tarayıcının üstüne gelen tam ekran uyarı. */
object WebWarning {
    fun build(
        context: Context,
        host: String,
        flagged: WebGuard.Result.Flagged,
        onBack: () -> Unit,
        onContinue: () -> Unit,
    ): View = WarningScreen.build(
        context = context,
        chip = "YÜKSEK RİSK",
        headline = WebGuard.reason(flagged),
        subject = UrlBar.defang(host),
        points = listOf(
            WarningScreen.Point(R.drawable.ic_block, "Para, parola ya da kod girmeyin."),
            WarningScreen.Point(R.drawable.ic_info, "Emin değilseniz sayfayı kapatın."),
        ),
        primary = WarningScreen.Action("Geri dön", onBack),
        // Seçenek var ama küçük ve ikinci sırada: asıl yol geri dönmektir.
        secondary = WarningScreen.Action("Yine de devam et", onContinue),
        topSpaceDp = 56,
    )
}
