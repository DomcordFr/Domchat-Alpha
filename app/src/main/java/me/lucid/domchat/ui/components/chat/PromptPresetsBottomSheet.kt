package me.lucid.domchat.ui.components.chat

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import me.lucid.domchat.Screen
import me.lucid.domchat.data.datastore.Settings
import me.lucid.domchat.data.datastore.SettingsStore
import me.lucid.domchat.data.datastore.getActiveChatPreset
import me.lucid.domchat.data.datastore.normalizeChatPresets
import me.lucid.domchat.data.model.ChatPreset
import me.lucid.domchat.data.model.Conversation
import me.lucid.domchat.data.model.PresetBlockPosition
import me.lucid.domchat.data.model.PresetBlockRole
import me.lucid.domchat.data.model.PresetPromptBlock
import me.lucid.domchat.data.model.StandardPresetMarkers
import me.lucid.domchat.ui.components.ui.HapticSwitch
import me.lucid.domchat.ui.context.LocalNavController
import me.lucid.domchat.ui.hooks.HapticPattern
import me.lucid.domchat.ui.hooks.rememberPremiumHaptics
import me.lucid.domchat.ui.theme.LiquidGlassTokens
import org.koin.compose.koinInject
import java.util.Locale

/**
 * Debloated Liquid Glass chat popover for switching active presets and toggling
 * individual prompt blocks in the active preset. Tapping `+` opens full management
 * in [Screen.SettingPresets].
 */
@Composable
fun PromptPresetsBottomSheet(
    settings: Settings,
    conversation: Conversation,
    onUpdateConversation: (Conversation) -> Unit,
    onDismissRequest: () -> Unit,
) {
    val settingsStore: SettingsStore = koinInject()
    val navController = LocalNavController.current
    val scope = rememberCoroutineScope()
    val haptics = rememberPremiumHaptics()

    val normalizedDisplay = remember(settings.displaySetting) {
        settings.displaySetting.normalizeChatPresets()
    }
    val allPresets = normalizedDisplay.chatPresets
    val activePreset = normalizedDisplay.getActiveChatPreset(conversation.activeChatPresetId)
    val activeBlocks = activePreset?.prompts.orEmpty()
    val presetRegexes = activePreset?.regexes.orEmpty()
    val globalRegexes = normalizedDisplay.globalRegexes
    var selectedTab by remember { mutableIntStateOf(0) } // 0 = Presets, 1 = Prompts & Regexes

    fun activatePreset(presetId: String?) {
        haptics.perform(HapticPattern.Pop)
        if (conversation.activeChatPresetId != null) {
            onUpdateConversation(conversation.copy(activeChatPresetId = null))
        }
        scope.launch {
            settingsStore.update { cur ->
                val disp = cur.displaySetting.normalizeChatPresets()
                cur.copy(displaySetting = disp.copy(activeChatPresetId = presetId))
            }
        }
    }

    fun toggleBlock(blockIdentifier: String, enabled: Boolean) {
        val current = activePreset ?: return
        haptics.perform(HapticPattern.Pop)
        val updatedPreset = current.copy(
            prompts = current.prompts.map { block ->
                if (block.identifier == blockIdentifier) block.copy(enabled = enabled) else block
            },
            updatedAt = System.currentTimeMillis(),
        )
        scope.launch {
            settingsStore.update { cur ->
                val disp = cur.displaySetting.normalizeChatPresets()
                cur.copy(
                    displaySetting = disp.copy(
                        chatPresets = disp.chatPresets.map { if (it.id == updatedPreset.id) updatedPreset else it }
                    )
                )
            }
        }
    }

    fun togglePresetRegex(ruleId: String, enabled: Boolean) {
        val current = activePreset ?: return
        haptics.perform(HapticPattern.Pop)
        val updatedPreset = current.copy(
            regexes = current.regexes.map { rule ->
                if (rule.id == ruleId) rule.copy(enabled = enabled) else rule
            },
            updatedAt = System.currentTimeMillis(),
        )
        scope.launch {
            settingsStore.update { cur ->
                val disp = cur.displaySetting.normalizeChatPresets()
                cur.copy(
                    displaySetting = disp.copy(
                        chatPresets = disp.chatPresets.map { if (it.id == updatedPreset.id) updatedPreset else it }
                    )
                )
            }
        }
    }

    fun toggleGlobalRegex(ruleId: String, enabled: Boolean) {
        haptics.perform(HapticPattern.Pop)
        scope.launch {
            settingsStore.update { cur ->
                val disp = cur.displaySetting.normalizeChatPresets()
                cur.copy(
                    displaySetting = disp.copy(
                        globalRegexes = disp.globalRegexes.map { rule ->
                            if (rule.id == ruleId) rule.copy(enabled = enabled) else rule
                        }
                    )
                )
            }
        }
    }

    DomChatInWindowBottomSheet(
        onDismissRequest = onDismissRequest,
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp)
                .padding(bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            DomChatSheetHeader(
                title = "Prompt Presets",
                subtitle = "Active: ${activePreset?.name ?: "Default"}",
                actions = {
                    IconButton(
                        onClick = {
                            haptics.perform(HapticPattern.Pop)
                            onDismissRequest()
                            navController.navigate(Screen.SettingPresets)
                        }
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Add,
                            contentDescription = "Manage Prompt Presets",
                            tint = Color.White,
                        )
                    }
                },
                onCloseClick = onDismissRequest,
            )

            // Two-tab monochrome segmented control
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(12.dp))
                    .background(Color.White.copy(alpha = 0.05f))
                    .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(12.dp))
                    .padding(3.dp),
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                val tabs = listOf(
                    "Presets",
                    if (activeBlocks.isNotEmpty()) "Prompts (${activeBlocks.count { it.enabled }})" else "Prompts",
                )
                tabs.forEachIndexed { idx, label ->
                    val isSelected = selectedTab == idx
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(9.dp))
                            .background(if (isSelected) Color(0xFF000000) else Color.Transparent)
                            .then(
                                if (isSelected) {
                                    Modifier.border(0.5.dp, LiquidGlassTokens.SpecularBorderBrush, RoundedCornerShape(9.dp))
                                } else {
                                    Modifier
                                }
                            )
                            .clickable {
                                haptics.perform(HapticPattern.Pop)
                                selectedTab = idx
                            }
                            .padding(vertical = 8.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            text = label,
                            fontSize = 12.5.sp,
                            fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Medium,
                            color = if (isSelected) Color.White else Color.White.copy(alpha = 0.6f),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }

            AnimatedContent(
                targetState = selectedTab,
                transitionSpec = { fadeIn(tween(150)) togetherWith fadeOut(tween(110)) },
                label = "preset_popover_tab",
            ) { tab ->
                if (tab == 0) {
                    LazyColumn(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(max = 360.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                        contentPadding = PaddingValues(bottom = 4.dp),
                    ) {
                        item(key = "__default__") {
                            PopoverPresetCard(
                                name = "Default",
                                subtitle = "Built-in character & chat layout",
                                showStBadge = false,
                                isActive = activePreset == null,
                                onClick = { activatePreset(null) },
                            )
                        }
                        items(items = allPresets, key = { it.id }) { preset ->
                            PopoverPresetCard(
                                name = preset.name,
                                subtitle = formatPresetCompactMeta(preset),
                                showStBadge = preset.isImportedFromST,
                                isActive = activePreset?.id == preset.id,
                                onClick = { activatePreset(preset.id) },
                            )
                        }
                        if (allPresets.isEmpty()) {
                            item(key = "__empty_hint__") {
                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(14.dp))
                                        .background(Color.White.copy(alpha = 0.04f))
                                        .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(14.dp))
                                        .clickable {
                                            haptics.perform(HapticPattern.Pop)
                                            onDismissRequest()
                                            navController.navigate(Screen.SettingPresets)
                                        }
                                        .padding(14.dp),
                                ) {
                                    Text(
                                        text = "Tap + above to create a preset or import a SillyTavern .json file.",
                                        fontSize = 12.sp,
                                        color = Color.White.copy(alpha = 0.62f),
                                    )
                                }
                            }
                        }
                    }
                } else {
                    val hasAnyToggles = activeBlocks.isNotEmpty() || presetRegexes.isNotEmpty() || globalRegexes.isNotEmpty()
                    if (!hasAnyToggles) {
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(16.dp))
                                .background(Color.White.copy(alpha = 0.04f))
                                .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(16.dp))
                                .padding(16.dp),
                        ) {
                            Text(
                                text = "Using Default layout. Switch to a preset or tap + to create or import presets and SillyTavern regex scripts.",
                                fontSize = 12.5.sp,
                                color = Color.White.copy(alpha = 0.65f),
                                lineHeight = 18.sp,
                            )
                        }
                    } else {
                        LazyColumn(
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(max = 360.dp),
                            verticalArrangement = Arrangement.spacedBy(7.dp),
                            contentPadding = PaddingValues(bottom = 4.dp),
                        ) {
                            items(items = activeBlocks, key = { "blk:${it.identifier}" }) { block ->
                                PopoverPromptToggleRow(
                                    block = block,
                                    onToggle = { enabled -> toggleBlock(block.identifier, enabled) },
                                )
                            }
                            if (presetRegexes.isNotEmpty() || globalRegexes.isNotEmpty()) {
                                item(key = "__regex_header__") {
                                    Text(
                                        text = "REGEX SCRIPTS",
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        letterSpacing = 0.6.sp,
                                        color = Color.White.copy(alpha = 0.54f),
                                        modifier = Modifier.padding(start = 4.dp, top = if (activeBlocks.isNotEmpty()) 6.dp else 0.dp),
                                    )
                                }
                                items(items = presetRegexes, key = { "prx:${it.id}" }) { rule ->
                                    PopoverRegexToggleRow(
                                        title = rule.scriptName.ifBlank { "Preset Regex" },
                                        badge = "Preset",
                                        subtitle = rule.findRegex.ifBlank { "Empty pattern" },
                                        checked = rule.enabled,
                                        onToggle = { enabled -> togglePresetRegex(rule.id, enabled) },
                                    )
                                }
                                items(items = globalRegexes, key = { "grx:${it.id}" }) { rule ->
                                    PopoverRegexToggleRow(
                                        title = rule.scriptName.ifBlank { "Global Regex" },
                                        badge = "Global",
                                        subtitle = rule.findRegex.ifBlank { "Empty pattern" },
                                        checked = rule.enabled,
                                        onToggle = { enabled -> toggleGlobalRegex(rule.id, enabled) },
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun PopoverPresetCard(
    name: String,
    subtitle: String,
    showStBadge: Boolean,
    isActive: Boolean,
    onClick: () -> Unit,
) {
    val shape = RoundedCornerShape(16.dp)
    Surface(
        onClick = onClick,
        shape = shape,
        color = if (isActive) Color.White.copy(alpha = 0.10f) else Color.White.copy(alpha = 0.04f),
        border = BorderStroke(
            width = if (isActive) 0.75.dp else 0.5.dp,
            brush = if (isActive) LiquidGlassTokens.SpecularBorderBrush else LiquidGlassTokens.SpecularBorderSubtle,
        ),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 13.dp, vertical = 11.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Text(
                        text = name,
                        fontSize = 13.5.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Color.White,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    if (showStBadge) {
                        PresetMiniTag("ST")
                    }
                }
                Spacer(Modifier.height(2.dp))
                Text(
                    text = subtitle,
                    fontSize = 11.5.sp,
                    color = Color.White.copy(alpha = 0.56f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            Spacer(Modifier.width(10.dp))
            Box(
                modifier = Modifier
                    .clip(RoundedCornerShape(999.dp))
                    .background(if (isActive) Color.White.copy(alpha = 0.18f) else Color.White.copy(alpha = 0.06f))
                    .border(
                        0.5.dp,
                        if (isActive) LiquidGlassTokens.SpecularBorderBrush else LiquidGlassTokens.SpecularBorderSubtle,
                        RoundedCornerShape(999.dp),
                    )
                    .padding(horizontal = 11.dp, vertical = 5.dp),
            ) {
                Text(
                    text = if (isActive) "Active" else "Use",
                    fontSize = 11.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Color.White,
                )
            }
        }
    }
}

@Composable
private fun PopoverPromptToggleRow(
    block: PresetPromptBlock,
    onToggle: (Boolean) -> Unit,
) {
    val isCoreHistory = block.identifier == StandardPresetMarkers.CHAT_HISTORY
    val shape = RoundedCornerShape(14.dp)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(Color.White.copy(alpha = 0.04f))
            .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, shape)
            .padding(horizontal = 12.dp, vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Row(
            modifier = Modifier.weight(1f),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            PresetMiniTag(presetBlockTagLabel(block))
            Text(
                text = block.name,
                fontSize = 13.sp,
                fontWeight = FontWeight.Medium,
                color = if (block.enabled) Color.White else Color.White.copy(alpha = 0.5f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        Spacer(Modifier.width(8.dp))
        if (isCoreHistory) {
            PresetMiniTag("Core")
        } else {
            HapticSwitch(
                checked = block.enabled,
                onCheckedChange = onToggle,
            )
        }
    }
}

@Composable
internal fun PresetMiniTag(text: String) {
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(6.dp))
            .background(Color.White.copy(alpha = 0.08f))
            .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(6.dp))
            .padding(horizontal = 6.dp, vertical = 2.dp),
    ) {
        Text(
            text = text,
            fontSize = 10.sp,
            fontWeight = FontWeight.Bold,
            color = Color.White.copy(alpha = 0.88f),
            maxLines = 1,
        )
    }
}

@Composable
private fun PopoverRegexToggleRow(
    title: String,
    badge: String,
    subtitle: String,
    checked: Boolean,
    onToggle: (Boolean) -> Unit,
) {
    val shape = RoundedCornerShape(14.dp)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(Color.White.copy(alpha = 0.04f))
            .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, shape)
            .padding(horizontal = 12.dp, vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Row(
            modifier = Modifier.weight(1f),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            PresetMiniTag(badge)
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = title,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                    color = if (checked) Color.White else Color.White.copy(alpha = 0.5f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    text = subtitle,
                    fontSize = 11.sp,
                    color = Color.White.copy(alpha = 0.48f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        Spacer(Modifier.width(8.dp))
        HapticSwitch(
            checked = checked,
            onCheckedChange = onToggle,
        )
    }
}

internal fun presetBlockTagLabel(block: PresetPromptBlock): String = when {
    block.marker -> when (block.identifier) {
        StandardPresetMarkers.WORLD_INFO_BEFORE, StandardPresetMarkers.WORLD_INFO_AFTER -> "WI"
        StandardPresetMarkers.CHAT_HISTORY -> "CHAT"
        else -> "MARKER"
    }
    block.injectionPosition == PresetBlockPosition.IN_CHAT_DEPTH -> "@${block.injectionDepth}"
    block.identifier == StandardPresetMarkers.JAILBREAK -> "POST"
    block.role == PresetBlockRole.USER -> "USR"
    block.role == PresetBlockRole.ASSISTANT -> "AST"
    else -> "SYS"
}

internal fun formatPresetCompactMeta(preset: ChatPreset): String {
    val parts = mutableListOf<String>()
    if (preset.samplers.enabled) {
        preset.samplers.temperature?.let {
            parts += "T ${String.format(Locale.US, "%.2f", it)}"
        }
        preset.samplers.topP?.let {
            parts += "TopP ${String.format(Locale.US, "%.2f", it)}"
        }
    }
    val customCount = preset.prompts.count { !it.marker && it.content.isNotBlank() }
    val enabledCount = preset.prompts.count { it.enabled && !it.marker && it.content.isNotBlank() }
    parts += if (customCount > 0) "$enabledCount/$customCount prompts" else "${preset.prompts.size} slots"
    if (preset.regexes.isNotEmpty()) {
        parts += "${preset.regexes.size} regex"
    }
    return parts.joinToString(" · ")
}
