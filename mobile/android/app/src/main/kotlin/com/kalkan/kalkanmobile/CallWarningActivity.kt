package com.kalkan.kalkanmobile

import android.app.Activity
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/**
 * Şikâyet edilen numara ararken ekrana gelen büyük uyarı.
 * Aramaya karışmaz: "Kapat" yalnızca bu ekranı kapatır.
 */
class CallWarningActivity : Activity() {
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
        val red = Color.parseColor("#9E2438")
        // Uygulamanın yazı tipi; bulunamazsa sistemin yazı tipi kullanılır.
        val font = runCatching {
            Typeface.createFromAsset(
                assets,
                "flutter_assets/assets/fonts/AtkinsonHyperlegibleNext.ttf",
            )
        }.getOrDefault(Typeface.DEFAULT)

        fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()

        fun text(value: String, size: Float, bold: Boolean = false) = TextView(this).apply {
            text = value
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, size)
            typeface = Typeface.create(font, if (bold) Typeface.BOLD else Typeface.NORMAL)
            gravity = Gravity.CENTER
            setPadding(0, dp(16), 0, 0)
        }

        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL or Gravity.BOTTOM
            // Üstte Android'in arama penceresine yer kalır.
            setPadding(dp(28), dp(200), dp(28), dp(48))
            addView(
                ImageView(context).apply {
                    setImageResource(android.R.drawable.stat_sys_warning)
                    imageTintList = ColorStateList.valueOf(Color.WHITE)
                    importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
                },
                dp(112),
                dp(112),
            )
            addView(text("DİKKAT", 44f, bold = true))
            addView(text(CallCheck.reportText(intent.getIntExtra(EXTRA_REPORTS, 0)), 26f, bold = true))
            addView(text("Para, altın ya da kod vermeyin.", 24f))
            addView(text("Telefonu açmak zorunda değilsiniz.", 22f))
            addView(
                Button(context).apply {
                    text = "Kapat"
                    isAllCaps = false
                    setTextColor(red)
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 24f)
                    typeface = Typeface.create(font, Typeface.BOLD)
                    background = GradientDrawable().apply {
                        setColor(Color.WHITE)
                        cornerRadius = dp(16).toFloat()
                    }
                    minHeight = dp(72)
                    setOnClickListener {
                        lastClosed = SystemClock.elapsedRealtime()
                        finish()
                    }
                },
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                ).apply { topMargin = dp(32) },
            )
        }
        setContentView(
            ScrollView(this).apply {
                isFillViewport = true
                overScrollMode = View.OVER_SCROLL_NEVER
                setBackgroundColor(red)
                addView(column)
            },
        )
    }

    companion object {
        const val EXTRA_REPORTS = "reports"

        /** Kullanıcının uyarıyı en son kapattığı an; kapatılmışsa yeniden öne getirilmez. */
        @Volatile
        var lastClosed = 0L
    }
}
