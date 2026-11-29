package me.lucid.domchat.ui.components.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchColors
import androidx.compose.material3.SwitchDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import kotlinx.coroutines.launch
import me.lucid.domchat.ui.hooks.HapticPattern
import me.lucid.domchat.ui.hooks.rememberPremiumHaptics

/**
 * A Material 3 Switch wrapped with premium haptic feedback and subtle squish-and-stretch
 * tactile spring physics on toggle.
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
    val haptics = rememberPremiumHaptics()
    val scaleXAnim = remember { Animatable(1f) }
    val scaleYAnim = remember { Animatable(1f) }
    val didMount = remember { booleanArrayOf(false) }

    LaunchedEffect(checked) {
        if (!didMount[0]) {
            didMount[0] = true
            return@LaunchedEffect
        }
        launch {
            scaleXAnim.snapTo(1.09f)
            scaleXAnim.animateTo(
                1f,
                animationSpec = spring(dampingRatio = Spring.DampingRatioMediumBouncy, stiffness = 460f)
            )
        }
        launch {
            scaleYAnim.snapTo(0.93f)
            scaleYAnim.animateTo(
                1f,
                animationSpec = spring(dampingRatio = Spring.DampingRatioMediumBouncy, stiffness = 460f)
            )
        }
    }

    Switch(
        checked = checked,
        onCheckedChange = { newValue ->
            haptics.perform(HapticPattern.Pop)
            onCheckedChange?.invoke(newValue)
        },
        modifier = modifier.graphicsLayer {
            scaleX = scaleXAnim.value
            scaleY = scaleYAnim.value
        },
        thumbContent = thumbContent,
        enabled = enabled,
        colors = colors
    )
}
