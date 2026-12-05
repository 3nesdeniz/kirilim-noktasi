package com.kalkan.kalkanmobile

import android.content.Context
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/** Zararlı bir adres açılınca tarayıcının üstüne gelen tam ekran uyarı. */
object WebWarning {
    fun build(
        context: Context,
        host: String,
        flagged: WebGuard.Result.Flagged,
        onBack: () -> Unit,
        onContinue: () -> Unit,
    ): View {
        val red = Color.parseColor("#9E2438")
        val font = runCatching {
            Typeface.createFromAsset(
                context.assets,
                "flutter_assets/assets/fonts/AtkinsonHyperlegibleNext.ttf",
            )
        }.getOrDefault(Typeface.DEFAULT)

        fun dp(value: Int) = (value * context.resources.displayMetrics.density).toInt()

        fun text(value: String, size: Float, bold: Boolean = false) = TextView(context).apply {
            text = value
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, size)
            typeface = Typeface.create(font, if (bold) Typeface.BOLD else Typeface.NORMAL)
            gravity = Gravity.CENTER
            setPadding(0, dp(16), 0, 0)
        }

        val column = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(dp(28), dp(48), dp(28), dp(48))
            addView(
                ImageView(context).apply {
                    setImageResource(android.R.drawable.stat_sys_warning)
                    imageTintList = ColorStateList.valueOf(Color.WHITE)
                    importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
                },
                dp(96),
                dp(96),
            )
            addView(text("Yüksek risk", 40f, bold = true))
            addView(text(UrlBar.defang(host), 24f, bold = true))
            addView(text(WebGuard.reason(flagged), 24f))
            addView(text("Para, parola ya da kod girmeyin.", 22f))
            addView(
                Button(context).apply {
                    text = "Geri dön"
                    isAllCaps = false
                    setTextColor(red)
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 24f)
                    typeface = Typeface.create(font, Typeface.BOLD)
                    background = GradientDrawable().apply {
                        setColor(Color.WHITE)
                        cornerRadius = dp(16).toFloat()
                    }
                    minHeight = dp(72)
                    setOnClickListener { onBack() }
                },
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                ).apply { topMargin = dp(32) },
            )
            // Seçenek var ama küçük ve ikinci sırada: asıl yol geri dönmektir.
            addView(
                text("Yine de devam et", 18f).apply {
                    paintFlags = paintFlags or Paint.UNDERLINE_TEXT_FLAG
                    minHeight = dp(56)
                    setPadding(dp(16), dp(16), dp(16), dp(16))
                    isClickable = true
                    setOnClickListener { onContinue() }
                },
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                ).apply { topMargin = dp(16) },
            )
        }

        return ScrollView(context).apply {
            isFillViewport = true
            overScrollMode = View.OVER_SCROLL_NEVER
            setBackgroundColor(red)
            addView(column)
        }
    }
}
