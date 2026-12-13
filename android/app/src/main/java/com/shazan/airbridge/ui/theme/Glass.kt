package com.shazan.airbridge.ui.theme

import android.graphics.RenderEffect
import android.graphics.RuntimeShader
import android.graphics.Shader
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asComposeRenderEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.unit.dp

/** What lies behind the glass: the page puts itself in with [behindGlass], and [glass] looks through at it. */
@Stable
class GlassPage internal constructor(internal val layer: GraphicsLayer) { internal var at by mutableStateOf(Offset.Zero) }

@Composable
fun rememberGlassPage(): GlassPage { val l = rememberGraphicsLayer(); return remember(l) { GlassPage(l) } }

fun Modifier.behindGlass(page: GlassPage, ground: Color): Modifier = onGloballyPositioned { page.at = it.positionInRoot() }.drawWithContent {
    page.layer.record { drawRect(ground); this@drawWithContent.drawContent() }
    drawLayer(page.layer)
}

/**
 * A capsule of glass floating over [page]: what is behind it is softly blurred and bends towards the rim, and light catches the
 * upper edge. Android 13 and newer bend it, 12 only blurs, older ones get a plain dark capsule. Draws nothing decorative on top of
 * what is inside, so text keeps its contrast.
 */
@Composable
fun Modifier.glass(page: GlassPage): Modifier {
    var at by remember { mutableStateOf(Offset.Zero) }
    val lens = rememberGraphicsLayer()
    return onGloballyPositioned { at = it.positionInRoot() }.clip(CircleShape).drawWithCache {
        val r = size.height / 2
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) lens.renderEffect = Lens.effect(size.width, size.height, density).asComposeRenderEffect()
        else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S)
            lens.renderEffect = RenderEffect.createBlurEffect(14 * density, 14 * density, Shader.TileMode.CLAMP).asComposeRenderEffect()
        val edge = Brush.verticalGradient(0f to Color.White.copy(alpha = 0.42f), 0.35f to Color.White.copy(alpha = 0.10f), 0.7f to Color.White.copy(alpha = 0.06f), 1f to Color.White.copy(alpha = 0.22f))
        onDrawBehind {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                lens.record { translate(page.at.x - at.x, page.at.y - at.y) { drawLayer(page.layer) } }
                drawLayer(lens)
                drawRect(Color(Palette.SURFACE).copy(alpha = 0.52f))
            } else drawRect(Color(Palette.SURFACE).copy(alpha = 0.96f))
            val w = 1.dp.toPx()
            drawRoundRect(edge, Offset(w / 2, w / 2), androidx.compose.ui.geometry.Size(size.width - w, size.height - w), CornerRadius(r), style = Stroke(w))
        }
    }
}

@RequiresApi(Build.VERSION_CODES.TIRAMISU)
private object Lens {
    /** The rim works like the edge of a thick lens: the nearer to it, the further in lies what it shows. */
    private const val CODE = """
        uniform shader page;
        uniform float2 size;
        uniform float rim;
        uniform float bend;
        float edge(float2 p, float r) {
            float2 q = abs(p - size * 0.5) - (size * 0.5 - r);
            return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
        }
        half4 main(float2 p) {
            float r = size.y * 0.5;
            float d = edge(p, r);
            float t = clamp(1.0 + d / rim, 0.0, 1.0);
            float2 n = float2(edge(p + float2(1, 0), r) - edge(p - float2(1, 0), r), edge(p + float2(0, 1), r) - edge(p - float2(0, 1), r));
            n = n / max(length(n), 0.001);
            float k = (1.0 - sqrt(max(1.0 - t * t, 0.0))) * bend;
            half4 c = page.eval(p - n * k);
            half red = page.eval(p - n * k * 1.12).r;
            half blue = page.eval(p - n * k * 0.88).b;
            half3 col = half3(red, c.g, blue);
            half grey = dot(col, half3(0.299, 0.587, 0.114));
            col = mix(half3(grey), col, 1.35);
            float light = pow(t, 3.0) * max(dot(n, normalize(float2(-0.35, -1.0))), 0.0) * 0.22;
            return half4(clamp(col + half3(light), 0.0, 1.0), 1.0);
        }
    """

    fun effect(w: Float, h: Float, density: Float): RenderEffect {
        val s = RuntimeShader(CODE)
        s.setFloatUniform("size", w, h)
        s.setFloatUniform("rim", h * 0.42f)
        s.setFloatUniform("bend", h * 0.55f)
        val blur = RenderEffect.createBlurEffect(5 * density, 5 * density, Shader.TileMode.CLAMP)
        return RenderEffect.createChainEffect(RenderEffect.createRuntimeShaderEffect(s, "page"), blur)
    }
}
