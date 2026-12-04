package me.lucid.domchat.ui.pages.setting

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ArrowUpward
import androidx.compose.material.icons.rounded.BlurOn
import androidx.compose.material.icons.rounded.ChatBubbleOutline
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.Image
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch
import me.lucid.domchat.R
import me.lucid.domchat.data.datastore.AnimationSpeedLevel
import me.lucid.domchat.data.datastore.DisplaySetting
import me.lucid.domchat.data.datastore.InterfaceStyle
import me.lucid.domchat.data.datastore.resolvedBubbleStyle
import me.lucid.domchat.data.model.BackgroundBlurMode
import me.lucid.domchat.data.model.ChatMessageStyle
import me.lucid.domchat.data.model.LiquidGlassMode
import me.lucid.domchat.ui.components.ui.DomChatGlassPillButton
import me.lucid.domchat.ui.components.ui.DomChatSlider
import me.lucid.domchat.ui.components.ui.HapticSwitch
import me.lucid.domchat.ui.hooks.HapticPattern
import me.lucid.domchat.ui.hooks.rememberPremiumHaptics
import me.lucid.domchat.ui.pages.setting.components.SettingGroupItem
import me.lucid.domchat.ui.pages.setting.components.SettingsGroup
import me.lucid.domchat.ui.theme.LiquidGlassTokens
import kotlin.math.roundToInt

internal enum class DisplaySubPage {
    ROOT,
    SURFACE,
    BUBBLES,
    WALLPAPER,
    MOTION,
}

private enum class SurfaceTier(val title: String, val tabLabel: String, val desc: String) {
    LIQUID("Liquid Glass", "Liquid", "Refractive curvature & specular edges"),
    FROSTED("Frosted Glass", "Frosted", "Soft diffused blur, tuned for 60fps"),
    OLED("Pure OLED", "OLED", "True #000000 black, crisp borders"),
}

private val DisplayCardShape = RoundedCornerShape(14.dp)
private val DisplayInnerShape = RoundedCornerShape(10.dp)
private val DisplayTabThumbShape = RoundedCornerShape(8.dp)

@Composable
internal fun DisplayRootHubContent(
    display: DisplaySetting,
    createNewConversationOnStart: Boolean,
    onNavigate: (DisplaySubPage) -> Unit,
    onToggleLinkUiAndBubbles: (Boolean) -> Unit,
) {
    Column(
        modifier = Modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        RootLiveThemeStage(
            display = display,
            onTapChrome = { onNavigate(DisplaySubPage.SURFACE) },
            onTapBubbles = { onNavigate(DisplaySubPage.BUBBLES) },
            onTapWallpaper = { onNavigate(DisplaySubPage.WALLPAPER) },
            modifier = Modifier.padding(horizontal = 16.dp),
        )

        SettingsGroup(title = "") {
            SettingGroupItem(
                title = "Link UI & Bubbles",
                subtitle = if (display.linkUiAndBubbleStyle) {
                    "Chrome and message bubbles share one surface look"
                } else {
                    "Customize bubble glass independently from navigation chrome"
                },
                trailing = {
                    HapticSwitch(
                        checked = display.linkUiAndBubbleStyle,
                        onCheckedChange = onToggleLinkUiAndBubbles,
                    )
                },
            )
        }

        SettingsGroup(title = "Appearance & Behavior") {
            DisplayHubRow(
                icon = Icons.Rounded.BlurOn,
                title = "Surface & Bar Optics",
                subtitle = summarizeSurface(display),
                onClick = { onNavigate(DisplaySubPage.SURFACE) },
            )
            HubRowDivider()
            DisplayHubRow(
                icon = Icons.Rounded.ChatBubbleOutline,
                title = "Chat Bubbles",
                subtitle = summarizeBubbles(display),
                onClick = { onNavigate(DisplaySubPage.BUBBLES) },
            )
            HubRowDivider()
            DisplayHubRow(
                icon = Icons.Rounded.Image,
                title = "Wallpaper & Atmosphere",
                subtitle = summarizeWallpaper(display),
                onClick = { onNavigate(DisplaySubPage.WALLPAPER) },
            )
            HubRowDivider()
            DisplayHubRow(
                icon = Icons.Rounded.Tune,
                title = "Chat Layout & Motion",
                subtitle = summarizeMotion(display, createNewConversationOnStart),
                onClick = { onNavigate(DisplaySubPage.MOTION) },
            )
        }
    }
}

@Composable
private fun DisplayHubRow(
    icon: ImageVector,
    title: String,
    subtitle: String,
    onClick: () -> Unit,
) {
    SettingGroupItem(
        title = title,
        subtitle = subtitle,
        icon = {
            Box(
                modifier = Modifier
                    .size(32.dp)
                    .background(Color(0xFF000000), DisplayInnerShape)
                    .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, DisplayInnerShape),
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    imageVector = icon,
                    contentDescription = null,
                    tint = Color.White.copy(alpha = 0.92f),
                    modifier = Modifier.size(17.dp),
                )
            }
        },
        trailing = {
            Icon(
                imageVector = Icons.Rounded.ChevronRight,
                contentDescription = null,
                tint = Color.White.copy(alpha = 0.55f),
                modifier = Modifier.size(18.dp),
            )
        },
        onClick = onClick,
    )
}

@Composable
private fun HubRowDivider() {
    HorizontalDivider(
        modifier = Modifier.padding(horizontal = 16.dp),
        color = Color.White.copy(alpha = 0.08f),
    )
}

@Composable
private fun RootLiveThemeStage(
    display: DisplaySetting,
    onTapChrome: () -> Unit,
    onTapBubbles: () -> Unit,
    onTapWallpaper: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val haptics = rememberPremiumHaptics(enabled = display.enableUIHaptics)
    val uiTier = display.liquidGlassMode.toSurfaceTier()
    val bubbleStyle = display.resolvedBubbleStyle
    val bothOled = uiTier == SurfaceTier.OLED && bubbleStyle == InterfaceStyle.OLED

    val uiLabel = when (uiTier) {
        SurfaceTier.LIQUID -> "Liquid"
        SurfaceTier.FROSTED -> "Frosted"
        SurfaceTier.OLED -> "OLED"
    }
    val bubbleLabel = when (bubbleStyle) {
        InterfaceStyle.GLASS -> "Liquid"
        InterfaceStyle.FROSTED -> "Frosted"
        InterfaceStyle.OLED -> "OLED"
    }
    val modeStatus = if (display.linkUiAndBubbleStyle) uiLabel else "$uiLabel / $bubbleLabel"

    Box(
        modifier = modifier
            .fillMaxWidth()
            .height(212.dp)
            .clip(DisplayCardShape)
            .background(Color(0xFF000000))
            .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, DisplayCardShape)
            .clickable {
                haptics.perform(HapticPattern.Pop)
                onTapWallpaper()
            },
    ) {
        if (!display.globalBackground.isNullOrBlank() && !bothOled) {
            AsyncImage(
                model = display.globalBackground,
                contentDescription = null,
                modifier = Modifier.fillMaxSize(),
                contentScale = ContentScale.Crop,
            )
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(Color.Black.copy(alpha = display.globalBackgroundDim.coerceIn(0f, 0.95f))),
            )
        } else if (!bothOled) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(
                        Brush.verticalGradient(
                            listOf(
                                Color(0xFF0A0D18),
                                Color(0xFF100A18),
                                Color(0xFF000000),
                            )
                        )
                    ),
            )
        }

        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(12.dp),
            verticalArrangement = Arrangement.SpaceBetween,
        ) {
            // Top bar zone -> Surface Optics
            PreviewChromeBar(
                tier = uiTier,
                alpha = display.glassAlpha,
                specular = display.glassSpecularIntensity,
                chromatic = display.chromaticDispersionEnabled,
                onClick = {
                    haptics.perform(HapticPattern.Pop)
                    onTapChrome()
                },
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Box(
                        modifier = Modifier
                            .size(18.dp)
                            .clip(CircleShape)
                            .background(
                                Brush.linearGradient(
                                    listOf(Color(0xFFA5B4FC), Color(0xFFF472B6))
                                )
                            )
                            .border(0.5.dp, Color.White.copy(alpha = 0.45f), CircleShape),
                    )
                    Text(
                        text = "Seraphina",
                        style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.Bold),
                        color = Color.White,
                    )
                }
                Text(
                    text = modeStatus,
                    style = MaterialTheme.typography.labelSmall,
                    color = Color.White.copy(alpha = 0.70f),
                )
            }

            // Bubbles zone -> Chat Bubbles
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(DisplayInnerShape)
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                    ) {
                        haptics.perform(HapticPattern.Pop)
                        onTapBubbles()
                    }
                    .padding(vertical = 2.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                PreviewBubblePill(
                    text = "\"Every surface shifts together cleanly.\"",
                    isUser = false,
                    bubbleStyle = bubbleStyle,
                    messageStyle = display.chatMessageStyle,
                    alpha = if (display.linkUiAndBubbleStyle) display.glassAlpha else display.chatBubbleAlpha,
                    specular = if (display.linkUiAndBubbleStyle) display.glassSpecularIntensity else display.bubbleSpecularIntensity,
                    modifier = Modifier.align(Alignment.Start),
                )
                PreviewBubblePill(
                    text = "*Tap any part of this preview to customize it.*",
                    isUser = true,
                    bubbleStyle = bubbleStyle,
                    messageStyle = display.chatMessageStyle,
                    alpha = if (display.linkUiAndBubbleStyle) display.glassAlpha else display.chatBubbleAlpha,
                    specular = if (display.linkUiAndBubbleStyle) display.glassSpecularIntensity else display.bubbleSpecularIntensity,
                    modifier = Modifier.align(Alignment.End),
                )
            }

            // Composer zone + hint
            Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
                PreviewChromeBar(
                    tier = uiTier,
                    alpha = display.glassAlpha,
                    specular = display.glassSpecularIntensity,
                    chromatic = display.chromaticDispersionEnabled,
                    onClick = {
                        haptics.perform(HapticPattern.Pop)
                        onTapChrome()
                    },
                ) {
                    Text(
                        text = "Message Seraphina...",
                        style = MaterialTheme.typography.labelMedium,
                        color = Color.White.copy(alpha = 0.65f),
                    )
                    Box(
                        modifier = Modifier
                            .size(20.dp)
                            .clip(RoundedCornerShape(6.dp))
                            .border(0.5.dp, Color.White.copy(alpha = 0.28f), RoundedCornerShape(6.dp)),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.ArrowUpward,
                            contentDescription = null,
                            tint = Color.White,
                            modifier = Modifier.size(12.dp),
                        )
                    }
                }
                Text(
                    text = "Tap bar, bubbles, or backdrop to edit",
                    style = MaterialTheme.typography.labelSmall.copy(fontSize = 11.sp),
                    color = Color.White.copy(alpha = 0.50f),
                )
            }
        }
    }
}

@Composable
internal fun SurfaceOpticsSubPage(
    display: DisplaySetting,
    onSelectTier: (LiquidGlassMode) -> Unit,
    onUpdate: (DisplaySetting) -> Unit,
    onOpenTintDialog: () -> Unit,
) {
    val activeTier = display.liquidGlassMode.toSurfaceTier()

    Column(
        modifier = Modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        MaterialModeDeck(
            activeTier = activeTier,
            isBubbleDeck = false,
            display = display,
            onTierSelected = { tier ->
                val targetMode = when (tier) {
                    SurfaceTier.LIQUID -> if (display.liquidGlassMode == LiquidGlassMode.FULL_WATER_LENS) {
                        LiquidGlassMode.FULL_WATER_LENS
                    } else {
                        LiquidGlassMode.BALANCED_BLEND
                    }
                    SurfaceTier.FROSTED -> LiquidGlassMode.SOFT_FROSTED
                    SurfaceTier.OLED -> LiquidGlassMode.OLED
                }
                onSelectTier(targetMode)
            },
        )

        if (activeTier == SurfaceTier.OLED) {
            PureOledInfoCard(
                title = "Pure OLED Active",
                body = "Blur shaders, opacity tinting, refraction depth, and dispersion are bypassed so every bar, sheet, and card renders on true #000000 with crisp hairline borders.",
            )
        } else {
            SettingsGroup(title = "") {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp),
                ) {
                    var localGlassAlpha by remember(display.glassAlpha) {
                        mutableFloatStateOf(display.glassAlpha)
                    }
                    DisplaySliderItem(
                        label = "UI Glass Opacity",
                        valueText = "${(localGlassAlpha * 100).roundToInt()}%",
                        value = localGlassAlpha,
                        onValueChange = { localGlassAlpha = (it * 100f).roundToInt() / 100f },
                        onFinished = { onUpdate(display.copy(glassAlpha = localGlassAlpha)) },
                    )

                    var localGlassBlur by remember(display.glassBlur) {
                        mutableFloatStateOf(display.glassBlur)
                    }
                    DisplaySliderItem(
                        label = "UI Glass Blur Radius",
                        valueText = "${localGlassBlur.roundToInt()} dp",
                        value = localGlassBlur,
                        valueRange = 0f..100f,
                        isInteger = true,
                        onValueChange = { localGlassBlur = it.roundToInt().toFloat() },
                        onFinished = { onUpdate(display.copy(glassBlur = localGlassBlur)) },
                    )

                    AnimatedVisibility(
                        visible = activeTier == SurfaceTier.LIQUID,
                        enter = expandVertically(expandFrom = Alignment.Top) + fadeIn(),
                        exit = shrinkVertically(shrinkTowards = Alignment.Top) + fadeOut(),
                    ) {
                        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                            var localDepth by remember(display.glassDepthScale) {
                                mutableFloatStateOf(display.glassDepthScale)
                            }
                            DisplaySliderItem(
                                label = "UI Glass Depth / Refraction",
                                valueText = "${String.format(java.util.Locale.US, "%.1f", localDepth)}x",
                                value = localDepth,
                                valueRange = 0f..3.0f,
                                onValueChange = { localDepth = (it * 10f).roundToInt() / 10f },
                                onFinished = { onUpdate(display.copy(glassDepthScale = localDepth)) },
                            )

                            var localSpec by remember(display.glassSpecularIntensity) {
                                mutableFloatStateOf(display.glassSpecularIntensity)
                            }
                            DisplaySliderItem(
                                label = "UI Glass Specular Highlight",
                                valueText = "${(localSpec * 100).roundToInt()}%",
                                value = localSpec,
                                onValueChange = { localSpec = (it * 100f).roundToInt() / 100f },
                                onFinished = { onUpdate(display.copy(glassSpecularIntensity = localSpec)) },
                            )
                        }
                    }

                    TintColorTriggerRow(
                        title = "Glass Tint Color",
                        subtitle = "Tint wash over glass surfaces",
                        colorLong = display.glassTintColor,
                        onClick = onOpenTintDialog,
                    )

                    HorizontalDivider(color = Color.White.copy(alpha = 0.08f))

                    var localBarDensity by remember(display.barGradientDensity) {
                        mutableFloatStateOf(display.barGradientDensity)
                    }
                    DisplaySliderItem(
                        label = "Bar Gradient Density",
                        valueText = "${(localBarDensity * 100).roundToInt()}%",
                        value = localBarDensity,
                        onValueChange = { localBarDensity = (it * 100f).roundToInt() / 100f },
                        onFinished = { onUpdate(display.copy(barGradientDensity = localBarDensity)) },
                    )

                    var localBarBlur by remember(display.barGradientBlur) {
                        mutableFloatStateOf(display.barGradientBlur)
                    }
                    DisplaySliderItem(
                        label = "Bar Gradient Blur",
                        valueText = "${localBarBlur.roundToInt()} dp",
                        value = localBarBlur,
                        valueRange = 0f..60f,
                        isInteger = true,
                        onValueChange = { localBarBlur = it.roundToInt().toFloat() },
                        onFinished = { onUpdate(display.copy(barGradientBlur = localBarBlur)) },
                    )

                    AnimatedVisibility(
                        visible = activeTier == SurfaceTier.LIQUID,
                        enter = expandVertically(expandFrom = Alignment.Top) + fadeIn(),
                        exit = shrinkVertically(shrinkTowards = Alignment.Top) + fadeOut(),
                    ) {
                        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            HorizontalDivider(color = Color.White.copy(alpha = 0.08f))
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Column(modifier = Modifier.weight(1f).padding(end = 16.dp)) {
                                    Text(
                                        text = "Chromatic Dispersion",
                                        style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold),
                                        color = Color.White,
                                    )
                                    Text(
                                        text = "Refracts subtle rainbow highlights along glass curvature edges.",
                                        style = MaterialTheme.typography.bodySmall,
                                        color = Color.White.copy(alpha = 0.65f),
                                    )
                                }
                                HapticSwitch(
                                    checked = display.chromaticDispersionEnabled,
                                    onCheckedChange = { onUpdate(display.copy(chromaticDispersionEnabled = it)) },
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
internal fun ChatBubblesSubPage(
    display: DisplaySetting,
    onSelectMessageStyle: (ChatMessageStyle) -> Unit,
    onSelectBubbleStyle: (InterfaceStyle) -> Unit,
    onUpdate: (DisplaySetting) -> Unit,
    onOpenTintDialog: () -> Unit,
) {
    Column(
        modifier = Modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        BubbleStyleDeck(
            activeStyle = display.chatMessageStyle,
            display = display,
            onStyleSelected = onSelectMessageStyle,
        )

        // When Link UI & Bubbles is ON, all other options except Chat Bubble Style stay hidden.
        if (!display.linkUiAndBubbleStyle) {
            Text(
                text = "Bubble Surface Material",
                style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Bold),
                color = Color.White.copy(alpha = 0.90f),
                modifier = Modifier.padding(start = 16.dp),
            )

            val bubbleTier = display.resolvedBubbleStyle.toSurfaceTier()
            MaterialModeDeck(
                activeTier = bubbleTier,
                isBubbleDeck = true,
                display = display,
                onTierSelected = { tier ->
                    val style = when (tier) {
                        SurfaceTier.LIQUID -> InterfaceStyle.GLASS
                        SurfaceTier.FROSTED -> InterfaceStyle.FROSTED
                        SurfaceTier.OLED -> InterfaceStyle.OLED
                    }
                    onSelectBubbleStyle(style)
                },
            )

            if (bubbleTier == SurfaceTier.OLED) {
                PureOledInfoCard(
                    title = "Pure OLED Bubbles Active",
                    body = "Message bubbles render cleanly on true #000000 black with crisp hairline borders and zero blur overhead.",
                )
            } else {
                SettingsGroup(title = "") {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(16.dp),
                        verticalArrangement = Arrangement.spacedBy(14.dp),
                    ) {
                        var localBubbleAlpha by remember(display.chatBubbleAlpha) {
                            mutableFloatStateOf(display.chatBubbleAlpha)
                        }
                        DisplaySliderItem(
                            label = "Bubble Opacity",
                            valueText = "${(localBubbleAlpha * 100).roundToInt()}%",
                            value = localBubbleAlpha,
                            onValueChange = { localBubbleAlpha = (it * 100f).roundToInt() / 100f },
                            onFinished = { onUpdate(display.copy(chatBubbleAlpha = localBubbleAlpha)) },
                        )

                        var localBubbleBlur by remember(display.chatBubbleBlur) {
                            mutableFloatStateOf(display.chatBubbleBlur)
                        }
                        DisplaySliderItem(
                            label = "Bubble Blur Radius",
                            valueText = "${localBubbleBlur.roundToInt()} dp",
                            value = localBubbleBlur,
                            valueRange = 0f..100f,
                            isInteger = true,
                            onValueChange = { localBubbleBlur = it.roundToInt().toFloat() },
                            onFinished = { onUpdate(display.copy(chatBubbleBlur = localBubbleBlur)) },
                        )

                        AnimatedVisibility(
                            visible = bubbleTier == SurfaceTier.LIQUID,
                            enter = expandVertically(expandFrom = Alignment.Top) + fadeIn(),
                            exit = shrinkVertically(shrinkTowards = Alignment.Top) + fadeOut(),
                        ) {
                            Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                                var localBubbleDepth by remember(display.bubbleDepthScale) {
                                    mutableFloatStateOf(display.bubbleDepthScale)
                                }
                                DisplaySliderItem(
                                    label = "Bubble Depth / Refraction",
                                    valueText = "${String.format(java.util.Locale.US, "%.1f", localBubbleDepth)}x",
                                    value = localBubbleDepth,
                                    valueRange = 0f..3.0f,
                                    onValueChange = { localBubbleDepth = (it * 10f).roundToInt() / 10f },
                                    onFinished = { onUpdate(display.copy(bubbleDepthScale = localBubbleDepth)) },
                                )

                                var localBubbleSpec by remember(display.bubbleSpecularIntensity) {
                                    mutableFloatStateOf(display.bubbleSpecularIntensity)
                                }
                                DisplaySliderItem(
                                    label = "Bubble Specular Intensity",
                                    valueText = "${(localBubbleSpec * 100).roundToInt()}%",
                                    value = localBubbleSpec,
                                    onValueChange = { localBubbleSpec = (it * 100f).roundToInt() / 100f },
                                    onFinished = { onUpdate(display.copy(bubbleSpecularIntensity = localBubbleSpec)) },
                                )
                            }
                        }

                        TintColorTriggerRow(
                            title = "Bubble Tint Color",
                            subtitle = "Tint wash over chat bubbles",
                            colorLong = display.chatBubbleTintColor,
                            onClick = onOpenTintDialog,
                        )
                    }
                }
            }
        }
    }
}

@Composable
internal fun WallpaperAtmosphereSubPage(
    display: DisplaySetting,
    onUpdate: (DisplaySetting) -> Unit,
) {
    val context = LocalContext.current
    val haptics = rememberPremiumHaptics(enabled = display.enableUIHaptics)
    val globalBg = display.globalBackground
    val globalDim = display.globalBackgroundDim
    val globalBlur = display.globalBackgroundBlur

    val wallpaperPicker = rememberLauncherForActivityResult(
        ActivityResultContracts.PickVisualMedia()
    ) { uri ->
        if (uri != null) {
            val localPath = me.lucid.domchat.utils.ImageUtils.copyImageToAppStorage(
                context = context,
                sourceUri = uri,
                subDir = "wallpapers",
                fileName = "wp_global_${System.currentTimeMillis()}.jpg",
            )
            if (localPath != null) {
                haptics.perform(HapticPattern.Pop)
                onUpdate(display.copy(globalBackground = localPath))
            }
        }
    }

    var localDim by remember(globalDim) { mutableFloatStateOf(globalDim) }
    var localBlur by remember(globalBlur) { mutableFloatStateOf(globalBlur) }
    var localFadeHeight by remember(display.globalBackgroundBlurHeightFraction) {
        mutableFloatStateOf(display.globalBackgroundBlurHeightFraction)
    }

    Column(
        modifier = Modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        // Live Wallpaper & Atmosphere Preview Card
        Box(
            modifier = Modifier
                .padding(horizontal = 16.dp)
                .fillMaxWidth()
                .height(164.dp)
                .clip(DisplayCardShape)
                .background(Color(0xFF000000))
                .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, DisplayCardShape),
        ) {
            if (!globalBg.isNullOrBlank()) {
                AsyncImage(
                    model = globalBg,
                    contentDescription = "Global wallpaper preview",
                    modifier = Modifier.fillMaxSize(),
                    contentScale = ContentScale.Crop,
                )
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(
                            if (display.backgroundBlurMode == BackgroundBlurMode.BOTTOM_FADE) {
                                val fadeStart = (1f - localFadeHeight).coerceIn(0f, 0.9f)
                                Brush.verticalGradient(
                                    colorStops = arrayOf(
                                        0f to Color.Black.copy(alpha = (localDim * 0.65f).coerceIn(0f, 0.95f)),
                                        fadeStart to Color.Black.copy(alpha = (localDim * 0.72f).coerceIn(0f, 0.95f)),
                                        1f to Color.Black.copy(alpha = (localDim + 0.18f).coerceIn(0f, 0.95f)),
                                    )
                                )
                            } else {
                                Brush.verticalGradient(
                                    listOf(
                                        Color.Black.copy(alpha = localDim.coerceIn(0f, 0.95f)),
                                        Color.Black.copy(alpha = localDim.coerceIn(0f, 0.95f)),
                                    )
                                )
                            }
                        ),
                )
                if (localBlur > 0f && display.backgroundBlurMode == BackgroundBlurMode.BOTTOM_FADE) {
                    val stop = (1f - localFadeHeight).coerceIn(0.05f, 0.92f)
                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .background(
                                Brush.verticalGradient(
                                    colorStops = arrayOf(
                                        0f to Color.Transparent,
                                        stop to Color.Black.copy(alpha = (localBlur / 240f).coerceIn(0f, 0.35f)),
                                        1f to Color.Black.copy(alpha = (localBlur / 160f).coerceIn(0f, 0.55f)),
                                    )
                                )
                            ),
                    )
                }
            }

            Column(
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
                    .padding(12.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                PreviewBubblePill(
                    text = "\"Live dimming & bottom-fade blur preview.\"",
                    isUser = false,
                    bubbleStyle = display.resolvedBubbleStyle,
                    messageStyle = display.chatMessageStyle,
                    alpha = if (display.linkUiAndBubbleStyle) display.glassAlpha else display.chatBubbleAlpha,
                    specular = if (display.linkUiAndBubbleStyle) display.glassSpecularIntensity else display.bubbleSpecularIntensity,
                    modifier = Modifier.align(Alignment.Start),
                )
                PreviewBubblePill(
                    text = "*Reads effortlessly over custom art.*",
                    isUser = true,
                    bubbleStyle = display.resolvedBubbleStyle,
                    messageStyle = display.chatMessageStyle,
                    alpha = if (display.linkUiAndBubbleStyle) display.glassAlpha else display.chatBubbleAlpha,
                    specular = if (display.linkUiAndBubbleStyle) display.glassSpecularIntensity else display.bubbleSpecularIntensity,
                    modifier = Modifier.align(Alignment.End),
                )
            }
        }

        SettingsGroup(title = "") {
            SettingGroupItem(
                title = "Global Wallpaper",
                subtitle = if (globalBg.isNullOrBlank()) {
                    "No wallpaper set (pure OLED canvas)"
                } else {
                    "Custom wallpaper active across all chats"
                },
                trailing = {
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        if (!globalBg.isNullOrBlank()) {
                            IconButton(
                                onClick = {
                                    haptics.perform(HapticPattern.Pop)
                                    onUpdate(display.copy(globalBackground = null))
                                },
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.Delete,
                                    contentDescription = "Remove Wallpaper",
                                    tint = Color(0xFFFF453A),
                                )
                            }
                        }
                        DomChatGlassPillButton(
                            text = if (globalBg.isNullOrBlank()) "Choose" else "Change",
                            onClick = {
                                wallpaperPicker.launch(
                                    PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
                                )
                            },
                        )
                    }
                },
            )

            AnimatedVisibility(
                visible = !globalBg.isNullOrBlank(),
                enter = expandVertically(expandFrom = Alignment.Top) + fadeIn(),
                exit = shrinkVertically(shrinkTowards = Alignment.Top) + fadeOut(),
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp),
                ) {
                    DisplaySliderItem(
                        label = "Wallpaper Dimming",
                        valueText = "${(localDim * 100).roundToInt()}%",
                        value = localDim,
                        valueRange = 0f..0.95f,
                        onValueChange = { localDim = (it * 100f).roundToInt() / 100f },
                        onFinished = { onUpdate(display.copy(globalBackgroundDim = localDim)) },
                    )

                    DisplaySliderItem(
                        label = "Wallpaper Blur",
                        valueText = "${localBlur.roundToInt()} dp",
                        value = localBlur,
                        valueRange = 0f..100f,
                        isInteger = true,
                        onValueChange = { localBlur = it.roundToInt().toFloat() },
                        onFinished = { onUpdate(display.copy(globalBackgroundBlur = localBlur)) },
                    )

                    Text(
                        text = "Blur Style",
                        style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.Medium),
                        color = Color.White,
                    )

                    PureBlackSegmentedBar(
                        options = BackgroundBlurMode.entries,
                        selectedOption = display.backgroundBlurMode,
                        optionLabel = { mode ->
                            when (mode) {
                                BackgroundBlurMode.FULL -> "Full Image"
                                BackgroundBlurMode.BOTTOM_FADE -> "Bottom Fade"
                            }
                        },
                        onSelect = { onUpdate(display.copy(backgroundBlurMode = it)) },
                    )

                    AnimatedVisibility(
                        visible = display.backgroundBlurMode == BackgroundBlurMode.BOTTOM_FADE,
                        enter = expandVertically(expandFrom = Alignment.Top) + fadeIn(),
                        exit = shrinkVertically(shrinkTowards = Alignment.Top) + fadeOut(),
                    ) {
                        DisplaySliderItem(
                            label = "Fade Blur Height",
                            valueText = "${(localFadeHeight * 100).roundToInt()}%",
                            value = localFadeHeight,
                            valueRange = 0.10f..1.0f,
                            onValueChange = { localFadeHeight = (it * 100f).roundToInt() / 100f },
                            onFinished = { onUpdate(display.copy(globalBackgroundBlurHeightFraction = localFadeHeight)) },
                        )
                    }
                }
            }
        }
    }
}

@Composable
internal fun ChatLayoutMotionSubPage(
    display: DisplaySetting,
    createNewConversationOnStart: Boolean,
    onToggleCreateNewConversationOnStart: (Boolean) -> Unit,
    onToggleNotificationOnCompletion: (Boolean) -> Unit,
    onSelectAnimationSpeed: (AnimationSpeedLevel) -> Unit,
    onToggleChatSwitchAnimation: (Boolean) -> Unit,
) {
    Column(
        modifier = Modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        SettingsGroup(title = "Chat Layout & Experience") {
            SettingGroupItem(
                title = stringResource(R.string.setting_display_page_create_new_conversation_on_start_title),
                subtitle = stringResource(R.string.setting_display_page_create_new_conversation_on_start_desc),
                trailing = {
                    HapticSwitch(
                        checked = createNewConversationOnStart,
                        onCheckedChange = onToggleCreateNewConversationOnStart,
                    )
                },
            )
            HubRowDivider()
            SettingGroupItem(
                title = stringResource(R.string.setting_display_page_notification_message_generated),
                subtitle = stringResource(R.string.setting_display_page_notification_message_generated_desc),
                trailing = {
                    HapticSwitch(
                        checked = display.enableNotificationOnMessageGeneration,
                        onCheckedChange = onToggleNotificationOnCompletion,
                    )
                },
            )
        }

        SettingsGroup(title = "Motion & Animations") {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 12.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(
                        text = "Animation Speed",
                        style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Medium),
                        color = Color.White,
                    )
                    Text(
                        text = display.animationSpeed.subtitle,
                        style = MaterialTheme.typography.bodyMedium,
                        color = Color.White.copy(alpha = 0.65f),
                    )
                }

                PureBlackSegmentedBar(
                    options = AnimationSpeedLevel.entries,
                    selectedOption = display.animationSpeed,
                    optionLabel = { it.title },
                    onSelect = onSelectAnimationSpeed,
                )
            }
            HubRowDivider()
            SettingGroupItem(
                title = "Chat Switching Animation",
                subtitle = "Cinematic animated transition when switching between conversations",
                trailing = {
                    HapticSwitch(
                        checked = display.enableChatSwitchAnimation,
                        onCheckedChange = onToggleChatSwitchAnimation,
                    )
                },
            )
        }
    }
}

/**
 * Shared HorizontalPager of live specimen cards with top-edge-faded title footers
 * paired with a spring-animated #000000 segmented tab strip directly underneath.
 */
@Composable
private fun <T> TabbedPreviewDeck(
    options: List<T>,
    selectedOption: T,
    tabLabel: (T) -> String,
    cardTitle: (T) -> String,
    cardSubtitle: (T) -> String,
    onSelect: (T) -> Unit,
    previewContent: @Composable BoxScope.(T) -> Unit,
) {
    val selectedIndex = options.indexOf(selectedOption).coerceAtLeast(0)
    val pagerState = rememberPagerState(initialPage = selectedIndex, pageCount = { options.size })
    val scope = rememberCoroutineScope()
    val haptics = rememberPremiumHaptics()

    LaunchedEffect(selectedIndex) {
        if (pagerState.currentPage != selectedIndex && !pagerState.isScrollInProgress) {
            pagerState.animateScrollToPage(selectedIndex)
        }
    }

    LaunchedEffect(pagerState) {
        snapshotFlow { pagerState.settledPage }
            .distinctUntilChanged()
            .collect { page ->
                val item = options.getOrNull(page) ?: return@collect
                if (item != selectedOption) {
                    onSelect(item)
                }
            }
    }

    Column(
        modifier = Modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        HorizontalPager(
            state = pagerState,
            contentPadding = PaddingValues(horizontal = 24.dp),
            pageSpacing = 12.dp,
            modifier = Modifier.fillMaxWidth(),
        ) { page ->
            val option = options[page]
            val isSelected = option == selectedOption
            val cardAlpha by animateFloatAsState(
                targetValue = if (isSelected) 1f else 0.56f,
                animationSpec = tween(200),
                label = "deck_card_alpha",
            )
            val cardScale by animateFloatAsState(
                targetValue = if (isSelected) 1f else 0.97f,
                animationSpec = tween(200),
                label = "deck_card_scale",
            )

            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .graphicsLayer {
                        alpha = cardAlpha
                        scaleX = cardScale
                        scaleY = cardScale
                    }
                    .clip(DisplayCardShape)
                    .background(Color(0xFF000000))
                    .border(
                        width = if (isSelected) 1.dp else 0.5.dp,
                        brush = if (isSelected) LiquidGlassTokens.SpecularBorderBrush else LiquidGlassTokens.SpecularBorderSubtle,
                        shape = DisplayCardShape,
                    )
                    .clickable {
                        haptics.perform(HapticPattern.Pop)
                        scope.launch { pagerState.animateScrollToPage(page) }
                        onSelect(option)
                    },
            ) {
                Column(modifier = Modifier.fillMaxWidth()) {
                    // Preview canvas
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(132.dp)
                            .background(Color(0xFF000000))
                            .padding(start = 12.dp, end = 12.dp, top = 12.dp, bottom = 28.dp),
                        content = { previewContent(option) },
                    )
                    // Reserve space for overlapped footer below
                    Spacer(modifier = Modifier.height(34.dp))
                }

                // Title footer overlapping the preview bottom with top-edge fade
                Row(
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .fillMaxWidth()
                        .background(
                            Brush.verticalGradient(
                                colorStops = arrayOf(
                                    0.0f to Color.Transparent,
                                    0.32f to Color(0xFF000000).copy(alpha = 0.78f),
                                    0.58f to Color(0xFF000000),
                                    1.0f to Color(0xFF000000),
                                )
                            )
                        )
                        .padding(start = 14.dp, end = 14.dp, top = 28.dp, bottom = 12.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(modifier = Modifier.weight(1f).padding(end = 10.dp)) {
                        Text(
                            text = cardTitle(option),
                            style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.Bold),
                            color = Color.White,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = cardSubtitle(option),
                            style = MaterialTheme.typography.bodySmall,
                            color = Color.White.copy(alpha = 0.70f),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    Box(
                        modifier = Modifier
                            .size(20.dp)
                            .clip(RoundedCornerShape(6.dp))
                            .background(if (isSelected) Color.White else Color(0xFF000000))
                            .border(
                                0.75.dp,
                                if (isSelected) Color.White else Color.White.copy(alpha = 0.25f),
                                RoundedCornerShape(6.dp),
                            ),
                        contentAlignment = Alignment.Center,
                    ) {
                        if (isSelected) {
                            Icon(
                                imageVector = Icons.Rounded.Check,
                                contentDescription = null,
                                tint = Color(0xFF000000),
                                modifier = Modifier.size(13.dp),
                            )
                        }
                    }
                }
            }
        }

        // Tabs positioned directly underneath the preview cards
        PureBlackSegmentedBar(
            options = options,
            selectedOption = selectedOption,
            optionLabel = tabLabel,
            onSelect = { item ->
                val idx = options.indexOf(item).coerceAtLeast(0)
                scope.launch { pagerState.animateScrollToPage(idx) }
                onSelect(item)
            },
            modifier = Modifier.padding(horizontal = 16.dp),
        )
    }
}

@Composable
private fun MaterialModeDeck(
    activeTier: SurfaceTier,
    isBubbleDeck: Boolean,
    display: DisplaySetting,
    onTierSelected: (SurfaceTier) -> Unit,
) {
    val effAlpha = if (isBubbleDeck && !display.linkUiAndBubbleStyle) display.chatBubbleAlpha else display.glassAlpha
    val effSpec = if (isBubbleDeck && !display.linkUiAndBubbleStyle) display.bubbleSpecularIntensity else display.glassSpecularIntensity

    TabbedPreviewDeck(
        options = SurfaceTier.entries,
        selectedOption = activeTier,
        tabLabel = { it.tabLabel },
        cardTitle = { it.title },
        cardSubtitle = { it.desc },
        onSelect = onTierSelected,
    ) { tier ->
        val showBackdrop = tier != SurfaceTier.OLED
        if (showBackdrop && !display.globalBackground.isNullOrBlank()) {
            AsyncImage(
                model = display.globalBackground,
                contentDescription = null,
                modifier = Modifier.fillMaxSize(),
                contentScale = ContentScale.Crop,
            )
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(Color.Black.copy(alpha = 0.44f)),
            )
        } else if (showBackdrop) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(
                        Brush.verticalGradient(
                            listOf(
                                Color(0xFF0D1122),
                                Color(0xFF150E20),
                                Color(0xFF000000),
                            )
                        )
                    ),
            )
        }

        if (!isBubbleDeck) {
            Column(
                modifier = Modifier.fillMaxSize(),
                verticalArrangement = Arrangement.SpaceBetween,
            ) {
                PreviewChromeBar(
                    tier = tier,
                    alpha = effAlpha,
                    specular = effSpec,
                    chromatic = display.chromaticDispersionEnabled,
                    onClick = null,
                ) {
                    Text(
                        text = "Top & Composer",
                        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold),
                        color = Color.White,
                    )
                    Text(
                        text = when (tier) {
                            SurfaceTier.LIQUID -> "AGSL Shader"
                            SurfaceTier.FROSTED -> "60fps Blur"
                            SurfaceTier.OLED -> "#000000"
                        },
                        style = MaterialTheme.typography.labelSmall,
                        color = Color.White.copy(alpha = 0.72f),
                    )
                }

                PreviewChromeBar(
                    tier = tier,
                    alpha = effAlpha,
                    specular = effSpec,
                    chromatic = display.chromaticDispersionEnabled,
                    onClick = null,
                ) {
                    Text(
                        text = "Floating sheet & drawer",
                        style = MaterialTheme.typography.labelMedium,
                        color = Color.White.copy(alpha = 0.88f),
                    )
                }
            }
        } else {
            val previewInterface = when (tier) {
                SurfaceTier.LIQUID -> InterfaceStyle.GLASS
                SurfaceTier.FROSTED -> InterfaceStyle.FROSTED
                SurfaceTier.OLED -> InterfaceStyle.OLED
            }
            Column(
                modifier = Modifier.fillMaxSize(),
                verticalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterVertically),
            ) {
                PreviewBubblePill(
                    text = "\"Step closer...\" she whispered softly.",
                    isUser = false,
                    bubbleStyle = previewInterface,
                    messageStyle = display.chatMessageStyle,
                    alpha = effAlpha,
                    specular = effSpec,
                    modifier = Modifier.align(Alignment.Start),
                )
                PreviewBubblePill(
                    text = "*I took a breath and stepped forward.*",
                    isUser = true,
                    bubbleStyle = previewInterface,
                    messageStyle = display.chatMessageStyle,
                    alpha = effAlpha,
                    specular = effSpec,
                    modifier = Modifier.align(Alignment.End),
                )
            }
        }
    }
}

@Composable
private fun BubbleStyleDeck(
    activeStyle: ChatMessageStyle,
    display: DisplaySetting,
    onStyleSelected: (ChatMessageStyle) -> Unit,
) {
    val bubbleInterface = display.resolvedBubbleStyle
    val effAlpha = if (display.linkUiAndBubbleStyle) display.glassAlpha else display.chatBubbleAlpha
    val effSpec = if (display.linkUiAndBubbleStyle) display.glassSpecularIntensity else display.bubbleSpecularIntensity

    TabbedPreviewDeck(
        options = ChatMessageStyle.entries,
        selectedOption = activeStyle,
        tabLabel = { style ->
            when (style) {
                ChatMessageStyle.BUBBLES -> "Bubbles"
                ChatMessageStyle.MESSENGER -> "Messenger"
                ChatMessageStyle.TRANSPARENT_BOTTOM_BLUR -> "Immersive"
            }
        },
        cardTitle = { it.displayName },
        cardSubtitle = { it.description },
        onSelect = onStyleSelected,
    ) { style ->
        val showBackdrop = bubbleInterface != InterfaceStyle.OLED || style == ChatMessageStyle.TRANSPARENT_BOTTOM_BLUR
        if (showBackdrop && !display.globalBackground.isNullOrBlank()) {
            AsyncImage(
                model = display.globalBackground,
                contentDescription = null,
                modifier = Modifier.fillMaxSize(),
                contentScale = ContentScale.Crop,
            )
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(Color.Black.copy(alpha = 0.44f)),
            )
        } else if (showBackdrop) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(
                        Brush.verticalGradient(
                            listOf(
                                Color(0xFF0D1122),
                                Color(0xFF150E20),
                                Color(0xFF000000),
                            )
                        )
                    ),
            )
        }

        Column(
            modifier = Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterVertically),
        ) {
            when (style) {
                ChatMessageStyle.BUBBLES -> {
                    PreviewBubblePill(
                        text = "\"Soft glass frames each reply.\"",
                        isUser = false,
                        bubbleStyle = bubbleInterface,
                        messageStyle = style,
                        alpha = effAlpha,
                        specular = effSpec,
                        modifier = Modifier.align(Alignment.Start),
                    )
                    PreviewBubblePill(
                        text = "*Balanced edge highlight & depth.*",
                        isUser = true,
                        bubbleStyle = bubbleInterface,
                        messageStyle = style,
                        alpha = effAlpha,
                        specular = effSpec,
                        modifier = Modifier.align(Alignment.End),
                    )
                }

                ChatMessageStyle.MESSENGER -> {
                    Row(
                        modifier = Modifier.align(Alignment.Start),
                        verticalAlignment = Alignment.Bottom,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        Box(
                            modifier = Modifier
                                .size(15.dp)
                                .clip(CircleShape)
                                .background(
                                    Brush.linearGradient(
                                        listOf(Color(0xFFA5B4FC), Color(0xFFF472B6))
                                    )
                                )
                                .border(0.5.dp, Color.White.copy(alpha = 0.45f), CircleShape),
                        )
                        PreviewBubblePill(
                            text = "\"Close together, texting style.\"",
                            isUser = false,
                            bubbleStyle = bubbleInterface,
                            messageStyle = style,
                            alpha = effAlpha,
                            specular = effSpec,
                        )
                    }
                    PreviewBubblePill(
                        text = "*Sharp corner tail on sender side.*",
                        isUser = true,
                        bubbleStyle = bubbleInterface,
                        messageStyle = style,
                        alpha = effAlpha,
                        specular = effSpec,
                        modifier = Modifier.align(Alignment.End),
                    )
                }

                ChatMessageStyle.TRANSPARENT_BOTTOM_BLUR -> {
                    PreviewBubblePill(
                        text = "\"No card border around dialogue.\"",
                        isUser = false,
                        bubbleStyle = bubbleInterface,
                        messageStyle = style,
                        alpha = effAlpha,
                        specular = effSpec,
                        modifier = Modifier.align(Alignment.Start),
                    )
                    PreviewBubblePill(
                        text = "*Pure story immersion over blur.*",
                        isUser = true,
                        bubbleStyle = bubbleInterface,
                        messageStyle = style,
                        alpha = effAlpha,
                        specular = effSpec,
                        modifier = Modifier.align(Alignment.End),
                    )
                }
            }
        }
    }
}

/**
 * Pure #000000 segmented control with a gliding specular-bordered #000000 pill.
 */
@Composable
private fun <T> PureBlackSegmentedBar(
    options: List<T>,
    selectedOption: T,
    optionLabel: (T) -> String,
    onSelect: (T) -> Unit,
    modifier: Modifier = Modifier,
) {
    if (options.isEmpty()) return
    val haptics = rememberPremiumHaptics()
    val safeIndex = options.indexOf(selectedOption).coerceIn(0, options.lastIndex)

    BoxWithConstraints(
        modifier = modifier
            .fillMaxWidth()
            .height(42.dp)
            .clip(DisplayInnerShape)
            .background(Color(0xFF000000))
            .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, DisplayInnerShape)
            .padding(3.dp),
    ) {
        val tabWidth = maxWidth / options.size
        val thumbOffset by animateDpAsState(
            targetValue = tabWidth * safeIndex,
            animationSpec = spring(dampingRatio = 0.84f, stiffness = 240f),
            label = "pure_black_tab_offset",
        )

        Box(
            modifier = Modifier
                .offset { IntOffset(thumbOffset.roundToPx(), 0) }
                .width(tabWidth)
                .fillMaxHeight()
                .clip(DisplayTabThumbShape)
                .background(Color(0xFF000000))
                .border(1.dp, LiquidGlassTokens.SpecularBorderBrush, DisplayTabThumbShape),
        )

        Row(modifier = Modifier.fillMaxSize()) {
            options.forEach { option ->
                val selected = option == selectedOption
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .clip(DisplayTabThumbShape)
                        .clickable(
                            interactionSource = remember { MutableInteractionSource() },
                            indication = null,
                        ) {
                            haptics.perform(HapticPattern.Pop)
                            onSelect(option)
                        },
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = optionLabel(option),
                        style = MaterialTheme.typography.labelLarge.copy(
                            fontWeight = if (selected) FontWeight.Bold else FontWeight.SemiBold,
                        ),
                        color = if (selected) Color.White else Color.White.copy(alpha = 0.65f),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}

@Composable
private fun PreviewChromeBar(
    tier: SurfaceTier,
    alpha: Float,
    specular: Float,
    chromatic: Boolean,
    onClick: (() -> Unit)?,
    content: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit,
) {
    val bgColor = when (tier) {
        SurfaceTier.OLED -> Color(0xFF000000)
        SurfaceTier.FROSTED -> Color(0xFF000000).copy(alpha = maxOf(0.45f, alpha * 0.72f))
        SurfaceTier.LIQUID -> Color(0xFF000000).copy(alpha = maxOf(0.14f, alpha * 0.45f))
    }
    val borderBrush = when {
        tier == SurfaceTier.OLED -> LiquidGlassTokens.SpecularBorderSubtle
        tier == SurfaceTier.LIQUID && chromatic -> Brush.horizontalGradient(
            listOf(
                Color(0xFF60A5FA).copy(alpha = 0.55f),
                Color.White.copy(alpha = 0.40f),
                Color(0xFFF472B6).copy(alpha = 0.55f),
            )
        )
        tier == SurfaceTier.LIQUID -> Brush.verticalGradient(
            listOf(
                Color.White.copy(alpha = (0.20f + specular * 0.30f).coerceIn(0f, 0.55f)),
                Color.White.copy(alpha = 0.06f),
                Color.Transparent,
            )
        )
        else -> LiquidGlassTokens.SpecularBorderSubtle
    }

    Surface(
        shape = DisplayInnerShape,
        color = bgColor,
        border = BorderStroke(if (tier == SurfaceTier.LIQUID) 0.75.dp else 0.5.dp, borderBrush),
        modifier = Modifier
            .fillMaxWidth()
            .then(
                if (onClick != null) {
                    Modifier.clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                        onClick = onClick,
                    )
                } else {
                    Modifier
                }
            ),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 10.dp, vertical = 7.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
            content = content,
        )
    }
}

@Composable
private fun PreviewBubblePill(
    text: String,
    isUser: Boolean,
    bubbleStyle: InterfaceStyle,
    messageStyle: ChatMessageStyle,
    alpha: Float,
    specular: Float,
    modifier: Modifier = Modifier,
) {
    val bubbleShape = when (messageStyle) {
        ChatMessageStyle.MESSENGER -> RoundedCornerShape(
            topStart = 12.dp,
            topEnd = 12.dp,
            bottomStart = if (isUser) 12.dp else 4.dp,
            bottomEnd = if (isUser) 4.dp else 12.dp,
        )
        else -> RoundedCornerShape(12.dp)
    }
    val isTransparent = messageStyle == ChatMessageStyle.TRANSPARENT_BOTTOM_BLUR
    val bgColor = when {
        isTransparent -> Color.Transparent
        bubbleStyle == InterfaceStyle.OLED -> Color(0xFF000000)
        bubbleStyle == InterfaceStyle.FROSTED -> Color(0xFF000000).copy(alpha = maxOf(0.46f, alpha * 0.75f))
        else -> Color(0xFF000000).copy(alpha = maxOf(0.22f, alpha))
    }
    val borderStroke = if (isTransparent) {
        null
    } else if (bubbleStyle == InterfaceStyle.GLASS && specular > 0f) {
        BorderStroke(
            0.5.dp,
            Brush.verticalGradient(
                listOf(
                    Color.White.copy(alpha = (0.18f + specular * 0.28f).coerceIn(0f, 0.50f)),
                    Color.White.copy(alpha = 0.06f),
                    Color.Transparent,
                )
            ),
        )
    } else {
        BorderStroke(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle)
    }

    Surface(
        shape = bubbleShape,
        color = bgColor,
        border = borderStroke,
        modifier = modifier.widthIn(max = 260.dp),
    ) {
        Text(
            text = text,
            style = MaterialTheme.typography.labelMedium.copy(fontSize = 11.5.sp),
            color = if (isUser && isTransparent) Color.White.copy(alpha = 0.78f) else Color.White,
            modifier = Modifier.padding(
                horizontal = if (isTransparent) 4.dp else 10.dp,
                vertical = if (isTransparent) 2.dp else 6.dp,
            ),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun PureOledInfoCard(
    title: String,
    body: String,
) {
    SettingsGroup(title = "") {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Text(
                text = title,
                style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.Bold),
                color = Color.White,
            )
            Text(
                text = body,
                style = MaterialTheme.typography.bodySmall,
                color = Color.White.copy(alpha = 0.70f),
            )
        }
    }
}

@Composable
private fun DisplaySliderItem(
    label: String,
    valueText: String,
    value: Float,
    valueRange: ClosedFloatingPointRange<Float> = 0f..1f,
    isInteger: Boolean = false,
    onValueChange: (Float) -> Unit,
    onFinished: () -> Unit,
) {
    val haptics = rememberPremiumHaptics()
    DomChatSlider(
        value = value,
        onValueChange = { next ->
            val prevKey = if (isInteger) value.roundToInt() else (value * 100f).roundToInt()
            val nextKey = if (isInteger) next.roundToInt() else (next * 100f).roundToInt()
            if (nextKey != prevKey) {
                haptics.perform(HapticPattern.Tick)
            }
            onValueChange(next)
        },
        onValueChangeFinished = onFinished,
        valueRange = valueRange,
        steps = 0,
        label = label,
        valueText = valueText,
        modifier = Modifier.padding(vertical = 2.dp),
    )
}

@Composable
private fun TintColorTriggerRow(
    title: String,
    subtitle: String,
    colorLong: Long,
    onClick: () -> Unit,
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(modifier = Modifier.weight(1f).padding(end = 12.dp)) {
            Text(
                text = title,
                style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.Medium),
                color = Color.White,
            )
            Text(
                text = subtitle,
                style = MaterialTheme.typography.bodySmall,
                color = Color.White.copy(alpha = 0.65f),
            )
        }
        Row(
            modifier = Modifier
                .wrapContentWidth()
                .clip(RoundedCornerShape(8.dp))
                .background(Color(0xFF000000))
                .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(8.dp))
                .clickable(onClick = onClick)
                .padding(horizontal = 10.dp, vertical = 6.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(
                modifier = Modifier
                    .size(20.dp)
                    .clip(RoundedCornerShape(5.dp))
                    .background(Color(colorLong))
                    .border(0.5.dp, Color.White.copy(alpha = 0.28f), RoundedCornerShape(5.dp)),
            )
            Text(
                text = "Pick color",
                style = MaterialTheme.typography.labelMedium,
                color = Color.White.copy(alpha = 0.90f),
            )
            Icon(
                imageVector = Icons.Rounded.Edit,
                contentDescription = null,
                modifier = Modifier.size(16.dp),
                tint = Color.White.copy(alpha = 0.72f),
            )
        }
    }
}

private fun LiquidGlassMode.toSurfaceTier(): SurfaceTier = when (this) {
    LiquidGlassMode.OLED -> SurfaceTier.OLED
    LiquidGlassMode.SOFT_FROSTED -> SurfaceTier.FROSTED
    LiquidGlassMode.BALANCED_BLEND,
    LiquidGlassMode.FULL_WATER_LENS -> SurfaceTier.LIQUID
}

private fun InterfaceStyle.toSurfaceTier(): SurfaceTier = when (this) {
    InterfaceStyle.OLED -> SurfaceTier.OLED
    InterfaceStyle.FROSTED -> SurfaceTier.FROSTED
    InterfaceStyle.GLASS -> SurfaceTier.LIQUID
}

private fun summarizeSurface(display: DisplaySetting): String = when (display.liquidGlassMode) {
    LiquidGlassMode.OLED -> "Pure OLED · #000000"
    LiquidGlassMode.SOFT_FROSTED -> "Frosted Glass · ${(display.glassAlpha * 100).roundToInt()}% · ${display.glassBlur.roundToInt()} dp"
    LiquidGlassMode.BALANCED_BLEND,
    LiquidGlassMode.FULL_WATER_LENS -> "Liquid Glass · ${(display.glassAlpha * 100).roundToInt()}% · ${display.glassBlur.roundToInt()} dp"
}

private fun summarizeBubbles(display: DisplaySetting): String {
    val styleLabel = when (display.chatMessageStyle) {
        ChatMessageStyle.BUBBLES -> "Liquid Bubbles"
        ChatMessageStyle.MESSENGER -> "Messenger"
        ChatMessageStyle.TRANSPARENT_BOTTOM_BLUR -> "Immersive"
    }
    val tierLabel = when (display.resolvedBubbleStyle) {
        InterfaceStyle.GLASS -> "Liquid Glass"
        InterfaceStyle.FROSTED -> "Frosted Glass"
        InterfaceStyle.OLED -> "Pure OLED"
    }
    return if (display.linkUiAndBubbleStyle) {
        "$styleLabel · Linked ($tierLabel)"
    } else {
        "$styleLabel · $tierLabel"
    }
}

private fun summarizeWallpaper(display: DisplaySetting): String {
    if (display.globalBackground.isNullOrBlank()) return "Pure OLED canvas"
    return "${(display.globalBackgroundDim * 100).roundToInt()}% dim · ${display.globalBackgroundBlur.roundToInt()} dp blur"
}

private fun summarizeMotion(display: DisplaySetting, createNewChat: Boolean): String {
    val startLabel = if (createNewChat) "New chat on start" else "Resume last chat"
    return "${display.animationSpeed.title} motion · $startLabel"
}
