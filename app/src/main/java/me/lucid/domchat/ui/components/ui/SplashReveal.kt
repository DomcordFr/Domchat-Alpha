package me.lucid.domchat.ui.components.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import me.lucid.domchat.R
import me.lucid.domchat.ui.motion.LocalMotionPolicy
import me.lucid.domchat.ui.theme.LiquidGlassTokens

/**
 * Pure-black AMOLED Specular Glass Ignition splash reveal:
 * - Emblem settles into a crisp dark-glass aperture with spring physics
 * - A thin diagonal white specular beam sweeps across the glass rim
 * - A subtle radial halo ring expands outward while the DOMCHAT wordmark glides up
 * - Dissolves forward smoothly into the already-hydrated wallpaper and Liquid Glass chat UI
 *   (no jarring fake chat skeletons).
 */
@Composable
fun SplashRevealOverlay() {
    val motionPolicy = LocalMotionPolicy.current
    var visible by remember { mutableStateOf(true) }

    val overlayAlpha = remember { Animatable(1f) }
    val logoAlpha = remember { Animatable(0f) }
    val logoScale = remember { Animatable(0.88f) }
    val logoDriftY = remember { Animatable(0f) }
    val ringScale = remember { Animatable(0.76f) }
    val ringAlpha = remember { Animatable(0f) }
    val sheenProgress = remember { Animatable(-0.6f) }
    val wordmarkAlpha = remember { Animatable(0f) }
    val wordmarkOffsetY = remember { Animatable(14f) }

    LaunchedEffect(Unit) {
        if (motionPolicy.reduceMotion || SplashShown.once) {
            visible = false
            return@LaunchedEffect
        }
        SplashShown.once = true

        // Phase 1: Emblem spring settle + diagonal specular sweep + radial halo bloom
        launch {
            logoAlpha.animateTo(
                1f,
                animationSpec = tween(durationMillis = motionPolicy.duration(200), easing = FastOutSlowInEasing)
            )
        }
        launch {
            logoScale.animateTo(
                1f,
                animationSpec = spring(dampingRatio = 0.72f, stiffness = motionPolicy.pressStiffness(440f))
            )
        }
        launch {
            delay(motionPolicy.duration(70).toLong())
            sheenProgress.animateTo(
                1.8f,
                animationSpec = tween(durationMillis = motionPolicy.duration(440), easing = FastOutSlowInEasing)
            )
        }
        launch {
            delay(motionPolicy.duration(60).toLong())
            ringAlpha.animateTo(0.45f, tween(motionPolicy.duration(180)))
            ringAlpha.animateTo(0f, tween(motionPolicy.duration(360), easing = FastOutSlowInEasing))
        }
        launch {
            delay(motionPolicy.duration(60).toLong())
            ringScale.animateTo(
                1.55f,
                animationSpec = tween(durationMillis = motionPolicy.duration(520), easing = FastOutSlowInEasing)
            )
        }
        launch {
            delay(motionPolicy.duration(140).toLong())
            launch { wordmarkAlpha.animateTo(0.78f, tween(motionPolicy.duration(220))) }
            wordmarkOffsetY.animateTo(
                0f,
                animationSpec = spring(dampingRatio = 0.82f, stiffness = 360f)
            )
        }

        // Brief crisp hold while app state & wallpaper settle behind the veil
        delay(motionPolicy.duration(500).toLong())

        // Phase 2: Depth release directly into the real UI
        launch {
            logoScale.animateTo(
                1.055f,
                animationSpec = tween(durationMillis = motionPolicy.duration(300), easing = FastOutSlowInEasing)
            )
        }
        launch {
            logoDriftY.animateTo(
                -18f,
                animationSpec = tween(durationMillis = motionPolicy.duration(300), easing = FastOutSlowInEasing)
            )
        }
        overlayAlpha.animateTo(
            0f,
            animationSpec = tween(durationMillis = motionPolicy.duration(300), easing = FastOutSlowInEasing)
        )
        visible = false
    }

    if (!visible) return

    Box(
        modifier = Modifier
            .fillMaxSize()
            .graphicsLayer { this.alpha = overlayAlpha.value }
            .background(Color(0xFF000000)),
        contentAlignment = Alignment.Center
    ) {
        // Subtle expanding dark-glass specular halo ring
        Canvas(
            modifier = Modifier
                .size(164.dp)
                .graphicsLayer {
                    scaleX = ringScale.value
                    scaleY = ringScale.value
                    alpha = ringAlpha.value
                }
        ) {
            drawCircle(
                brush = Brush.sweepGradient(
                    colors = listOf(
                        Color.White.copy(alpha = 0.85f),
                        Color.White.copy(alpha = 0.15f),
                        Color.White.copy(alpha = 0.65f),
                        Color.White.copy(alpha = 0.10f),
                        Color.White.copy(alpha = 0.85f),
                    )
                ),
                style = Stroke(width = 1.25.dp.toPx()),
            )
        }

        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
            modifier = Modifier.graphicsLayer {
                translationY = logoDriftY.value
            }
        ) {
            // Circular dark-glass aperture with diagonal specular beam
            Box(
                modifier = Modifier
                    .size(124.dp)
                    .graphicsLayer {
                        alpha = logoAlpha.value
                        scaleX = logoScale.value
                        scaleY = logoScale.value
                    }
                    .clip(CircleShape)
                    .background(Color(0xFF000000))
                    .border(0.75.dp, LiquidGlassTokens.SpecularBorderBrush, CircleShape)
                    .drawWithContent {
                        drawContent()
                        val p = sheenProgress.value
                        if (p in -0.55f..1.75f) {
                            val cx = p * size.width
                            drawRect(
                                brush = Brush.linearGradient(
                                    colors = listOf(
                                        Color.Transparent,
                                        Color.White.copy(alpha = 0.08f),
                                        Color.White.copy(alpha = 0.34f),
                                        Color.White.copy(alpha = 0.08f),
                                        Color.Transparent,
                                    ),
                                    start = Offset(cx - size.width * 0.34f, 0f),
                                    end = Offset(cx + size.width * 0.34f, size.height),
                                )
                            )
                        }
                    },
                contentAlignment = Alignment.Center,
            ) {
                Image(
                    painter = painterResource(id = R.drawable.domchat_setup_icon),
                    contentDescription = null,
                    contentScale = ContentScale.Fit,
                    modifier = Modifier.size(94.dp)
                )
            }

            Spacer(modifier = Modifier.height(18.dp))

            Text(
                text = "DOMCHAT",
                fontSize = 12.5.sp,
                letterSpacing = 5.sp,
                fontWeight = FontWeight.Medium,
                color = Color.White,
                modifier = Modifier.graphicsLayer {
                    alpha = wordmarkAlpha.value
                    translationY = wordmarkOffsetY.value
                }
            )
        }
    }
}

private object SplashShown {
    var once = false
}
