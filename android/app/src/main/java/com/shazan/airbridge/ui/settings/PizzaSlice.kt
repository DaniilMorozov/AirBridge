package com.shazan.airbridge.ui.settings

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.size
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * The slice beside "Buy me a pizza": white line art like the rest of the app, on a loose spring. It jiggles once the
 * first time it is fully on screen, and again whenever it is tapped. It swings from its tip and squashes as it does, so
 * it reads as soft dough rather than a stiff icon. It also feels the scrolling: speeding up or slowing down the list
 * kicks it like a real thing on a moving page (a steady scroll barely moves it). With animations switched off in
 * Android, springs finish at once.
 */
@Composable
internal fun PizzaSlice() {
    val swing = remember { Animatable(0f) }
    val squash = remember { Animatable(1f) }
    val scope = rememberCoroutineScope()
    var seen by remember { mutableStateOf(false) }
    val view = LocalView.current
    val ink = MaterialTheme.colorScheme.onSurface

    val swingSpring = spring<Float>(dampingRatio = 0.2f, stiffness = 240f)
    val squashSpring = spring<Float>(dampingRatio = 0.28f, stiffness = 420f)
    remember { swing.updateBounds(-28f, 28f); squash.updateBounds(0.7f, 1.3f) }

    fun jiggle() {
        scope.launch { swing.snapTo(-18f); swing.animateTo(0f, swingSpring) }
        scope.launch { squash.snapTo(0.8f); squash.animateTo(1f, squashSpring) }
    }

    // The scroll as the slice feels it: its speed on screen, and a push whenever that speed changes.
    var lastY by remember { mutableStateOf(Float.NaN) }
    var lastT by remember { mutableStateOf(0L) }
    var lastV by remember { mutableStateOf(0f) }
    var settle by remember { mutableStateOf<Job?>(null) }
    fun push(dv: Float) { // dv: change in speed, px/s
        if (kotlin.math.abs(dv) < 60f) return
        scope.launch { swing.animateTo(0f, swingSpring, initialVelocity = swing.velocity + dv * 0.06f) }
        scope.launch { squash.animateTo(1f, squashSpring, initialVelocity = squash.velocity - dv * 0.0008f) }
    }
    fun onMoved(y: Float) {
        val now = System.nanoTime()
        if (!lastY.isNaN()) {
            val dt = (now - lastT) / 1e9f
            val prev = if (dt > 0.06f) 0f else lastV // a long gap means it had stopped
            val v = if (dt > 0f) (y - lastY) / dt.coerceAtLeast(0.004f) else 0f
            push(v - prev)
            lastV = v
        }
        lastY = y; lastT = now
        // No new position soon after means the page stopped: that stop is a push too.
        settle?.cancel()
        settle = scope.launch { delay(50); push(-lastV); lastV = 0f }
    }

    Canvas(
        Modifier
            .size(40.dp)
            .onGloballyPositioned { c ->
                val b = c.boundsInWindow()
                if (b.height <= 0f) { lastY = Float.NaN; return@onGloballyPositioned } // off screen: nothing to feel
                onMoved(c.positionInWindow().y)
                // The first time the whole slice is in view, one jiggle people actually see.
                if (!seen && b.height >= c.size.height * 0.95f && b.top >= 0f && b.bottom <= view.height) { seen = true; jiggle() }
            }
            .graphicsLayer {
                rotationZ = swing.value
                scaleY = squash.value
                scaleX = 2f - squash.value // wider as it squashes, so it keeps its size like dough would
                transformOrigin = TransformOrigin(0.5f, 0.94f) // hangs from its tip
            }
            .pointerInput(Unit) { detectTapGestures { jiggle() } },
    ) {
        val w = size.width
        val h = size.height
        val line = 1.8.dp.toPx()
        // the slice, tip down
        val body = Path().apply {
            moveTo(w * 0.13f, h * 0.27f)
            quadraticTo(w * 0.5f, h * 0.13f, w * 0.87f, h * 0.27f)
            lineTo(w * 0.5f, h * 0.94f)
            close()
        }
        drawPath(body, ink, style = Stroke(line, join = StrokeJoin.Round))
        // the crust along the top
        val crust = Path().apply { moveTo(w * 0.07f, h * 0.21f); quadraticTo(w * 0.5f, h * 0.01f, w * 0.93f, h * 0.21f) }
        drawPath(crust, ink, style = Stroke(line * 2.3f, cap = StrokeCap.Round))
        // pepperoni
        drawCircle(ink, w * 0.075f, Offset(w * 0.37f, h * 0.38f), style = Stroke(line))
        drawCircle(ink, w * 0.07f, Offset(w * 0.61f, h * 0.43f), style = Stroke(line))
        drawCircle(ink, w * 0.06f, Offset(w * 0.49f, h * 0.64f), style = Stroke(line))
    }
}
