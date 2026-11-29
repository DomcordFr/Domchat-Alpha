package me.lucid.domchat.ui.components.ui

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsDraggedAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import kotlin.math.roundToInt
import me.lucid.domchat.ui.hooks.HapticPattern
import me.lucid.domchat.ui.hooks.rememberPremiumHaptics
import me.lucid.domchat.ui.theme.LocalDarkMode

/**
 * The single app-wide slider: bright white thumb/track on dark glass, with elastic
 * press/drag scale lift, track glow, tactile haptic ticks, and magnetic sticky snap points.
 */
@Composable
fun DomChatSlider(
    value: Float,
    onValueChange: (Float) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    valueRange: ClosedFloatingPointRange<Float> = 0f..1f,
    steps: Int = 0,
    stickyPoints: List<Float> = emptyList(),
    onValueChangeFinished: (() -> Unit)? = null,
    activeTrackColorOverride: Color? = null,
    thumbColorOverride: Color? = null,
) {
    val isDark = LocalDarkMode.current
    val haptics = rememberPremiumHaptics()
    val interactionSource = remember { MutableInteractionSource() }
    val isDragged by interactionSource.collectIsDraggedAsState()
    val isPressed by interactionSource.collectIsPressedAsState()
    val isActive = isDragged || isPressed

    val activeScaleY by animateFloatAsState(
        targetValue = if (isActive) 1.08f else 1f,
        animationSpec = spring(dampingRatio = Spring.DampingRatioMediumBouncy, stiffness = 420f),
        label = "slider_elastic_scale",
    )

    val rangeSpan = (valueRange.endInclusive - valueRange.start).coerceAtLeast(0.0001f)
    val snapThreshold = rangeSpan * 0.035f

    val stepCount = if (steps > 0) steps + 1 else 20
    val stepSize = rangeSpan / stepCount.toFloat()

    var lastHapticBucket by remember(valueRange, steps) {
        val initialBucket = if (stepSize > 0f) {
            ((value - valueRange.start) / stepSize).roundToInt().toFloat()
        } else 0f
        mutableFloatStateOf(initialBucket)
    }

    var wasSnappedToSticky by remember { mutableStateOf(false) }

    val baseActiveTrack = activeTrackColorOverride
        ?: if (isDark) Color.White.copy(alpha = if (isActive) 1f else 0.84f) else MaterialTheme.colorScheme.primary
    val animatedActiveTrack by animateColorAsState(
        targetValue = baseActiveTrack,
        animationSpec = tween(160),
        label = "slider_active_track",
    )

    val sliderColors = SliderDefaults.colors(
        thumbColor = thumbColorOverride ?: if (isDark) Color.White else MaterialTheme.colorScheme.primary,
        activeTrackColor = animatedActiveTrack,
        inactiveTrackColor = if (isDark) Color.White.copy(alpha = if (isActive) 0.22f else 0.14f) else Color.Black.copy(alpha = 0.1f)
    )

    Slider(
        value = value,
        onValueChange = { rawVal ->
            val nearSticky = stickyPoints.firstOrNull { kotlin.math.abs(rawVal - it) <= snapThreshold }
            val (resolvedVal, isStickySnap) = if (nearSticky != null) {
                nearSticky to true
            } else if (steps > 0 && stepSize > 0f) {
                val bucket = ((rawVal - valueRange.start) / stepSize).roundToInt()
                (valueRange.start + bucket * stepSize).coerceIn(valueRange.start, valueRange.endInclusive) to false
            } else {
                rawVal to false
            }

            if (isStickySnap) {
                if (!wasSnappedToSticky) {
                    haptics.perform(HapticPattern.Pop)
                    wasSnappedToSticky = true
                }
            } else {
                wasSnappedToSticky = false
                val currentBucket = if (stepSize > 0f) {
                    ((resolvedVal - valueRange.start) / stepSize).roundToInt().toFloat()
                } else 0f

                if (currentBucket != lastHapticBucket) {
                    lastHapticBucket = currentBucket
                    haptics.perform(HapticPattern.Tick)
                }
            }

            onValueChange(resolvedVal)
        },
        modifier = modifier.graphicsLayer {
            scaleY = activeScaleY
        },
        enabled = enabled,
        valueRange = valueRange,
        steps = steps,
        interactionSource = interactionSource,
        onValueChangeFinished = onValueChangeFinished,
        colors = sliderColors,
    )
}
