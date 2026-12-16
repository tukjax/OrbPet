package com.orbpet.android.overlay

import android.content.Context
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.util.TypedValue
import android.view.Gravity
import android.widget.FrameLayout
import android.widget.TextView

class BubbleOverlayView(context: Context) : FrameLayout(context) {
    private val textView: TextView

    init {
        val density = resources.displayMetrics.density
        val padH = (12 * density).toInt()
        val padV = (8 * density).toInt()

        val bg = GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = 14 * density
            setColor(Color.argb(230, 22, 29, 46))
            setStroke((1 * density).toInt().coerceAtLeast(1), Color.argb(120, 128, 212, 255))
        }

        textView = TextView(context).apply {
            setTextColor(Color.rgb(242, 246, 255))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            maxWidth = (220 * density).toInt()
            setPadding(padH, padV, padH, padV)
            gravity = Gravity.START or Gravity.CENTER_VERTICAL
            background = bg
            elevation = 6 * density
        }

        addView(
            textView,
            LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT)
        )
    }

    fun setBubbleText(text: String) {
        if (textView.text != text) {
            textView.text = text
        }
    }
}
