package com.kalkan.kalkanmobile

import android.annotation.TargetApi
import android.os.Build
import android.telecom.Call
import android.telecom.CallScreeningService
import kotlin.concurrent.thread

/**
 * Android gelen aramada bu servisi kendisi uyandırır; uygulama arka planda
 * sürekli çalışmaz. Rehberdeki numaralar için sistem servisi çağırmaz.
 */
@TargetApi(Build.VERSION_CODES.Q)
class CallCheckService : CallScreeningService() {
    override fun onScreenCall(details: Call.Details) {
        // Aramaya karışılmaz: engellenmez, susturulmaz, kaydedilmez.
        // Hemen yanıt verilir ki telefon gecikmeden çalsın.
        respondToCall(details, CallResponse.Builder().build())

        if (details.callDirection != Call.Details.DIRECTION_INCOMING) return
        if (!CallCheck.isEnabled(this)) return
        val number = details.handle?.schemeSpecificPart?.let(CallCheck::normalize) ?: return
        val context = applicationContext
        thread {
            CallCheck.reportsFor(context, number)?.let { CallCheck.alert(context, it) }
        }
    }
}
