package me.lucid.domchat.ui.components.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.SwitchColors
import androidx.compose.material3.SwitchDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.toggleableState
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import me.lucid.domchat.ui.hooks.HapticPattern
import me.lucid.domchat.ui.hooks.rememberPremiumHaptics
import me.lucid.domchat.ui.theme.LiquidGlassTokens

/**
 * Wide pure-black AMOLED Liquid Glass Settings Toggle (`HapticSwitch`):
 * - Wide 56dp x 28dp pure-black capsule with glassy hairline border (bright specular sheen when ON)
 * - Crisp pure-white sliding pill thumb with mid-travel liquid horizontal stretch (`sin(pi * t)`)
 * - Full Compose Switch semantics so accessibility and UI tests work seamlessly.
 */
@Composable
fun HapticSwitch(
    checked: Boolean,
    onCheckedChange: ((Boolean) -> Unit)?,
    modifier: Modifier = Modifier,
    thumbContent: @Composable (() -> Unit)? = null,
    enabled: Boolean = true,
    colors: SwitchColors = SwitchDefaults.colors()
) {
    val currentChecked by rememberUpdatedState(checked)
    val currentOnCheckedChange by rememberUpdatedState(onCheckedChange)
    val density = LocalDensity.current
    val isLtr = LocalLayoutDirection.current == LayoutDirection.Ltr
    val haptics = rememberPremiumHaptics()
    val scope = rememberCoroutineScope()

    val trackWidthDp = 56.dp
    val trackHeightDp = 28.dp
    val thumbWidthDp = 30.dp
    val thumbHeightDp = 22.dp
    val paddingDp = 3.dp
    val travelPx = with(density) { (trackWidthDp - thumbWidthDp - paddingDp * 2).toPx() }
    val padPx = with(density) { paddingDp.toPx() }

    val fractionAnim = remember { Animatable(if (checked) 1f else 0f) }
    val pressAnim = remember { Animatable(0f) }

    LaunchedEffect(checked) {
        val target = if (checked) 1f else 0f
        if (fractionAnim.targetValue != target) {
            fractionAnim.animateTo(
                targetValue = target,
                animationSpec = spring(dampingRatio = 0.78f, stiffness = 480f),
            )
        }
    }

    Box(
        modifier = modifier
            .semantics {
                role = Role.Switch
                toggleableState = ToggleableState(checked)
                if (!enabled) disabled()
                onClick {
                    if (enabled && onCheckedChange != null) {
                        haptics.perform(HapticPattern.Pop)
                        onCheckedChange(!checked)
                        true
                    } else false
                }
            }
            .then(
                if (enabled && onCheckedChange != null) {
                    Modifier.pointerInput(enabled) {
                        awaitEachGesture {
                            awaitFirstDown(requireUnconsumed = false)
                            scope.launch {
                                pressAnim.animateTo(1f, spring(dampingRatio = 0.8f, stiffness = 600f))
                            }
                            val up = try {
                                waitForUpOrCancellation()
                            } finally {
                                scope.launch {
                                    pressAnim.animateTo(0f, spring(dampingRatio = 0.8f, stiffness = 600f))
                                }
                            }
                            if (up != null) {
                                up.consume()
                                haptics.perform(HapticPattern.Pop)
                                currentOnCheckedChange?.invoke(!currentChecked)
                            }
                        }
                    }
                } else Modifier
            ),
        contentAlignment = Alignment.CenterStart,
    ) {
        // Pure-black glassy track with luminous inner sheen when ON
        Box(
            modifier = Modifier
                .size(trackWidthDp, trackHeightDp)
                .clip(CircleShape)
                .background(Color(0xFF000000))
                .drawBehind {
                    val f = fractionAnim.value.coerceIn(0f, 1f)
                    if (f > 0.01f) {
                        drawRect(Color.White.copy(alpha = 0.22f * f * if (enabled) 1f else 0.4f))
                    }
                }
                .border(
                    width = if (checked) 0.85.dp else 0.6.dp,
                    brush = if (checked) LiquidGlassTokens.SpecularBorderBrush else LiquidGlassTokens.SpecularBorderSubtle,
                    shape = CircleShape,
                )
        )

        // Wide pure-white thumb with mid-travel liquid stretch
        Box(
            modifier = Modifier
                .graphicsLayer {
                    val f = fractionAnim.value.coerceIn(0f, 1f)
                    val press = pressAnim.value.coerceIn(0f, 1f)
                    val midTravel = kotlin.math.sin(f * kotlin.math.PI).toFloat()
                    val stretch = maxOf(press, midTravel)
                    val dir = if (isLtr) 1f else -1f
                    translationX = dir * (padPx + travelPx * f)
                    scaleX = 1f + 0.20f * stretch
                    scaleY = 1f - 0.06f * midTravel + 0.03f * press
                    alpha = if (enabled) (0.76f + 0.24f * f) else 0.35f
                }
                .size(thumbWidthDp, thumbHeightDp)
                .shadow(elevation = 2.dp, shape = CircleShape)
                .clip(CircleShape)
                .background(Color.White)
                .border(0.5.dp, Color.White.copy(alpha = 0.65f), CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            thumbContent?.invoke()
        }
    }
}
