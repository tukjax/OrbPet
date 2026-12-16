package com.orbpet.android.overlay

import android.content.Context
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.util.TypedValue
import android.view.Gravity
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

class ReminderCardView(
    context: Context,
    private val onComplete: () -> Unit,
    private val onSnooze: () -> Unit,
    private val onSkipToday: () -> Unit
) : LinearLayout(context) {

    private val titleView: TextView
    private val bodyView: TextView
    private val countView: TextView

    init {
        val density = resources.displayMetrics.density
        orientation = VERTICAL
        val pad = (16 * density).toInt()
        setPadding(pad, pad, pad, pad)
        elevation = 12 * density

        background = GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = 18 * density
            setColor(Color.argb(242, 20, 27, 44))
            setStroke((1.2f * density).toInt().coerceAtLeast(1), Color.argb(150, 110, 205, 255))
        }

        titleView = TextView(context).apply {
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
            paint.isFakeBoldText = true
        }
        addView(titleView)

        bodyView = TextView(context).apply {
            setTextColor(Color.rgb(210, 224, 248))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13.5f)
            setPadding(0, (6 * density).toInt(), 0, (4 * density).toInt())
        }
        addView(bodyView)

        countView = TextView(context).apply {
            setTextColor(Color.rgb(138, 208, 255))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            setPadding(0, 0, 0, (12 * density).toInt())
        }
        addView(countView)

        val btnRow = LinearLayout(context).apply {
            orientation = HORIZONTAL
            gravity = Gravity.END
        }

        val btnComplete = makeActionButton("已完成", Color.rgb(46, 144, 250), Color.WHITE) {
            onComplete()
        }
        val btnSnooze = makeActionButton("稍后10分钟", Color.rgb(42, 54, 82), Color.rgb(225, 234, 255)) {
            onSnooze()
        }
        val btnSkip = makeActionButton("今日跳过", Color.rgb(34, 42, 64), Color.rgb(175, 190, 218)) {
            onSkipToday()
        }

        val marginEnd = (8 * density).toInt()
        btnRow.addView(btnSkip, LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT).apply {
            setMarginEnd(marginEnd)
        })
        btnRow.addView(btnSnooze, LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT).apply {
            setMarginEnd(marginEnd)
        })
        btnRow.addView(btnComplete, LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT))

        addView(btnRow, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT))
    }

    private fun makeActionButton(
        label: String,
        bgColor: Int,
        fgColor: Int,
        onClick: () -> Unit
    ): Button {
        val density = resources.displayMetrics.density
        return Button(context).apply {
            text = label
            isAllCaps = false
            setTextColor(fgColor)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
            minHeight = 0
            minimumHeight = 0
            minWidth = 0
            minimumWidth = 0
            val hp = (12 * density).toInt()
            val vp = (7 * density).toInt()
            setPadding(hp, vp, hp, vp)
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = 10 * density
                setColor(bgColor)
            }
            setOnClickListener { onClick() }
        }
    }

    fun bind(title: String, body: String, countSummary: String) {
        titleView.text = title
        bodyView.text = body
        countView.text = countSummary
    }
}
