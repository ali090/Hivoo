package com.me.hivvo

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.CornerPathEffect
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.view.MotionEvent
import android.view.View
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin

/** Small vector icons drawn with Canvas, so the player looks the same on every phone (no emoji). */
class IconView(context: Context, kind: Kind) : View(context) {
    enum class Kind { PLAY, PAUSE, BACK10, FWD10, VOLUME, MUTED, FIT, FILL, CLOSE, ROTATE, PIP }

    var kind: Kind = kind
        set(value) {
            field = value
            invalidate()
        }

    private val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        style = Paint.Style.FILL
    }
    private val line = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
    }
    private val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        textAlign = Paint.Align.CENTER
        isFakeBoldText = true
    }
    private val path = Path()

    override fun onDraw(c: Canvas) {
        val s = min(width, height).toFloat()
        val cx = width / 2f
        val cy = height / 2f
        line.strokeWidth = s * 0.075f
        fill.pathEffect = null
        when (kind) {
            Kind.PLAY -> {
                fill.pathEffect = CornerPathEffect(s * 0.05f)
                path.reset()
                path.moveTo(cx - s * 0.14f, cy - s * 0.23f)
                path.lineTo(cx - s * 0.14f, cy + s * 0.23f)
                path.lineTo(cx + s * 0.25f, cy)
                path.close()
                c.drawPath(path, fill)
            }
            Kind.PAUSE -> {
                c.drawRoundRect(RectF(cx - s * 0.18f, cy - s * 0.22f, cx - s * 0.05f, cy + s * 0.22f), s * 0.03f, s * 0.03f, fill)
                c.drawRoundRect(RectF(cx + s * 0.05f, cy - s * 0.22f, cx + s * 0.18f, cy + s * 0.22f), s * 0.03f, s * 0.03f, fill)
            }
            Kind.BACK10, Kind.FWD10 -> {
                val dir = if (kind == Kind.BACK10) -1f else 1f
                line.strokeWidth = s * 0.065f
                for (i in 0..1) {
                    val x = cx + dir * (i * 0.13f - 0.06f) * s
                    path.reset()
                    path.moveTo(x - dir * 0.06f * s, cy - s * 0.27f)
                    path.lineTo(x + dir * 0.05f * s, cy - s * 0.15f)
                    path.lineTo(x - dir * 0.06f * s, cy - s * 0.03f)
                    c.drawPath(path, line)
                }
                text.textSize = s * 0.30f
                c.drawText("10", cx, cy + s * 0.30f, text)
            }
            Kind.VOLUME, Kind.MUTED -> {
                path.reset()
                path.moveTo(cx - s * 0.26f, cy - s * 0.08f)
                path.lineTo(cx - s * 0.16f, cy - s * 0.08f)
                path.lineTo(cx - s * 0.04f, cy - s * 0.2f)
                path.lineTo(cx - s * 0.04f, cy + s * 0.2f)
                path.lineTo(cx - s * 0.16f, cy + s * 0.08f)
                path.lineTo(cx - s * 0.26f, cy + s * 0.08f)
                path.close()
                c.drawPath(path, fill)
                if (kind == Kind.VOLUME) {
                    for (r in listOf(0.13f, 0.24f)) {
                        c.drawArc(RectF(cx - s * 0.04f - s * r, cy - s * r, cx - s * 0.04f + s * r, cy + s * r), -48f, 96f, false, line)
                    }
                } else {
                    c.drawLine(cx + s * 0.06f, cy - s * 0.1f, cx + s * 0.26f, cy + s * 0.1f, line)
                    c.drawLine(cx + s * 0.26f, cy - s * 0.1f, cx + s * 0.06f, cy + s * 0.1f, line)
                }
            }
            Kind.FIT -> c.drawRoundRect(RectF(cx - s * 0.27f, cy - s * 0.18f, cx + s * 0.27f, cy + s * 0.18f), s * 0.05f, s * 0.05f, line)
            Kind.FILL -> c.drawRoundRect(RectF(cx - s * 0.29f, cy - s * 0.21f, cx + s * 0.29f, cy + s * 0.21f), s * 0.05f, s * 0.05f, fill)
            Kind.CLOSE -> {
                c.drawLine(cx - s * 0.17f, cy - s * 0.17f, cx + s * 0.17f, cy + s * 0.17f, line)
                c.drawLine(cx + s * 0.17f, cy - s * 0.17f, cx - s * 0.17f, cy + s * 0.17f, line)
            }
            Kind.ROTATE -> {
                val r = s * 0.2f
                c.drawArc(RectF(cx - r, cy - r, cx + r, cy + r), 40f, 280f, false, line)
                // Arrow head at the end of the arc (clockwise travel).
                val a = Math.toRadians(320.0)
                val px = cx + r * cos(a).toFloat()
                val py = cy + r * sin(a).toFloat()
                val tx = -sin(a).toFloat()
                val ty = cos(a).toFloat()
                val nx = -ty
                val ny = tx
                path.reset()
                path.moveTo(px + tx * s * 0.1f, py + ty * s * 0.1f)
                path.lineTo(px + nx * s * 0.08f, py + ny * s * 0.08f)
                path.lineTo(px - nx * s * 0.08f, py - ny * s * 0.08f)
                path.close()
                c.drawPath(path, fill)
            }
            Kind.PIP -> {
                c.drawRoundRect(RectF(cx - s * 0.26f, cy - s * 0.19f, cx + s * 0.26f, cy + s * 0.19f), s * 0.05f, s * 0.05f, line)
                c.drawRoundRect(RectF(cx + s * 0.02f, cy + s * 0.0f, cx + s * 0.2f, cy + s * 0.13f), s * 0.03f, s * 0.03f, fill)
            }
        }
    }
}

/** Thin seek bar with a buffered section and a thumb that grows while dragging. */
class ScrubBar(context: Context) : View(context) {
    var duration = 0L
        set(value) {
            field = value
            invalidate()
        }
    /** The host only updates this while not dragging (see [dragging]). */
    var position = 0L
        set(value) {
            field = value
            invalidate()
        }
    var buffered = 0L
        set(value) {
            field = value
            invalidate()
        }

    var onScrubStart: (() -> Unit)? = null
    var onScrub: ((Long) -> Unit)? = null
    var onScrubEnd: ((Long) -> Unit)? = null

    var dragging = false
        private set

    private val accent = Color.parseColor("#19D3C5")
    private val track = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(70, 255, 255, 255)
        strokeCap = Paint.Cap.ROUND
    }
    private val bufferPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(110, 255, 255, 255)
        strokeCap = Paint.Cap.ROUND
    }
    private val played = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = accent
        strokeCap = Paint.Cap.ROUND
    }
    private val thumb = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE }

    private fun dp(v: Float) = v * resources.displayMetrics.density

    private fun fraction(value: Long) = if (duration <= 0) 0f else (value.toFloat() / duration).coerceIn(0f, 1f)

    override fun onDraw(c: Canvas) {
        val pad = dp(10f)
        val x0 = pad
        val x1 = width - pad
        val y = height / 2f
        val thick = dp(4f)
        track.strokeWidth = thick
        bufferPaint.strokeWidth = thick
        played.strokeWidth = thick
        c.drawLine(x0, y, x1, y, track)
        c.drawLine(x0, y, x0 + (x1 - x0) * fraction(buffered), y, bufferPaint)
        val px = x0 + (x1 - x0) * fraction(position)
        c.drawLine(x0, y, px, y, played)
        c.drawCircle(px, y, if (dragging) dp(9f) else dp(6f), thumb)
    }

    override fun onTouchEvent(e: MotionEvent): Boolean {
        if (duration <= 0) return false
        val pad = dp(10f)
        val f = ((e.x - pad) / (width - 2 * pad)).coerceIn(0f, 1f)
        val target = (f * duration).toLong()
        when (e.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                parent?.requestDisallowInterceptTouchEvent(true)
                dragging = true
                position = target
                onScrubStart?.invoke()
                onScrub?.invoke(target)
            }
            MotionEvent.ACTION_MOVE -> {
                position = target
                onScrub?.invoke(target)
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                dragging = false
                position = target
                onScrubEnd?.invoke(target)
            }
        }
        invalidate()
        return true
    }
}
