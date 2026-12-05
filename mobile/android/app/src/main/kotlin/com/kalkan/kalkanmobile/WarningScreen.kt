package com.kalkan.kalkanmobile

import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Space
import android.widget.TextView

/**
 * Arama ve web uyarılarının ortak kırmızı tam ekran görünümü. Büyük yazı,
 * yüksek karşıtlık: yaşlı kullanıcı bir bakışta ne yapacağını anlasın.
 * Seviye rengi (kırmızı) yalnızca yüksek risk için kullanılır.
 */
object WarningScreen {
    class Point(val icon: Int, val text: String)

    class Action(val label: String, val onClick: () -> Unit)

    private val RED_TOP = Color.parseColor("#B02D45")
    private val RED_BOTTOM = Color.parseColor("#6E1727")
    private val RED_TEXT = Color.parseColor("#9E2438")

    /**
     * [chip]: üstteki küçük etiket, [headline]: ana cümle, [subject]: varsa
     * vurgulanan adres. [topSpaceDp]: üstte sistemin arama bildirimine bırakılan yer.
     * [compact]: küçük simge; üstte yer ayrılan ekranda her şey bir bakışta sığsın.
     */
    fun build(
        context: Context,
        chip: String,
        headline: String,
        subject: String?,
        points: List<Point>,
        primary: Action,
        secondary: Action?,
        topSpaceDp: Int,
        compact: Boolean = false,
    ): View {
        val haloDp = if (compact) 96 else 152
        val font = runCatching {
            Typeface.createFromAsset(
                context.assets,
                "flutter_assets/assets/fonts/AtkinsonHyperlegibleNext.ttf",
            )
        }.getOrDefault(Typeface.DEFAULT)

        fun dp(value: Int) = (value * context.resources.displayMetrics.density).toInt()

        fun white(alpha: Float) = Color.argb((alpha * 255).toInt(), 255, 255, 255)

        fun text(value: String, size: Float, bold: Boolean = false, alpha: Float = 1f) =
            TextView(context).apply {
                text = value
                setTextColor(white(alpha))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, size)
                typeface = Typeface.create(font, if (bold) Typeface.BOLD else Typeface.NORMAL)
            }

        fun fill(color: Int, radius: Float? = null, oval: Boolean = false) = GradientDrawable().apply {
            if (oval) shape = GradientDrawable.OVAL
            if (radius != null) cornerRadius = radius
            setColor(color)
        }

        fun match(top: Int = 0) = LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.WRAP_CONTENT,
        ).apply { topMargin = dp(top) }

        // Simge ve nabız atan hale: dikkat çeker, abartmaz.
        val halo = FrameLayout(context).apply {
            val outer = View(context).apply { background = fill(white(0.10f), oval = true) }
            val inner = View(context).apply { background = fill(white(0.16f), oval = true) }
            addView(outer, FrameLayout.LayoutParams(dp(haloDp), dp(haloDp), Gravity.CENTER))
            addView(inner, FrameLayout.LayoutParams(dp(haloDp * 3 / 4), dp(haloDp * 3 / 4), Gravity.CENTER))
            addView(
                ImageView(context).apply {
                    setImageResource(R.drawable.ic_warning)
                    importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
                },
                FrameLayout.LayoutParams(dp(haloDp * 2 / 5), dp(haloDp * 2 / 5), Gravity.CENTER),
            )
            pulse(outer)
        }

        val card = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            background = fill(white(0.14f), dp(24).toFloat())
            setPadding(dp(20), dp(18), dp(20), dp(18))
            points.forEachIndexed { index, point ->
                addView(
                    LinearLayout(context).apply {
                        orientation = LinearLayout.HORIZONTAL
                        gravity = Gravity.CENTER_VERTICAL
                        addView(
                            ImageView(context).apply {
                                setImageResource(point.icon)
                                importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
                            },
                            dp(28),
                            dp(28),
                        )
                        addView(
                            text(point.text, 20f),
                            LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
                                .apply { marginStart = dp(14) },
                        )
                    },
                    match(if (index == 0) 0 else 14),
                )
            }
        }

        val column = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(24), dp(topSpaceDp), dp(24), dp(28))

            addView(halo, LinearLayout.LayoutParams(dp(haloDp), dp(haloDp)))
            addView(
                text(chip, 15f, bold = true).apply {
                    letterSpacing = 0.12f
                    gravity = Gravity.CENTER
                    background = fill(white(0.18f), dp(100).toFloat())
                    setPadding(dp(18), dp(8), dp(18), dp(8))
                },
                LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.WRAP_CONTENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT,
                ).apply { topMargin = dp(16) },
            )
            addView(
                text(headline, 30f, bold = true).apply {
                    gravity = Gravity.CENTER
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) isAccessibilityHeading = true
                },
                match(16),
            )
            if (subject != null) {
                addView(
                    text(subject, 22f, bold = true).apply {
                        gravity = Gravity.CENTER
                        background = fill(Color.argb(46, 0, 0, 0), dp(14).toFloat())
                        setPadding(dp(16), dp(10), dp(16), dp(10))
                    },
                    LinearLayout.LayoutParams(
                        ViewGroup.LayoutParams.WRAP_CONTENT,
                        ViewGroup.LayoutParams.WRAP_CONTENT,
                    ).apply { topMargin = dp(14) },
                )
            }
            addView(card, match(26))
            // Düğmeler ekranın altında durur; kısa ekranda altına kayar.
            addView(Space(context), LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
            addView(
                Button(context).apply {
                    text = primary.label
                    isAllCaps = false
                    stateListAnimator = null
                    elevation = dp(4).toFloat()
                    setTextColor(RED_TEXT)
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 24f)
                    typeface = Typeface.create(font, Typeface.BOLD)
                    background = fill(Color.WHITE, dp(20).toFloat())
                    minHeight = dp(72)
                    setOnClickListener { primary.onClick() }
                },
                match(28),
            )
            if (secondary != null) {
                addView(
                    text(secondary.label, 18f).apply {
                        gravity = Gravity.CENTER
                        paintFlags = paintFlags or Paint.UNDERLINE_TEXT_FLAG
                        minHeight = dp(56)
                        setPadding(dp(16), dp(16), dp(16), dp(16))
                        isClickable = true
                        setOnClickListener { secondary.onClick() }
                    },
                    LinearLayout.LayoutParams(
                        ViewGroup.LayoutParams.WRAP_CONTENT,
                        ViewGroup.LayoutParams.WRAP_CONTENT,
                    ).apply { topMargin = dp(8) },
                )
            }
            // Marka satırı: işaret ve ad.
            addView(
                LinearLayout(context).apply {
                    orientation = LinearLayout.HORIZONTAL
                    gravity = Gravity.CENTER
                    addView(
                        ImageView(context).apply {
                            setImageResource(R.drawable.ic_trusend_mark)
                            alpha = 0.7f
                            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
                        },
                        dp(18),
                        dp(18),
                    )
                    addView(
                        text("TruSend", 14f, alpha = 0.7f).apply { setPadding(dp(8), 0, 0, 0) },
                    )
                },
                match(secondary?.let { 4 } ?: 18),
            )
        }

        return ScrollView(context).apply {
            isFillViewport = true
            overScrollMode = View.OVER_SCROLL_NEVER
            background = GradientDrawable(
                GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(RED_TOP, RED_BOTTOM),
            )
            addView(column)
        }
    }

    /** Hale yavaşça büyüyüp küçülür. Animasyonları kapatan kullanıcıda durur. */
    private fun pulse(view: View) {
        val animator = ValueAnimator.ofFloat(1f, 1.12f).apply {
            duration = 1400
            repeatMode = ValueAnimator.REVERSE
            repeatCount = ValueAnimator.INFINITE
            addUpdateListener {
                val scale = it.animatedValue as Float
                view.scaleX = scale
                view.scaleY = scale
            }
        }
        view.addOnAttachStateChangeListener(object : View.OnAttachStateChangeListener {
            override fun onViewAttachedToWindow(v: View) {
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || ValueAnimator.areAnimatorsEnabled()) {
                    animator.start()
                }
            }

            override fun onViewDetachedFromWindow(v: View) = animator.cancel()
        })
    }
}
