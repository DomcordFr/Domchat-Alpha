package me.lucid.domchat.ui.pages.setting

import android.content.Intent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.DragIndicator
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.FileDownload
import androidx.compose.material.icons.rounded.FileUpload
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material.icons.rounded.MoreVert
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import me.lucid.domchat.data.datastore.normalizeChatPresets
import me.lucid.domchat.data.model.ChatPreset
import me.lucid.domchat.data.model.PresetBlockPosition
import me.lucid.domchat.data.model.PresetBlockRole
import me.lucid.domchat.data.model.PresetPromptBlock
import me.lucid.domchat.data.model.PresetRegexRule
import me.lucid.domchat.data.model.PresetSamplers
import me.lucid.domchat.data.model.PromptPostProcessingMode
import me.lucid.domchat.data.model.StandardPresetMarkers
import me.lucid.domchat.data.model.defaultChatPresetBlocks
import me.lucid.domchat.ui.components.chat.PresetMiniTag
import me.lucid.domchat.ui.components.chat.formatPresetCompactMeta
import me.lucid.domchat.ui.components.chat.presetBlockTagLabel
import me.lucid.domchat.ui.components.nav.BackButton
import me.lucid.domchat.ui.components.nav.OneUITopAppBar
import me.lucid.domchat.ui.components.ui.DomChatDestructiveConfirmDialog
import me.lucid.domchat.ui.components.ui.DomChatSlider
import me.lucid.domchat.ui.components.ui.HapticSwitch
import me.lucid.domchat.ui.components.ui.SentenceCapitalizationKeyboardOptions
import me.lucid.domchat.ui.components.ui.ToastType
import me.lucid.domchat.ui.context.LocalToaster
import me.lucid.domchat.ui.hooks.HapticPattern
import me.lucid.domchat.ui.hooks.rememberPremiumHaptics
import me.lucid.domchat.ui.modifier.ApplyDialogWindowBlur
import me.lucid.domchat.ui.theme.AppShapes
import me.lucid.domchat.ui.theme.LiquidGlassTokens
import me.lucid.domchat.ui.theme.appFieldColors
import me.lucid.domchat.utils.PresetImportPreview
import me.lucid.domchat.utils.SillyTavernPresetCodec
import me.lucid.domchat.utils.SillyTavernRegexCodec
import org.koin.androidx.compose.koinViewModel
import sh.calvin.reorderable.ReorderableItem
import sh.calvin.reorderable.rememberReorderableLazyListState
import java.util.Locale
import java.util.UUID
import kotlin.math.roundToInt

private val DestructiveRed = Color(0xFFFF453A)
private val GlassCardFill = Color.White.copy(alpha = 0.04f)
private val GlassDialogBg = Color(0xFF08080A)

private enum class NewPresetMode { SIMPLE, CLONE, BLANK }

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun SettingPresetsPage(vm: SettingVM = koinViewModel()) {
    val settings by vm.settings.collectAsStateWithLifecycle()
    val scrollBehavior = TopAppBarDefaults.exitUntilCollapsedScrollBehavior()
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val haptics = rememberPremiumHaptics()
    val toaster = LocalToaster.current

    val normalizedDisplay = remember(settings.displaySetting) {
        settings.displaySetting.normalizeChatPresets()
    }
    val allPresets = normalizedDisplay.chatPresets
    val savedActiveId = normalizedDisplay.activeChatPresetId

    // Currently selected preset in this editor (null = Default)
    var selectedPresetId by remember(savedActiveId, allPresets.size) {
        mutableStateOf(savedActiveId ?: allPresets.firstOrNull()?.id)
    }
    val savedPreset = allPresets.firstOrNull { it.id == selectedPresetId }

    // Draft working copy for clean Save / Save As flow
    var draftPreset by remember(savedPreset?.id, savedPreset?.updatedAt) {
        mutableStateOf(savedPreset)
    }
    val isDirty = savedPreset != null && draftPreset != null && draftPreset != savedPreset

    LaunchedEffect(savedPreset) {
        if (draftPreset == null || draftPreset?.id != savedPreset?.id) {
            draftPreset = savedPreset
        }
    }

    var selectedTab by remember { mutableIntStateOf(0) } // 0 = Prompts, 1 = Regexes, 2 = Samplers, 3 = Export
    var showAdvancedSamplers by remember { mutableStateOf(false) }

    // Popups & dialogs state
    var showPresetSwitcher by remember { mutableStateOf(false) }
    var showOverflowMenu by remember { mutableStateOf(false) }
    var showNewPresetDialog by remember { mutableStateOf(false) }
    var newPresetIsSaveAs by remember { mutableStateOf(false) }
    var showRenameDialog by remember { mutableStateOf(false) }
    var showDeleteConfirm by remember { mutableStateOf(false) }
    var importPreview by remember { mutableStateOf<PresetImportPreview?>(null) }
    var editingBlock by remember { mutableStateOf<PresetPromptBlock?>(null) }
    var showAddBlockDialog by remember { mutableStateOf(false) }
    var regexImportTarget by remember { mutableStateOf("global") } // "global" or "preset"
    var editingRegexTarget by remember { mutableStateOf<Pair<String, PresetRegexRule>?>(null) }
    var creatingRegexScope by remember { mutableStateOf<String?>(null) }
    var pendingRegexExportJson by remember { mutableStateOf<String?>(null) }

    val globalRegexes = normalizedDisplay.globalRegexes

    fun persistGlobalRegexes(updatedGlobalRegexes: List<PresetRegexRule>) {
        vm.updateSettings(
            settings.copy(
                displaySetting = normalizedDisplay.copy(
                    globalRegexes = updatedGlobalRegexes,
                )
            )
        )
    }

    fun persistPresets(
        updatedList: List<ChatPreset>,
        newActiveId: String? = normalizedDisplay.activeChatPresetId,
    ) {
        vm.updateSettings(
            settings.copy(
                displaySetting = normalizedDisplay.copy(
                    chatPresets = updatedList,
                    activeChatPresetId = newActiveId,
                )
            )
        )
    }

    fun saveDraft() {
        val current = draftPreset ?: return
        val stamped = current.copy(updatedAt = System.currentTimeMillis())
        persistPresets(
            updatedList = allPresets.map { if (it.id == stamped.id) stamped else it },
            newActiveId = normalizedDisplay.activeChatPresetId,
        )
        draftPreset = stamped
        haptics.perform(HapticPattern.Success)
        toaster.show("Saved \"${stamped.name}\"", type = ToastType.Success)
    }

    fun selectAndActivate(presetId: String?) {
        haptics.perform(HapticPattern.Pop)
        selectedPresetId = presetId
        draftPreset = allPresets.firstOrNull { it.id == presetId }
        persistPresets(
            updatedList = allPresets,
            newActiveId = presetId,
        )
    }

    fun duplicateCurrent() {
        val source = draftPreset ?: savedPreset ?: return
        val copy = source.copy(
            id = UUID.randomUUID().toString(),
            name = "${source.name} (Copy)",
            updatedAt = System.currentTimeMillis(),
        )
        persistPresets(
            updatedList = allPresets + copy,
            newActiveId = copy.id,
        )
        selectedPresetId = copy.id
        draftPreset = copy
        haptics.perform(HapticPattern.Success)
        toaster.show("Duplicated as \"${copy.name}\"", type = ToastType.Success)
    }

    fun deleteCurrent() {
        val target = savedPreset ?: return
        val remaining = allPresets.filterNot { it.id == target.id }
        val nextActive = if (normalizedDisplay.activeChatPresetId == target.id) {
            remaining.firstOrNull()?.id
        } else {
            normalizedDisplay.activeChatPresetId
        }
        persistPresets(
            updatedList = remaining,
            newActiveId = nextActive,
        )
        selectedPresetId = nextActive
        draftPreset = remaining.firstOrNull { it.id == nextActive }
        showDeleteConfirm = false
        haptics.perform(HapticPattern.Pop)
        toaster.show("Deleted \"${target.name}\"", type = ToastType.Info)
    }

    // SAF Import launcher (SillyTavern .json)
    val importLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument()
    ) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            val result = withContext(Dispatchers.IO) {
                runCatching {
                    val fileName = context.contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                        val nameIdx = cursor.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
                        if (nameIdx >= 0 && cursor.moveToFirst()) cursor.getString(nameIdx) else null
                    } ?: uri.lastPathSegment
                    val raw = context.contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
                        ?: error("Could not read selected file.")
                    SillyTavernPresetCodec.parseSillyTavernPreset(raw, fileName).getOrThrow()
                }
            }
            result.onSuccess { preview ->
                haptics.perform(HapticPattern.Pop)
                importPreview = preview
            }.onFailure { err ->
                toaster.show(err.message ?: "Failed to parse preset JSON", type = ToastType.Error)
            }
        }
    }

    // SAF Export launcher (SillyTavern .json)
    val exportLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.CreateDocument("application/json")
    ) { uri ->
        val preset = draftPreset ?: savedPreset ?: return@rememberLauncherForActivityResult
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            val res = withContext(Dispatchers.IO) {
                runCatching {
                    val payload = SillyTavernPresetCodec.exportToSillyTavernJson(preset)
                    context.contentResolver.openOutputStream(uri)?.bufferedWriter()?.use { it.write(payload) }
                        ?: error("Unable to open output stream.")
                }
            }
            res.onSuccess {
                haptics.perform(HapticPattern.Success)
                toaster.show("Exported SillyTavern preset", type = ToastType.Success)
            }.onFailure { err ->
                toaster.show(err.message ?: "Export failed", type = ToastType.Error)
            }
        }
    }

    // SAF Import launcher (SillyTavern Regex .json)
    val importRegexLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument()
    ) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            val result = withContext(Dispatchers.IO) {
                runCatching {
                    val fileName = context.contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                        val nameIdx = cursor.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
                        if (nameIdx >= 0 && cursor.moveToFirst()) cursor.getString(nameIdx) else null
                    } ?: uri.lastPathSegment
                    val raw = context.contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
                        ?: error("Could not read selected file.")
                    SillyTavernRegexCodec.parseSillyTavernRegexes(raw, fileName).getOrThrow()
                }
            }
            result.onSuccess { imported ->
                val targetDraft = draftPreset
                if (regexImportTarget == "preset" && targetDraft != null) {
                    draftPreset = targetDraft.copy(regexes = targetDraft.regexes + imported)
                    haptics.perform(HapticPattern.Success)
                    toaster.show("Added ${imported.size} regex script(s) to preset", type = ToastType.Success)
                } else {
                    persistGlobalRegexes(globalRegexes + imported)
                    haptics.perform(HapticPattern.Success)
                    toaster.show("Imported ${imported.size} global regex script(s)", type = ToastType.Success)
                }
            }.onFailure { err ->
                toaster.show(err.message ?: "Failed to parse regex JSON", type = ToastType.Error)
            }
        }
    }

    // SAF Export launcher (SillyTavern Regex .json)
    val exportRegexLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.CreateDocument("application/json")
    ) { uri ->
        val payload = pendingRegexExportJson ?: return@rememberLauncherForActivityResult
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            val res = withContext(Dispatchers.IO) {
                runCatching {
                    context.contentResolver.openOutputStream(uri)?.bufferedWriter()?.use { it.write(payload) }
                        ?: error("Unable to open output stream.")
                }
            }
            res.onSuccess {
                haptics.perform(HapticPattern.Success)
                toaster.show("Exported SillyTavern regex JSON", type = ToastType.Success)
            }.onFailure { err ->
                toaster.show(err.message ?: "Export failed", type = ToastType.Error)
            }
        }
    }

    fun shareExportJson() {
        val preset = draftPreset ?: savedPreset ?: return
        val payload = SillyTavernPresetCodec.exportToSillyTavernJson(preset)
        val shareIntent = Intent(Intent.ACTION_SEND).apply {
            type = "application/json"
            putExtra(Intent.EXTRA_SUBJECT, "${preset.name}.json")
            putExtra(Intent.EXTRA_TEXT, payload)
        }
        context.startActivity(Intent.createChooser(shareIntent, "Share Preset JSON"))
    }

    val lazyListState = rememberLazyListState()
    val reorderableState = rememberReorderableLazyListState(lazyListState) { from, to ->
        val current = draftPreset ?: return@rememberReorderableLazyListState
        val fromId = from.key as? String ?: return@rememberReorderableLazyListState
        val toId = to.key as? String ?: return@rememberReorderableLazyListState
        if (!fromId.startsWith("block:") || !toId.startsWith("block:")) return@rememberReorderableLazyListState
        val fromBlockId = fromId.removePrefix("block:")
        val toBlockId = toId.removePrefix("block:")
        val list = current.prompts.toMutableList()
        val fromIdx = list.indexOfFirst { it.identifier == fromBlockId }
        val toIdx = list.indexOfFirst { it.identifier == toBlockId }
        if (fromIdx != -1 && toIdx != -1 && fromIdx != toIdx) {
            val moved = list.removeAt(fromIdx)
            list.add(toIdx, moved)
            draftPreset = current.copy(prompts = list)
            haptics.perform(HapticPattern.ScrollEdge)
        }
    }

    Scaffold(
        modifier = Modifier
            .fillMaxSize()
            .nestedScroll(scrollBehavior.nestedScrollConnection),
        containerColor = Color(0xFF000000),
        topBar = {
            OneUITopAppBar(
                title = "Prompt Presets",
                navigationIcon = { BackButton() },
                scrollBehavior = scrollBehavior,
            )
        },
    ) { innerPadding ->
        LazyColumn(
            state = lazyListState,
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding),
            contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            // Dirty-state save banner
            item(key = "dirty_banner") {
                AnimatedVisibility(
                    visible = isDirty,
                    enter = fadeIn() + expandVertically(),
                    exit = fadeOut() + shrinkVertically(),
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(14.dp))
                            .background(Color.White.copy(alpha = 0.08f))
                            .border(0.5.dp, LiquidGlassTokens.SpecularBorderBrush, RoundedCornerShape(14.dp))
                            .padding(horizontal = 12.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween,
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = "Unsaved edits",
                                fontSize = 12.5.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = Color.White,
                            )
                            Text(
                                text = draftPreset?.name.orEmpty(),
                                fontSize = 11.sp,
                                color = Color.White.copy(alpha = 0.6f),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            PresetPillButton(
                                text = "Save As",
                                primary = false,
                                onClick = {
                                    newPresetIsSaveAs = true
                                    showNewPresetDialog = true
                                },
                            )
                            PresetPillButton(
                                text = "Save",
                                primary = true,
                                onClick = { saveDraft() },
                            )
                        }
                    }
                }
            }

            // Active Preset SettingsGroup card
            item(key = "active_preset_group") {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    SectionLabel("ACTIVE PRESET")
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(18.dp))
                            .background(GlassCardFill)
                            .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(18.dp)),
                    ) {
                        // Row 1: Selected Preset
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable {
                                    haptics.perform(HapticPattern.Pop)
                                    showPresetSwitcher = true
                                }
                                .padding(horizontal = 14.dp, vertical = 13.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.SpaceBetween,
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = "Selected Preset",
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = Color.White,
                                )
                                Text(
                                    text = if (savedPreset == null) "Built-in character & chat layout" else formatPresetCompactMeta(draftPreset ?: savedPreset),
                                    fontSize = 11.5.sp,
                                    color = Color.White.copy(alpha = 0.56f),
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                            Spacer(Modifier.width(10.dp))
                            Row(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(10.dp))
                                    .background(Color.White.copy(alpha = 0.08f))
                                    .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(10.dp))
                                    .padding(horizontal = 10.dp, vertical = 6.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(4.dp),
                            ) {
                                Text(
                                    text = draftPreset?.name ?: "Default",
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = Color.White,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.heightIn(max = 20.dp),
                                )
                                Icon(
                                    imageVector = Icons.Rounded.KeyboardArrowDown,
                                    contentDescription = "Select preset",
                                    tint = Color.White.copy(alpha = 0.75f),
                                    modifier = Modifier.size(16.dp),
                                )
                            }
                        }

                        HorizontalDivider(color = Color.White.copy(alpha = 0.07f), thickness = 0.5.dp)

                        // Row 2: Manage Presets
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 14.dp, vertical = 11.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.SpaceBetween,
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = "Manage",
                                    fontSize = 13.5.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = Color.White,
                                )
                                Text(
                                    text = "Import ST .json or create",
                                    fontSize = 11.5.sp,
                                    color = Color.White.copy(alpha = 0.56f),
                                )
                            }
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(6.dp),
                            ) {
                                PresetPillButton(
                                    text = "Import",
                                    primary = false,
                                    onClick = {
                                        haptics.perform(HapticPattern.Pop)
                                        importLauncher.launch(arrayOf("application/json", "text/plain", "*/*"))
                                    },
                                )
                                PresetPillButton(
                                    text = "+ New",
                                    primary = true,
                                    onClick = {
                                        haptics.perform(HapticPattern.Pop)
                                        newPresetIsSaveAs = false
                                        showNewPresetDialog = true
                                    },
                                )
                                if (savedPreset != null) {
                                    Box {
                                        IconButton(
                                            onClick = { showOverflowMenu = true },
                                            modifier = Modifier.size(32.dp),
                                        ) {
                                            Icon(
                                                imageVector = Icons.Rounded.MoreVert,
                                                contentDescription = "More actions",
                                                tint = Color.White.copy(alpha = 0.85f),
                                                modifier = Modifier.size(18.dp),
                                            )
                                        }
                                        DropdownMenu(
                                            expanded = showOverflowMenu,
                                            onDismissRequest = { showOverflowMenu = false },
                                            containerColor = Color(0xFF0C0C0E),
                                            shape = RoundedCornerShape(16.dp),
                                            modifier = Modifier.border(
                                                0.5.dp,
                                                LiquidGlassTokens.SpecularBorderSubtle,
                                                RoundedCornerShape(16.dp),
                                            ),
                                        ) {
                                            DropdownMenuItem(
                                                text = { Text("Rename Preset", color = Color.White) },
                                                leadingIcon = { Icon(Icons.Rounded.Edit, null, tint = Color.White.copy(alpha = 0.8f), modifier = Modifier.size(18.dp)) },
                                                onClick = {
                                                    showOverflowMenu = false
                                                    showRenameDialog = true
                                                },
                                            )
                                            DropdownMenuItem(
                                                text = { Text("Duplicate", color = Color.White) },
                                                leadingIcon = { Icon(Icons.Rounded.ContentCopy, null, tint = Color.White.copy(alpha = 0.8f), modifier = Modifier.size(18.dp)) },
                                                onClick = {
                                                    showOverflowMenu = false
                                                    duplicateCurrent()
                                                },
                                            )
                                            DropdownMenuItem(
                                                text = { Text("Export ST .json", color = Color.White) },
                                                leadingIcon = { Icon(Icons.Rounded.FileUpload, null, tint = Color.White.copy(alpha = 0.8f), modifier = Modifier.size(18.dp)) },
                                                onClick = {
                                                    showOverflowMenu = false
                                                    val safeName = (draftPreset?.name ?: "preset")
                                                        .replace(Regex("[^a-zA-Z0-9._-]+"), "_")
                                                    exportLauncher.launch("$safeName.json")
                                                },
                                            )
                                            HorizontalDivider(color = Color.White.copy(alpha = 0.08f))
                                            DropdownMenuItem(
                                                text = { Text("Delete Preset", color = DestructiveRed, fontWeight = FontWeight.Medium) },
                                                leadingIcon = { Icon(Icons.Rounded.Delete, null, tint = DestructiveRed, modifier = Modifier.size(18.dp)) },
                                                onClick = {
                                                    showOverflowMenu = false
                                                    showDeleteConfirm = true
                                                },
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Empty / Default onboarding card (beginner-friendly!)
            val currentDraft = draftPreset
            if (currentDraft == null) {
                item(key = "default_onboarding") {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(18.dp))
                            .background(GlassCardFill)
                            .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(18.dp))
                            .padding(18.dp),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        Text(
                            text = "Using Built-in Default",
                            fontSize = 15.5.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = Color.White,
                        )
                        Text(
                            text = "Presets let you save custom writing instructions, sampler settings (Temperature, Top P), or import community SillyTavern presets in one tap.",
                            fontSize = 12.5.sp,
                            color = Color.White.copy(alpha = 0.65f),
                            lineHeight = 18.sp,
                        )
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            PresetActionCardButton(
                                title = "Create Simple Preset",
                                subtitle = "Just type instructions",
                                icon = Icons.Rounded.Add,
                                primary = true,
                                modifier = Modifier.weight(1f),
                                onClick = {
                                    haptics.perform(HapticPattern.Pop)
                                    newPresetIsSaveAs = false
                                    showNewPresetDialog = true
                                },
                            )
                            PresetActionCardButton(
                                title = "Import ST .json",
                                subtitle = "SillyTavern compatible",
                                icon = Icons.Rounded.FileDownload,
                                primary = false,
                                modifier = Modifier.weight(1f),
                                onClick = {
                                    haptics.perform(HapticPattern.Pop)
                                    importLauncher.launch(arrayOf("application/json", "text/plain", "*/*"))
                                },
                            )
                        }
                    }
                }

                // Global Regex Scripts section even when on Default
                item(key = "default_global_regex_header") {
                    RegexSectionHeaderRow(
                        title = "GLOBAL REGEX SCRIPTS",
                        count = globalRegexes.size,
                        onImport = {
                            haptics.perform(HapticPattern.Pop)
                            regexImportTarget = "global"
                            importRegexLauncher.launch(arrayOf("application/json", "text/plain", "*/*"))
                        },
                        onAdd = {
                            haptics.perform(HapticPattern.Pop)
                            creatingRegexScope = "global"
                        },
                        onExportAll = if (globalRegexes.isNotEmpty()) {
                            {
                                haptics.perform(HapticPattern.Pop)
                                pendingRegexExportJson = SillyTavernRegexCodec.exportRegexArrayJson(globalRegexes)
                                exportRegexLauncher.launch("domchat_global_regexes.json")
                            }
                        } else null,
                    )
                }

                if (globalRegexes.isEmpty()) {
                    item(key = "default_global_regex_empty") {
                        RegexEmptyCard("Import SillyTavern regex scripts (like Vexa, Sola V5, or FF) to style dialogue, hide thoughts, or render pop-down cards across all chats.")
                    }
                } else {
                    items(
                        items = globalRegexes,
                        key = { "def_grx:${it.id}" },
                    ) { rule ->
                        PresetRegexRuleCard(
                            rule = rule,
                            scopeBadge = "Global",
                            onToggle = { enabled ->
                                persistGlobalRegexes(globalRegexes.map { if (it.id == rule.id) it.copy(enabled = enabled) else it })
                            },
                            onClick = {
                                haptics.perform(HapticPattern.Pop)
                                editingRegexTarget = "global" to rule
                            },
                        )
                    }
                }
            } else {
                // Four-tab segmented control
                item(key = "tabs") {
                    val tabs = listOf("Prompts", "Regexes", "Samplers", "Export")
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(Color.White.copy(alpha = 0.05f))
                            .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(12.dp))
                            .padding(3.dp),
                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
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
                                    fontSize = 12.sp,
                                    fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Medium,
                                    color = if (isSelected) Color.White else Color.White.copy(alpha = 0.58f),
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                        }
                    }
                }

                when (selectedTab) {
                    // TAB 0: PROMPT STACK (drag-to-reorder)
                    0 -> {
                        item(key = "stack_header") {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.SpaceBetween,
                            ) {
                                SectionLabel("PROMPT ORDER & INJECTIONS")
                                Text(
                                    text = "Hold ⋮⋮ to reorder",
                                    fontSize = 11.sp,
                                    color = Color.White.copy(alpha = 0.45f),
                                )
                            }
                        }

                        items(
                            items = currentDraft.prompts,
                            key = { "block:${it.identifier}" },
                        ) { block ->
                            ReorderableItem(
                                state = reorderableState,
                                key = "block:${block.identifier}",
                            ) { isDragging ->
                                val isCoreHistory = block.identifier == StandardPresetMarkers.CHAT_HISTORY
                                val rowShape = RoundedCornerShape(14.dp)
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(rowShape)
                                        .background(
                                            if (isDragging) Color.White.copy(alpha = 0.12f) else GlassCardFill
                                        )
                                        .border(
                                            width = if (isDragging) 0.9.dp else 0.5.dp,
                                            brush = if (isDragging) LiquidGlassTokens.SpecularBorderBrush else LiquidGlassTokens.SpecularBorderSubtle,
                                            shape = rowShape,
                                        )
                                        .clickable {
                                            haptics.perform(HapticPattern.Pop)
                                            editingBlock = block
                                        }
                                        .padding(horizontal = 10.dp, vertical = 10.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(30.dp)
                                            .draggableHandle(
                                                onDragStarted = { haptics.perform(HapticPattern.DragStart) },
                                                onDragStopped = { haptics.perform(HapticPattern.DragEnd) },
                                            ),
                                        contentAlignment = Alignment.Center,
                                    ) {
                                        Icon(
                                            imageVector = Icons.Rounded.DragIndicator,
                                            contentDescription = "Drag to reorder",
                                            tint = Color.White.copy(alpha = 0.48f),
                                            modifier = Modifier.size(20.dp),
                                        )
                                    }
                                    PresetMiniTag(presetBlockTagLabel(block))
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(
                                            text = block.name,
                                            fontSize = 13.5.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            color = if (block.enabled) Color.White else Color.White.copy(alpha = 0.45f),
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                        )
                                        val sub = if (block.marker) {
                                            StandardPresetMarkers.subtitleForMarker(block.identifier)
                                        } else if (block.injectionPosition == PresetBlockPosition.IN_CHAT_DEPTH) {
                                            "In-Chat @ Depth ${block.injectionDepth} · ${block.role.name.lowercase().replaceFirstChar { it.uppercase() }}"
                                        } else {
                                            block.content.replace('\n', ' ').trim().ifBlank { "Tap to add instructions" }
                                        }
                                        Text(
                                            text = sub,
                                            fontSize = 11.5.sp,
                                            color = Color.White.copy(alpha = 0.52f),
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                        )
                                    }
                                    if (isCoreHistory) {
                                        PresetMiniTag("Core")
                                    } else {
                                        HapticSwitch(
                                            checked = block.enabled,
                                            onCheckedChange = { enabled ->
                                                draftPreset = currentDraft.copy(
                                                    prompts = currentDraft.prompts.map {
                                                        if (it.identifier == block.identifier) it.copy(enabled = enabled) else it
                                                    }
                                                )
                                            },
                                        )
                                    }
                                }
                            }
                        }

                        item(key = "stack_footer_actions") {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(top = 4.dp),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                PresetPillButton(
                                    text = "+ Add Prompt Block",
                                    primary = false,
                                    onClick = {
                                        haptics.perform(HapticPattern.Pop)
                                        showAddBlockDialog = true
                                    },
                                )
                                if (isDirty) {
                                    PresetPillButton(
                                        text = "Save Changes",
                                        primary = true,
                                        onClick = { saveDraft() },
                                    )
                                }
                            }
                        }
                    }

                    // TAB 1: REGEX SCRIPTS (PRESET + GLOBAL)
                    1 -> {
                        item(key = "preset_regex_header") {
                            RegexSectionHeaderRow(
                                title = "PRESET REGEX SCRIPTS",
                                count = currentDraft.regexes.size,
                                onImport = {
                                    haptics.perform(HapticPattern.Pop)
                                    regexImportTarget = "preset"
                                    importRegexLauncher.launch(arrayOf("application/json", "text/plain", "*/*"))
                                },
                                onAdd = {
                                    haptics.perform(HapticPattern.Pop)
                                    creatingRegexScope = "preset"
                                },
                                onExportAll = if (currentDraft.regexes.isNotEmpty()) {
                                    {
                                        haptics.perform(HapticPattern.Pop)
                                        pendingRegexExportJson = SillyTavernRegexCodec.exportRegexArrayJson(currentDraft.regexes)
                                        val safeName = currentDraft.name.replace(Regex("[^a-zA-Z0-9._-]+"), "_")
                                        exportRegexLauncher.launch("${safeName}_regexes.json")
                                    }
                                } else null,
                            )
                        }

                        if (currentDraft.regexes.isEmpty()) {
                            item(key = "preset_regex_empty") {
                                RegexEmptyCard("No regex scripts attached to this preset. Import a SillyTavern Regex .json or tap + Add.")
                            }
                        } else {
                            items(
                                items = currentDraft.regexes,
                                key = { "prx:${it.id}" },
                            ) { rule ->
                                PresetRegexRuleCard(
                                    rule = rule,
                                    scopeBadge = "Preset",
                                    onToggle = { enabled ->
                                        draftPreset = currentDraft.copy(
                                            regexes = currentDraft.regexes.map {
                                                if (it.id == rule.id) it.copy(enabled = enabled) else it
                                            }
                                        )
                                    },
                                    onClick = {
                                        haptics.perform(HapticPattern.Pop)
                                        editingRegexTarget = "preset" to rule
                                    },
                                )
                            }
                        }

                        item(key = "global_regex_header") {
                            Spacer(Modifier.height(4.dp))
                            RegexSectionHeaderRow(
                                title = "GLOBAL REGEX SCRIPTS",
                                count = globalRegexes.size,
                                onImport = {
                                    haptics.perform(HapticPattern.Pop)
                                    regexImportTarget = "global"
                                    importRegexLauncher.launch(arrayOf("application/json", "text/plain", "*/*"))
                                },
                                onAdd = {
                                    haptics.perform(HapticPattern.Pop)
                                    creatingRegexScope = "global"
                                },
                                onExportAll = if (globalRegexes.isNotEmpty()) {
                                    {
                                        haptics.perform(HapticPattern.Pop)
                                        pendingRegexExportJson = SillyTavernRegexCodec.exportRegexArrayJson(globalRegexes)
                                        exportRegexLauncher.launch("domchat_global_regexes.json")
                                    }
                                } else null,
                            )
                        }

                        if (globalRegexes.isEmpty()) {
                            item(key = "global_regex_empty") {
                                RegexEmptyCard("Global regex scripts run across every character and preset (ideal for colored dialogue, hidden thoughts, or status cards).")
                            }
                        } else {
                            items(
                                items = globalRegexes,
                                key = { "grx:${it.id}" },
                            ) { rule ->
                                PresetRegexRuleCard(
                                    rule = rule,
                                    scopeBadge = "Global",
                                    onToggle = { enabled ->
                                        persistGlobalRegexes(globalRegexes.map { if (it.id == rule.id) it.copy(enabled = enabled) else it })
                                    },
                                    onClick = {
                                        haptics.perform(HapticPattern.Pop)
                                        editingRegexTarget = "global" to rule
                                    },
                                )
                            }
                        }
                    }

                    // TAB 2: SAMPLERS & FORMATTING
                    2 -> {
                        item(key = "samplers_main") {
                            val samplers = currentDraft.samplers
                            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                SectionLabel("SAMPLER OVERRIDES")
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(18.dp))
                                        .background(GlassCardFill)
                                        .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(18.dp)),
                                ) {
                                    // Master toggle
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .padding(horizontal = 14.dp, vertical = 12.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                    ) {
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(
                                                text = "Override Character Samplers",
                                                fontSize = 13.5.sp,
                                                fontWeight = FontWeight.SemiBold,
                                                color = Color.White,
                                            )
                                            Text(
                                                text = "When off, each character's own model settings are used",
                                                fontSize = 11.5.sp,
                                                color = Color.White.copy(alpha = 0.56f),
                                            )
                                        }
                                        Spacer(Modifier.width(8.dp))
                                        HapticSwitch(
                                            checked = samplers.enabled,
                                            onCheckedChange = { enabled ->
                                                draftPreset = currentDraft.copy(samplers = samplers.copy(enabled = enabled))
                                            },
                                        )
                                    }

                                    if (samplers.enabled) {
                                        HorizontalDivider(color = Color.White.copy(alpha = 0.07f), thickness = 0.5.dp)

                                        SamplerSliderRow(
                                            title = "Temperature",
                                            subtitle = "Higher = more creative and varied",
                                            value = samplers.temperature,
                                            defaultValue = 1.0f,
                                            range = 0f..2f,
                                            onValueChange = { v ->
                                                draftPreset = currentDraft.copy(samplers = samplers.copy(temperature = v))
                                            },
                                            onReset = {
                                                draftPreset = currentDraft.copy(samplers = samplers.copy(temperature = null))
                                            },
                                        )

                                        HorizontalDivider(color = Color.White.copy(alpha = 0.07f), thickness = 0.5.dp)

                                        SamplerSliderRow(
                                            title = "Top P",
                                            subtitle = "Limits word choices to top probability mass",
                                            value = samplers.topP,
                                            defaultValue = 1.0f,
                                            range = 0f..1f,
                                            onValueChange = { v ->
                                                draftPreset = currentDraft.copy(samplers = samplers.copy(topP = v))
                                            },
                                            onReset = {
                                                draftPreset = currentDraft.copy(samplers = samplers.copy(topP = null))
                                            },
                                        )

                                        HorizontalDivider(color = Color.White.copy(alpha = 0.07f), thickness = 0.5.dp)

                                        // Max response tokens quick selector
                                        Column(
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .padding(horizontal = 14.dp, vertical = 12.dp),
                                            verticalArrangement = Arrangement.spacedBy(8.dp),
                                        ) {
                                            Row(
                                                modifier = Modifier.fillMaxWidth(),
                                                horizontalArrangement = Arrangement.SpaceBetween,
                                                verticalAlignment = Alignment.CenterVertically,
                                            ) {
                                                Column {
                                                    Text(
                                                        text = "Max Response Tokens",
                                                        fontSize = 13.5.sp,
                                                        fontWeight = FontWeight.SemiBold,
                                                        color = Color.White,
                                                    )
                                                    Text(
                                                        text = "Maximum length of each AI reply",
                                                        fontSize = 11.5.sp,
                                                        color = Color.White.copy(alpha = 0.56f),
                                                    )
                                                }
                                                PresetMiniTag(samplers.maxResponseTokens?.toString() ?: "Auto")
                                            }
                                            FlowRow(
                                                horizontalArrangement = Arrangement.spacedBy(6.dp),
                                                verticalArrangement = Arrangement.spacedBy(6.dp),
                                            ) {
                                                listOf<Int?>(null, 512, 1024, 2048, 4096, 8192).forEach { tokenOpt ->
                                                    val selected = samplers.maxResponseTokens == tokenOpt
                                                    PresetPillButton(
                                                        text = tokenOpt?.toString() ?: "Auto",
                                                        primary = selected,
                                                        onClick = {
                                                            haptics.perform(HapticPattern.Pop)
                                                            draftPreset = currentDraft.copy(
                                                                samplers = samplers.copy(maxResponseTokens = tokenOpt)
                                                            )
                                                        },
                                                    )
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Collapsible Advanced Samplers & Post-Processing
                        item(key = "samplers_advanced") {
                            val samplers = currentDraft.samplers
                            val formatting = currentDraft.formatting
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(18.dp))
                                    .background(GlassCardFill)
                                    .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(18.dp)),
                            ) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clickable {
                                            haptics.perform(HapticPattern.Pop)
                                            showAdvancedSamplers = !showAdvancedSamplers
                                        }
                                        .padding(horizontal = 14.dp, vertical = 13.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                ) {
                                    Column {
                                        Text(
                                            text = "Advanced Samplers & Formatting",
                                            fontSize = 13.5.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            color = Color.White,
                                        )
                                        Text(
                                            text = "Penalties, Top K, Min P, Post-Processing & Prefill",
                                            fontSize = 11.5.sp,
                                            color = Color.White.copy(alpha = 0.56f),
                                        )
                                    }
                                    Icon(
                                        imageVector = if (showAdvancedSamplers) Icons.Rounded.KeyboardArrowUp else Icons.Rounded.KeyboardArrowDown,
                                        contentDescription = null,
                                        tint = Color.White.copy(alpha = 0.7f),
                                    )
                                }

                                AnimatedVisibility(visible = showAdvancedSamplers) {
                                    Column {
                                        HorizontalDivider(color = Color.White.copy(alpha = 0.07f), thickness = 0.5.dp)

                                        if (samplers.enabled) {
                                            SamplerSliderRow(
                                                title = "Min P",
                                                subtitle = "Filters unlikely tokens relative to top choice",
                                                value = samplers.minP,
                                                defaultValue = 0.05f,
                                                range = 0f..1f,
                                                onValueChange = { v ->
                                                    draftPreset = currentDraft.copy(samplers = samplers.copy(minP = v))
                                                },
                                                onReset = {
                                                    draftPreset = currentDraft.copy(samplers = samplers.copy(minP = null))
                                                },
                                            )
                                            HorizontalDivider(color = Color.White.copy(alpha = 0.07f), thickness = 0.5.dp)

                                            SamplerSliderRow(
                                                title = "Frequency Penalty",
                                                subtitle = "Reduces repeating the exact same words",
                                                value = samplers.frequencyPenalty,
                                                defaultValue = 0f,
                                                range = -2f..2f,
                                                onValueChange = { v ->
                                                    draftPreset = currentDraft.copy(samplers = samplers.copy(frequencyPenalty = v))
                                                },
                                                onReset = {
                                                    draftPreset = currentDraft.copy(samplers = samplers.copy(frequencyPenalty = null))
                                                },
                                            )
                                            HorizontalDivider(color = Color.White.copy(alpha = 0.07f), thickness = 0.5.dp)

                                            SamplerSliderRow(
                                                title = "Presence Penalty",
                                                subtitle = "Encourages introducing new topics",
                                                value = samplers.presencePenalty,
                                                defaultValue = 0f,
                                                range = -2f..2f,
                                                onValueChange = { v ->
                                                    draftPreset = currentDraft.copy(samplers = samplers.copy(presencePenalty = v))
                                                },
                                                onReset = {
                                                    draftPreset = currentDraft.copy(samplers = samplers.copy(presencePenalty = null))
                                                },
                                            )
                                            HorizontalDivider(color = Color.White.copy(alpha = 0.07f), thickness = 0.5.dp)

                                            SamplerSliderRow(
                                                title = "Repetition Penalty",
                                                subtitle = "OpenRouter / open-model anti-repetition multiplier",
                                                value = samplers.repetitionPenalty,
                                                defaultValue = 1.05f,
                                                range = 1f..2f,
                                                onValueChange = { v ->
                                                    draftPreset = currentDraft.copy(samplers = samplers.copy(repetitionPenalty = v))
                                                },
                                                onReset = {
                                                    draftPreset = currentDraft.copy(samplers = samplers.copy(repetitionPenalty = null))
                                                },
                                            )
                                            HorizontalDivider(color = Color.White.copy(alpha = 0.07f), thickness = 0.5.dp)
                                        }

                                        // Prompt Post-Processing Mode
                                        Column(
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .padding(horizontal = 14.dp, vertical = 12.dp),
                                            verticalArrangement = Arrangement.spacedBy(8.dp),
                                        ) {
                                            Text(
                                                text = "Prompt Post-Processing",
                                                fontSize = 13.5.sp,
                                                fontWeight = FontWeight.SemiBold,
                                                color = Color.White,
                                            )
                                            Text(
                                                text = postProcessingDescription(formatting.postProcessing),
                                                fontSize = 11.5.sp,
                                                color = Color.White.copy(alpha = 0.56f),
                                            )
                                            FlowRow(
                                                horizontalArrangement = Arrangement.spacedBy(6.dp),
                                                verticalArrangement = Arrangement.spacedBy(6.dp),
                                            ) {
                                                val modes = listOf(
                                                    PromptPostProcessingMode.NONE to "None",
                                                    PromptPostProcessingMode.MERGE_CONSECUTIVE to "Merge",
                                                    PromptPostProcessingMode.SEMI_STRICT to "Semi-Strict",
                                                    PromptPostProcessingMode.STRICT to "Strict",
                                                    PromptPostProcessingMode.SINGLE_USER to "Single User",
                                                )
                                                modes.forEach { (mode, label) ->
                                                    PresetPillButton(
                                                        text = label,
                                                        primary = formatting.postProcessing == mode,
                                                        onClick = {
                                                            haptics.perform(HapticPattern.Pop)
                                                            draftPreset = currentDraft.copy(
                                                                formatting = formatting.copy(postProcessing = mode)
                                                            )
                                                        },
                                                    )
                                                }
                                            }
                                        }

                                        HorizontalDivider(color = Color.White.copy(alpha = 0.07f), thickness = 0.5.dp)

                                        // Assistant Prefill
                                        Column(
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .padding(horizontal = 14.dp, vertical = 12.dp),
                                            verticalArrangement = Arrangement.spacedBy(6.dp),
                                        ) {
                                            Text(
                                                text = "Assistant Prefill",
                                                fontSize = 13.5.sp,
                                                fontWeight = FontWeight.SemiBold,
                                                color = Color.White,
                                            )
                                            Text(
                                                text = "Optional opening words to start the AI's reply (supported on Claude / OpenRouter)",
                                                fontSize = 11.5.sp,
                                                color = Color.White.copy(alpha = 0.56f),
                                            )
                                            OutlinedTextField(
                                                value = formatting.assistantPrefill,
                                                onValueChange = { v ->
                                                    draftPreset = currentDraft.copy(
                                                        formatting = formatting.copy(assistantPrefill = v)
                                                    )
                                                },
                                                placeholder = { Text("Leave empty for none", color = Color.White.copy(alpha = 0.38f)) },
                                                keyboardOptions = SentenceCapitalizationKeyboardOptions,
                                                minLines = 2,
                                                maxLines = 4,
                                                modifier = Modifier.fillMaxWidth(),
                                                shape = AppShapes.InputField,
                                                colors = appFieldColors(),
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // TAB 3: EXPORT & BACKUP
                    3 -> {
                        item(key = "export_card") {
                            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                SectionLabel("EXPORT & BACKUP")
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(18.dp))
                                        .background(GlassCardFill)
                                        .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(18.dp)),
                                ) {
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .clickable {
                                                haptics.perform(HapticPattern.Pop)
                                                val safeName = currentDraft.name
                                                    .replace(Regex("[^a-zA-Z0-9._-]+"), "_")
                                                exportLauncher.launch("$safeName.json")
                                            }
                                            .padding(horizontal = 14.dp, vertical = 14.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                    ) {
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(
                                                text = "Export as SillyTavern JSON",
                                                fontSize = 14.sp,
                                                fontWeight = FontWeight.SemiBold,
                                                color = Color.White,
                                            )
                                            Text(
                                                text = "Includes prompts, prompt_order, samplers & extra ST metadata",
                                                fontSize = 11.5.sp,
                                                color = Color.White.copy(alpha = 0.56f),
                                            )
                                        }
                                        Spacer(Modifier.width(8.dp))
                                        PresetPillButton(
                                            text = "Export",
                                            primary = true,
                                            onClick = {
                                                haptics.perform(HapticPattern.Pop)
                                                val safeName = currentDraft.name
                                                    .replace(Regex("[^a-zA-Z0-9._-]+"), "_")
                                                exportLauncher.launch("$safeName.json")
                                            },
                                        )
                                    }

                                    HorizontalDivider(color = Color.White.copy(alpha = 0.07f), thickness = 0.5.dp)

                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .clickable {
                                                haptics.perform(HapticPattern.Pop)
                                                shareExportJson()
                                            }
                                            .padding(horizontal = 14.dp, vertical = 14.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                    ) {
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(
                                                text = "Share JSON",
                                                fontSize = 14.sp,
                                                fontWeight = FontWeight.SemiBold,
                                                color = Color.White,
                                            )
                                            Text(
                                                text = "Send preset file via Android share sheet",
                                                fontSize = 11.5.sp,
                                                color = Color.White.copy(alpha = 0.56f),
                                            )
                                        }
                                        Icon(Icons.Rounded.Share, null, tint = Color.White.copy(alpha = 0.8f), modifier = Modifier.size(18.dp))
                                    }

                                    HorizontalDivider(color = Color.White.copy(alpha = 0.07f), thickness = 0.5.dp)

                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .clickable { duplicateCurrent() }
                                            .padding(horizontal = 14.dp, vertical = 14.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                    ) {
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(
                                                text = "Duplicate Preset",
                                                fontSize = 14.sp,
                                                fontWeight = FontWeight.SemiBold,
                                                color = Color.White,
                                            )
                                            Text(
                                                text = "Create an editable copy to experiment safely",
                                                fontSize = 11.5.sp,
                                                color = Color.White.copy(alpha = 0.56f),
                                            )
                                        }
                                        PresetPillButton(
                                            text = "Duplicate",
                                            primary = false,
                                            onClick = { duplicateCurrent() },
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }

            item(key = "bottom_spacer") {
                Spacer(Modifier.height(36.dp))
            }
        }
    }

    // POPUP 1: Preset Switcher Dialog
    if (showPresetSwitcher) {
        PresetGlassDialog(
            title = "Select Preset",
            subtitle = "Choose which preset is active across your chats",
            onDismiss = { showPresetSwitcher = false },
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                PresetSwitcherRow(
                    title = "Default",
                    subtitle = "Built-in character & chat layout",
                    selected = selectedPresetId == null,
                    onClick = {
                        selectAndActivate(null)
                        showPresetSwitcher = false
                    },
                )
                allPresets.forEach { preset ->
                    PresetSwitcherRow(
                        title = preset.name,
                        subtitle = formatPresetCompactMeta(preset),
                        showStBadge = preset.isImportedFromST,
                        selected = selectedPresetId == preset.id,
                        onClick = {
                            selectAndActivate(preset.id)
                            showPresetSwitcher = false
                        },
                    )
                }
            }
        }
    }

    // POPUP 2: Import SillyTavern JSON Preview Dialog
    importPreview?.let { preview ->
        var editableName by remember(preview) { mutableStateOf(preview.preset.name) }
        PresetGlassDialog(
            title = "Import SillyTavern Preset",
            subtitle = preview.sourceFileName ?: "Chat Completion .json",
            onDismiss = { importPreview = null },
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                OutlinedTextField(
                    value = editableName,
                    onValueChange = { editableName = it },
                    label = { Text("Preset Name") },
                    singleLine = true,
                    keyboardOptions = SentenceCapitalizationKeyboardOptions,
                    modifier = Modifier.fillMaxWidth(),
                    shape = AppShapes.InputField,
                    colors = appFieldColors(),
                )
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(14.dp))
                        .background(Color.White.copy(alpha = 0.05f))
                        .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(14.dp))
                        .padding(12.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    SummaryStatRow("Prompt Blocks", "${preview.totalBlockCount} (${preview.enabledBlockCount} enabled)")
                    SummaryStatRow("Prompt Order", if (preview.matchedPromptOrder) "Matched" else "Default order")
                    SummaryStatRow("Depth Injections", "${preview.depthInjectionCount}")
                    if (preview.preset.regexes.isNotEmpty()) {
                        SummaryStatRow("Regex Scripts", "${preview.preset.regexes.size}")
                    }
                    SummaryStatRow(
                        "Samplers",
                        buildList {
                            preview.preset.samplers.temperature?.let { add("T ${String.format(Locale.US, "%.2f", it)}") }
                            preview.preset.samplers.topP?.let { add("TopP ${String.format(Locale.US, "%.2f", it)}") }
                            preview.preset.samplers.maxResponseTokens?.let { add("Max $it") }
                        }.joinToString(" · ").ifBlank { "Default" }
                    )
                }
                if (preview.warnings.isNotEmpty()) {
                    Text(
                        text = preview.warnings.joinToString("\n"),
                        fontSize = 11.5.sp,
                        color = Color.White.copy(alpha = 0.65f),
                    )
                }
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.End,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    PresetPillButton("Cancel", primary = false, onClick = { importPreview = null })
                    Spacer(Modifier.width(8.dp))
                    PresetPillButton(
                        text = "Import & Activate",
                        primary = true,
                        onClick = {
                            val finalPreset = preview.preset.copy(
                                name = editableName.trim().ifBlank { preview.preset.name },
                                updatedAt = System.currentTimeMillis(),
                            )
                            persistPresets(
                                updatedList = allPresets + finalPreset,
                                newActiveId = finalPreset.id,
                            )
                            selectedPresetId = finalPreset.id
                            draftPreset = finalPreset
                            importPreview = null
                            haptics.perform(HapticPattern.Success)
                            toaster.show("Imported \"${finalPreset.name}\"", type = ToastType.Success)
                        },
                    )
                }
            }
        }
    }

    // POPUP 3: New / Save As Preset Dialog (Beginner-friendly Simple Prompt + Clone + Blank)
    if (showNewPresetDialog) {
        var nameInput by remember {
            mutableStateOf(if (newPresetIsSaveAs && draftPreset != null) "${draftPreset!!.name} Copy" else "")
        }
        var starterMode by remember {
            mutableStateOf(
                if (newPresetIsSaveAs && draftPreset != null) NewPresetMode.CLONE else NewPresetMode.SIMPLE
            )
        }
        var simplePromptText by remember { mutableStateOf("") }

        PresetGlassDialog(
            title = if (newPresetIsSaveAs) "Save Preset As" else "New Prompt Preset",
            subtitle = if (newPresetIsSaveAs) {
                "Save your edits as a separate preset"
            } else {
                "Start simple with your own instructions, or clone an existing preset"
            },
            onDismiss = { showNewPresetDialog = false },
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                OutlinedTextField(
                    value = nameInput,
                    onValueChange = { nameInput = it },
                    label = { Text("Preset Name") },
                    placeholder = { Text("e.g. Vivid Roleplay, Concise Narrator") },
                    singleLine = true,
                    keyboardOptions = SentenceCapitalizationKeyboardOptions,
                    modifier = Modifier.fillMaxWidth(),
                    shape = AppShapes.InputField,
                    colors = appFieldColors(),
                )

                if (!newPresetIsSaveAs) {
                    val modes = buildList {
                        add(NewPresetMode.SIMPLE to "Simple")
                        if (draftPreset != null) add(NewPresetMode.CLONE to "Clone Current")
                        add(NewPresetMode.BLANK to "Blank")
                    }
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(10.dp))
                            .background(Color.White.copy(alpha = 0.05f))
                            .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(10.dp))
                            .padding(3.dp),
                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        modes.forEach { (mode, label) ->
                            val selected = starterMode == mode
                            Box(
                                modifier = Modifier
                                    .weight(1f)
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(if (selected) Color(0xFF000000) else Color.Transparent)
                                    .then(
                                        if (selected) Modifier.border(0.5.dp, LiquidGlassTokens.SpecularBorderBrush, RoundedCornerShape(8.dp))
                                        else Modifier
                                    )
                                    .clickable {
                                        haptics.perform(HapticPattern.Pop)
                                        starterMode = mode
                                    }
                                    .padding(vertical = 7.dp),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    text = label,
                                    fontSize = 11.5.sp,
                                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                                    color = if (selected) Color.White else Color.White.copy(alpha = 0.58f),
                                )
                            }
                        }
                    }

                    if (starterMode == NewPresetMode.SIMPLE) {
                        OutlinedTextField(
                            value = simplePromptText,
                            onValueChange = { simplePromptText = it },
                            label = { Text("Main Instructions (Optional)") },
                            placeholder = { Text("Write {{char}}'s responses in vivid third person...") },
                            keyboardOptions = SentenceCapitalizationKeyboardOptions,
                            minLines = 3,
                            maxLines = 6,
                            modifier = Modifier.fillMaxWidth(),
                            shape = AppShapes.InputField,
                            colors = appFieldColors(),
                        )
                    }
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.End,
                ) {
                    PresetPillButton("Cancel", primary = false, onClick = { showNewPresetDialog = false })
                    Spacer(Modifier.width(8.dp))
                    PresetPillButton(
                        text = if (newPresetIsSaveAs) "Save As" else "Create",
                        primary = true,
                        onClick = {
                            val finalName = nameInput.trim().ifBlank { "Untitled Preset" }
                            val created = when {
                                newPresetIsSaveAs || starterMode == NewPresetMode.CLONE -> {
                                    (draftPreset ?: ChatPreset(name = finalName)).copy(
                                        id = UUID.randomUUID().toString(),
                                        name = finalName,
                                        updatedAt = System.currentTimeMillis(),
                                    )
                                }
                                starterMode == NewPresetMode.SIMPLE -> {
                                    ChatPreset(
                                        name = finalName,
                                        prompts = defaultChatPresetBlocks(mainPromptContent = simplePromptText.trim()),
                                        samplers = PresetSamplers(enabled = false),
                                    )
                                }
                                else -> {
                                    ChatPreset(
                                        name = finalName,
                                        prompts = defaultChatPresetBlocks(),
                                        samplers = PresetSamplers(enabled = false),
                                    )
                                }
                            }
                            persistPresets(
                                updatedList = allPresets + created,
                                newActiveId = created.id,
                            )
                            selectedPresetId = created.id
                            draftPreset = created
                            showNewPresetDialog = false
                            haptics.perform(HapticPattern.Success)
                            toaster.show("Created \"$finalName\"", type = ToastType.Success)
                        },
                    )
                }
            }
        }
    }

    // Rename Dialog
    if (showRenameDialog && draftPreset != null) {
        var renameValue by remember(draftPreset?.id) { mutableStateOf(draftPreset!!.name) }
        PresetGlassDialog(
            title = "Rename Preset",
            subtitle = "Update the display name for this preset",
            onDismiss = { showRenameDialog = false },
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                OutlinedTextField(
                    value = renameValue,
                    onValueChange = { renameValue = it },
                    label = { Text("Preset Name") },
                    singleLine = true,
                    keyboardOptions = SentenceCapitalizationKeyboardOptions,
                    modifier = Modifier.fillMaxWidth(),
                    shape = AppShapes.InputField,
                    colors = appFieldColors(),
                )
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                    PresetPillButton("Cancel", primary = false, onClick = { showRenameDialog = false })
                    Spacer(Modifier.width(8.dp))
                    PresetPillButton(
                        text = "Save",
                        primary = true,
                        onClick = {
                            val updatedName = renameValue.trim().ifBlank { return@PresetPillButton }
                            val updated = draftPreset!!.copy(name = updatedName, updatedAt = System.currentTimeMillis())
                            draftPreset = updated
                            persistPresets(
                                updatedList = allPresets.map { if (it.id == updated.id) updated else it },
                                newActiveId = normalizedDisplay.activeChatPresetId,
                            )
                            showRenameDialog = false
                            haptics.perform(HapticPattern.Success)
                        },
                    )
                }
            }
        }
    }

    // POPUP 4: Edit or Create Prompt Block Dialog
    val activeBlockDialogTarget = editingBlock
    if ((activeBlockDialogTarget != null || showAddBlockDialog) && draftPreset != null) {
        val isCreating = showAddBlockDialog && activeBlockDialogTarget == null
        val initial = activeBlockDialogTarget ?: PresetPromptBlock(
            identifier = UUID.randomUUID().toString(),
            name = "",
            role = PresetBlockRole.SYSTEM,
            content = "",
            enabled = true,
            injectionPosition = PresetBlockPosition.RELATIVE,
            injectionDepth = 2,
            injectionOrder = 100,
        )
        PromptBlockEditorDialog(
            block = initial,
            isCreating = isCreating,
            isAfterHistoryByDefault = isCreating,
            onDismiss = {
                editingBlock = null
                showAddBlockDialog = false
            },
            onSave = { savedBlock, insertPlacement ->
                val cur = draftPreset ?: return@PromptBlockEditorDialog
                val updatedPrompts = if (isCreating) {
                    val list = cur.prompts.toMutableList()
                    val historyIdx = list.indexOfFirst { it.identifier == StandardPresetMarkers.CHAT_HISTORY }
                    when {
                        savedBlock.injectionPosition == PresetBlockPosition.IN_CHAT_DEPTH -> list.add(savedBlock)
                        insertPlacement == 0 && historyIdx >= 0 -> list.add(historyIdx, savedBlock)
                        else -> list.add(savedBlock)
                    }
                    list
                } else {
                    cur.prompts.map { if (it.identifier == savedBlock.identifier) savedBlock else it }
                }
                draftPreset = cur.copy(prompts = updatedPrompts)
                editingBlock = null
                showAddBlockDialog = false
                haptics.perform(HapticPattern.Pop)
            },
            onDelete = if (!isCreating && !initial.marker && initial.identifier !in StandardPresetMarkers.BUILT_IN_SYSTEM_SLOTS) {
                {
                    val cur = draftPreset ?: return@PromptBlockEditorDialog
                    draftPreset = cur.copy(prompts = cur.prompts.filterNot { it.identifier == initial.identifier })
                    editingBlock = null
                    haptics.perform(HapticPattern.Pop)
                }
            } else null,
        )
    }

    // POPUP 5: Delete Confirmation Dialog (Red destructive action)
    DomChatDestructiveConfirmDialog(
        visible = showDeleteConfirm && savedPreset != null,
        title = "Delete \"${savedPreset?.name.orEmpty()}\"?",
        consequence = "This cannot be undone. Chats using this preset will fall back to Default.",
        onConfirm = { deleteCurrent() },
        onDismiss = { showDeleteConfirm = false },
    )

    // POPUP 6: Create / Edit SillyTavern Regex Script Dialog
    val activeRegexEdit = editingRegexTarget
    val activeRegexCreateScope = creatingRegexScope
    if (activeRegexEdit != null || activeRegexCreateScope != null) {
        val scopeKey = activeRegexEdit?.first ?: activeRegexCreateScope ?: "global"
        val isCreating = activeRegexEdit == null
        val initialRule = activeRegexEdit?.second ?: PresetRegexRule(
            id = UUID.randomUUID().toString(),
            scriptName = "",
            enabled = true,
            findRegex = "",
            replaceString = "",
            placement = listOf(PresetRegexRule.PLACEMENT_AI_OUTPUT),
            markdownOnly = true,
            promptOnly = false,
        )
        RegexRuleEditorDialog(
            rule = initialRule,
            isCreating = isCreating,
            scopeLabel = if (scopeKey == "preset") "Preset Regex" else "Global Regex",
            onDismiss = {
                editingRegexTarget = null
                creatingRegexScope = null
            },
            onSave = { savedRule ->
                if (scopeKey == "preset") {
                    val cur = draftPreset
                    if (cur != null) {
                        val updated = if (isCreating) cur.regexes + savedRule else cur.regexes.map { if (it.id == savedRule.id) savedRule else it }
                        draftPreset = cur.copy(regexes = updated)
                    }
                } else {
                    val updated = if (isCreating) globalRegexes + savedRule else globalRegexes.map { if (it.id == savedRule.id) savedRule else it }
                    persistGlobalRegexes(updated)
                }
                editingRegexTarget = null
                creatingRegexScope = null
                haptics.perform(HapticPattern.Pop)
            },
            onExportSingle = if (!isCreating) {
                { ruleToExport ->
                    haptics.perform(HapticPattern.Pop)
                    pendingRegexExportJson = SillyTavernRegexCodec.exportSingleRegexJson(ruleToExport)
                    val safe = ruleToExport.scriptName.ifBlank { "regex_script" }.replace(Regex("[^a-zA-Z0-9._-]+"), "_")
                    exportRegexLauncher.launch("regex-$safe.json")
                }
            } else null,
            onDelete = if (!isCreating) {
                {
                    if (scopeKey == "preset") {
                        val cur = draftPreset
                        if (cur != null) {
                            draftPreset = cur.copy(regexes = cur.regexes.filterNot { it.id == initialRule.id })
                        }
                    } else {
                        persistGlobalRegexes(globalRegexes.filterNot { it.id == initialRule.id })
                    }
                    editingRegexTarget = null
                    haptics.perform(HapticPattern.Pop)
                }
            } else null,
        )
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun PromptBlockEditorDialog(
    block: PresetPromptBlock,
    isCreating: Boolean,
    isAfterHistoryByDefault: Boolean,
    onDismiss: () -> Unit,
    onSave: (PresetPromptBlock, Int) -> Unit, // placement: 0 = Before Chat, 1 = After Chat
    onDelete: (() -> Unit)? = null,
) {
    val haptics = rememberPremiumHaptics()
    var name by remember(block.identifier) { mutableStateOf(block.name) }
    var role by remember(block.identifier) { mutableStateOf(block.role) }
    var position by remember(block.identifier) { mutableStateOf(block.injectionPosition) }
    var relativePlacement by remember(block.identifier) { mutableIntStateOf(if (isAfterHistoryByDefault) 1 else 0) }
    var depthText by remember(block.identifier) { mutableStateOf(block.injectionDepth.toString()) }
    var content by remember(block.identifier) { mutableStateOf(block.content) }
    var enabled by remember(block.identifier) { mutableStateOf(block.enabled) }

    PresetGlassDialog(
        title = when {
            block.marker -> block.name
            isCreating -> "Add Prompt Block"
            else -> "Edit Prompt Block"
        },
        subtitle = if (block.marker) {
            "Dynamic marker slot (drag in list to reposition)"
        } else {
            "Customize role, placement, and instructions"
        },
        onDismiss = onDismiss,
    ) {
        if (block.marker) {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(
                    text = StandardPresetMarkers.subtitleForMarker(block.identifier),
                    fontSize = 13.sp,
                    color = Color.White.copy(alpha = 0.78f),
                    lineHeight = 19.sp,
                )
                if (block.identifier != StandardPresetMarkers.CHAT_HISTORY) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(14.dp))
                            .background(Color.White.copy(alpha = 0.05f))
                            .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(14.dp))
                            .padding(horizontal = 12.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween,
                    ) {
                        Text("Include in prompt", fontSize = 13.sp, fontWeight = FontWeight.Medium, color = Color.White)
                        HapticSwitch(checked = enabled, onCheckedChange = { enabled = it })
                    }
                }
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                    PresetPillButton("Done", primary = true, onClick = { onSave(block.copy(enabled = enabled), 0) })
                }
            }
        } else {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(max = 460.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(11.dp),
            ) {
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it },
                    label = { Text("Block Name") },
                    placeholder = { Text("e.g. Writing Style, Formatting Rules") },
                    singleLine = true,
                    keyboardOptions = SentenceCapitalizationKeyboardOptions,
                    modifier = Modifier.fillMaxWidth(),
                    shape = AppShapes.InputField,
                    colors = appFieldColors(),
                )

                // Role segmented control
                Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
                    Text("Role", fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold, color = Color.White.copy(alpha = 0.6f))
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(10.dp))
                            .background(Color.White.copy(alpha = 0.05f))
                            .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(10.dp))
                            .padding(3.dp),
                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        listOf(
                            PresetBlockRole.SYSTEM to "System",
                            PresetBlockRole.USER to "User",
                            PresetBlockRole.ASSISTANT to "Assistant",
                        ).forEach { (opt, label) ->
                            val selected = role == opt
                            Box(
                                modifier = Modifier
                                    .weight(1f)
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(if (selected) Color(0xFF000000) else Color.Transparent)
                                    .then(
                                        if (selected) Modifier.border(0.5.dp, LiquidGlassTokens.SpecularBorderBrush, RoundedCornerShape(8.dp))
                                        else Modifier
                                    )
                                    .clickable {
                                        haptics.perform(HapticPattern.Pop)
                                        role = opt
                                    }
                                    .padding(vertical = 7.dp),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    text = label,
                                    fontSize = 12.sp,
                                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                                    color = if (selected) Color.White else Color.White.copy(alpha = 0.58f),
                                )
                            }
                        }
                    }
                }

                // Placement (Relative vs In-Chat @ Depth)
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("Placement", fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold, color = Color.White.copy(alpha = 0.6f))
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        if (isCreating) {
                            PresetPillButton(
                                text = "Before Chat",
                                primary = position == PresetBlockPosition.RELATIVE && relativePlacement == 0,
                                onClick = {
                                    position = PresetBlockPosition.RELATIVE
                                    relativePlacement = 0
                                },
                            )
                            PresetPillButton(
                                text = "After Chat",
                                primary = position == PresetBlockPosition.RELATIVE && relativePlacement == 1,
                                onClick = {
                                    position = PresetBlockPosition.RELATIVE
                                    relativePlacement = 1
                                },
                            )
                        } else {
                            PresetPillButton(
                                text = "In Stack Order",
                                primary = position == PresetBlockPosition.RELATIVE,
                                onClick = { position = PresetBlockPosition.RELATIVE },
                            )
                        }
                        PresetPillButton(
                            text = "In-Chat @ Depth",
                            primary = position == PresetBlockPosition.IN_CHAT_DEPTH,
                            onClick = { position = PresetBlockPosition.IN_CHAT_DEPTH },
                        )
                    }

                    if (position == PresetBlockPosition.IN_CHAT_DEPTH) {
                        OutlinedTextField(
                            value = depthText,
                            onValueChange = { raw -> depthText = raw.filter { it.isDigit() }.take(3) },
                            label = { Text("Depth (0 = very end of chat)") },
                            singleLine = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                            modifier = Modifier.fillMaxWidth(),
                            shape = AppShapes.InputField,
                            colors = appFieldColors(),
                        )
                    }
                }

                // Content editor + macro chips
                OutlinedTextField(
                    value = content,
                    onValueChange = { content = it },
                    label = { Text("Prompt Content") },
                    placeholder = { Text("Write instructions here... Supports {{char}}, {{user}}, {{persona}}") },
                    keyboardOptions = SentenceCapitalizationKeyboardOptions,
                    minLines = 4,
                    maxLines = 8,
                    textStyle = MaterialTheme.typography.bodySmall.copy(
                        fontFamily = FontFamily.Monospace,
                        lineHeight = 19.sp,
                        color = Color.White,
                    ),
                    modifier = Modifier.fillMaxWidth(),
                    shape = AppShapes.InputField,
                    colors = appFieldColors(),
                )

                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    listOf("{{char}}", "{{user}}", "{{persona}}", "{{scenario}}", "{{time}}").forEach { macro ->
                        Box(
                            modifier = Modifier
                                .clip(RoundedCornerShape(8.dp))
                                .background(Color.White.copy(alpha = 0.07f))
                                .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(8.dp))
                                .clickable {
                                    haptics.perform(HapticPattern.Pop)
                                    content = if (content.isEmpty() || content.endsWith(" ") || content.endsWith("\n")) {
                                        content + macro
                                    } else {
                                        "$content $macro"
                                    }
                                }
                                .padding(horizontal = 8.dp, vertical = 4.dp),
                        ) {
                            Text(macro, fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = Color.White.copy(alpha = 0.88f))
                        }
                    }
                }

                Spacer(Modifier.height(4.dp))

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (onDelete != null) {
                        Box(
                            modifier = Modifier
                                .clip(RoundedCornerShape(999.dp))
                                .background(DestructiveRed.copy(alpha = 0.14f))
                                .border(0.5.dp, DestructiveRed.copy(alpha = 0.45f), RoundedCornerShape(999.dp))
                                .clickable { onDelete() }
                                .padding(horizontal = 12.dp, vertical = 7.dp),
                        ) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(4.dp),
                            ) {
                                Icon(Icons.Rounded.Delete, null, tint = DestructiveRed, modifier = Modifier.size(14.dp))
                                Text("Delete", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = DestructiveRed)
                            }
                        }
                    } else {
                        Spacer(Modifier.width(1.dp))
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        PresetPillButton("Cancel", primary = false, onClick = onDismiss)
                        PresetPillButton(
                            text = if (isCreating) "Add Block" else "Save Block",
                            primary = true,
                            onClick = {
                                val updated = block.copy(
                                    name = name.trim().ifBlank { "Custom Prompt" },
                                    role = role,
                                    content = content,
                                    enabled = enabled,
                                    injectionPosition = position,
                                    injectionDepth = depthText.toIntOrNull()?.coerceAtLeast(0) ?: 0,
                                )
                                onSave(updated, relativePlacement)
                            },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun SamplerSliderRow(
    title: String,
    subtitle: String,
    value: Float?,
    defaultValue: Float,
    range: ClosedFloatingPointRange<Float>,
    onValueChange: (Float) -> Unit,
    onReset: () -> Unit,
) {
    val displayValue = value ?: defaultValue
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 14.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Text(title, fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold, color = Color.White)
                Text(subtitle, fontSize = 11.5.sp, color = Color.White.copy(alpha = 0.54f))
            }
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                PresetMiniTag(
                    if (value != null) String.format(Locale.US, "%.2f", value) else "Auto"
                )
                if (value != null) {
                    Text(
                        text = "Reset",
                        fontSize = 11.sp,
                        color = Color.White.copy(alpha = 0.55f),
                        modifier = Modifier
                            .clip(RoundedCornerShape(6.dp))
                            .clickable { onReset() }
                            .padding(horizontal = 4.dp, vertical = 2.dp),
                    )
                }
            }
        }
        DomChatSlider(
            value = displayValue.coerceIn(range.start, range.endInclusive),
            onValueChange = { raw ->
                val snapped = (raw * 100f).roundToInt() / 100f
                onValueChange(snapped)
            },
            valueRange = range,
            modifier = Modifier.fillMaxWidth(),
        )
    }
}

@Composable
private fun PresetGlassDialog(
    title: String,
    subtitle: String,
    onDismiss: () -> Unit,
    content: @Composable () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
        containerColor = Color.Transparent,
        confirmButton = {},
        text = {
            ApplyDialogWindowBlur()
            Column(
                modifier = Modifier
                    .fillMaxWidth(0.92f)
                    .clip(RoundedCornerShape(22.dp))
                    .background(GlassDialogBg)
                    .border(0.5.dp, LiquidGlassTokens.SpecularBorderBrush, RoundedCornerShape(22.dp))
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(title, fontSize = 16.sp, fontWeight = FontWeight.Bold, color = Color.White)
                        Text(subtitle, fontSize = 12.sp, color = Color.White.copy(alpha = 0.58f))
                    }
                    IconButton(onClick = onDismiss, modifier = Modifier.size(30.dp)) {
                        Icon(Icons.Rounded.Close, contentDescription = "Close", tint = Color.White.copy(alpha = 0.8f), modifier = Modifier.size(18.dp))
                    }
                }
                HorizontalDivider(color = Color.White.copy(alpha = 0.10f), thickness = 0.5.dp)
                content()
            }
        },
    )
}

@Composable
private fun PresetSwitcherRow(
    title: String,
    subtitle: String,
    selected: Boolean,
    showStBadge: Boolean = false,
    onClick: () -> Unit,
) {
    val shape = RoundedCornerShape(14.dp)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(if (selected) Color.White.copy(alpha = 0.10f) else Color.White.copy(alpha = 0.04f))
            .border(
                width = if (selected) 0.75.dp else 0.5.dp,
                brush = if (selected) LiquidGlassTokens.SpecularBorderBrush else LiquidGlassTokens.SpecularBorderSubtle,
                shape = shape,
            )
            .clickable { onClick() }
            .padding(horizontal = 12.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(title, fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (showStBadge) PresetMiniTag("ST")
            }
            Text(subtitle, fontSize = 11.5.sp, color = Color.White.copy(alpha = 0.56f), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        if (selected) {
            Icon(Icons.Rounded.Check, contentDescription = "Selected", tint = Color.White, modifier = Modifier.size(18.dp))
        }
    }
}

@Composable
private fun PresetPillButton(
    text: String,
    primary: Boolean,
    onClick: () -> Unit,
) {
    val shape = RoundedCornerShape(999.dp)
    Box(
        modifier = Modifier
            .clip(shape)
            .background(if (primary) Color.White.copy(alpha = 0.18f) else Color.White.copy(alpha = 0.06f))
            .border(
                width = 0.5.dp,
                brush = if (primary) LiquidGlassTokens.SpecularBorderBrush else LiquidGlassTokens.SpecularBorderSubtle,
                shape = shape,
            )
            .clickable { onClick() }
            .padding(horizontal = 12.dp, vertical = 7.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = text,
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            color = Color.White,
            maxLines = 1,
        )
    }
}

@Composable
private fun PresetActionCardButton(
    title: String,
    subtitle: String,
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    primary: Boolean,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    val shape = RoundedCornerShape(14.dp)
    Surface(
        onClick = onClick,
        shape = shape,
        color = if (primary) Color.White.copy(alpha = 0.12f) else Color.White.copy(alpha = 0.04f),
        border = BorderStroke(
            width = if (primary) 0.75.dp else 0.5.dp,
            brush = if (primary) LiquidGlassTokens.SpecularBorderBrush else LiquidGlassTokens.SpecularBorderSubtle,
        ),
        modifier = modifier,
    ) {
        Column(
            modifier = Modifier.padding(12.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Icon(icon, contentDescription = null, tint = Color.White, modifier = Modifier.size(18.dp))
            Text(title, fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = Color.White)
            Text(subtitle, fontSize = 11.sp, color = Color.White.copy(alpha = 0.56f))
        }
    }
}

@Composable
private fun SectionLabel(text: String) {
    Text(
        text = text,
        fontSize = 11.5.sp,
        fontWeight = FontWeight.SemiBold,
        letterSpacing = 0.6.sp,
        color = Color.White.copy(alpha = 0.56f),
        modifier = Modifier.padding(start = 4.dp),
    )
}

@Composable
private fun SummaryStatRow(label: String, value: String) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, fontSize = 12.sp, color = Color.White.copy(alpha = 0.65f))
        Text(value, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Color.White)
    }
}

private fun postProcessingDescription(mode: PromptPostProcessingMode): String = when (mode) {
    PromptPostProcessingMode.NONE -> "Send prompt roles exactly as ordered."
    PromptPostProcessingMode.MERGE_CONSECUTIVE -> "Combines back-to-back messages with the same role."
    PromptPostProcessingMode.SEMI_STRICT -> "Recommended: keeps leading system prompts together and converts mid-chat system injections to user messages."
    PromptPostProcessingMode.STRICT -> "Semi-Strict plus guarantees a user turn starts the chat before any assistant greeting."
    PromptPostProcessingMode.SINGLE_USER -> "Flattens all messages into one combined user message."
}

@Composable
private fun RegexSectionHeaderRow(
    title: String,
    count: Int,
    onImport: () -> Unit,
    onAdd: () -> Unit,
    onExportAll: (() -> Unit)? = null,
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            modifier = Modifier.weight(1f),
        ) {
            SectionLabel(title)
            if (count > 0) {
                PresetMiniTag("$count")
            }
        }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            if (onExportAll != null) {
                IconButton(
                    onClick = onExportAll,
                    modifier = Modifier.size(30.dp),
                ) {
                    Icon(
                        imageVector = Icons.Rounded.FileUpload,
                        contentDescription = "Export regex scripts",
                        tint = Color.White.copy(alpha = 0.78f),
                        modifier = Modifier.size(16.dp),
                    )
                }
            }
            PresetPillButton(text = "Import ST", primary = false, onClick = onImport)
            PresetPillButton(text = "+ Add", primary = true, onClick = onAdd)
        }
    }
}

@Composable
private fun RegexEmptyCard(message: String) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(Color.White.copy(alpha = 0.03f))
            .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(14.dp))
            .padding(14.dp),
    ) {
        Text(
            text = message,
            fontSize = 12.sp,
            color = Color.White.copy(alpha = 0.54f),
            lineHeight = 17.sp,
        )
    }
}

@Composable
private fun PresetRegexRuleCard(
    rule: PresetRegexRule,
    scopeBadge: String,
    onToggle: (Boolean) -> Unit,
    onClick: () -> Unit,
) {
    val patternError = remember(rule.findRegex) {
        SillyTavernRegexCodec.validateFindRegex(rule.findRegex)
    }
    val rowShape = RoundedCornerShape(14.dp)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(rowShape)
            .background(Color(0xFF000000))
            .border(
                width = 0.5.dp,
                brush = LiquidGlassTokens.SpecularBorderSubtle,
                shape = rowShape,
            )
            .clickable { onClick() }
            .padding(horizontal = 12.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Text(
                    text = rule.scriptName.ifBlank { "Untitled Regex" },
                    fontSize = 13.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = if (rule.enabled) Color.White else Color.White.copy(alpha = 0.45f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false),
                )
                PresetMiniTag(
                    when {
                        rule.markdownOnly && !rule.promptOnly -> "Display"
                        rule.promptOnly && !rule.markdownOnly -> "Prompt"
                        rule.markdownOnly && rule.promptOnly -> "Both"
                        else -> scopeBadge
                    }
                )
            }
            Text(
                text = rule.findRegex.ifBlank { "Tap to set pattern" },
                fontSize = 11.5.sp,
                fontFamily = if (rule.findRegex.isNotBlank()) FontFamily.Monospace else FontFamily.Default,
                color = if (patternError != null) DestructiveRed else Color.White.copy(alpha = 0.52f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        HapticSwitch(
            checked = rule.enabled,
            onCheckedChange = onToggle,
        )
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun RegexRuleEditorDialog(
    rule: PresetRegexRule,
    isCreating: Boolean,
    scopeLabel: String,
    onDismiss: () -> Unit,
    onSave: (PresetRegexRule) -> Unit,
    onExportSingle: ((PresetRegexRule) -> Unit)? = null,
    onDelete: (() -> Unit)? = null,
) {
    val haptics = rememberPremiumHaptics()
    var scriptName by remember(rule.id) { mutableStateOf(rule.scriptName) }
    var findRegex by remember(rule.id) { mutableStateOf(rule.findRegex) }
    var replaceString by remember(rule.id) { mutableStateOf(rule.replaceString) }
    var placements by remember(rule.id) { mutableStateOf(rule.placement.toSet()) }
    var markdownOnly by remember(rule.id) { mutableStateOf(rule.markdownOnly) }
    var promptOnly by remember(rule.id) { mutableStateOf(rule.promptOnly) }
    var runOnEdit by remember(rule.id) { mutableStateOf(rule.runOnEdit) }
    var minDepthText by remember(rule.id) { mutableStateOf(rule.minDepth?.toString().orEmpty()) }
    var maxDepthText by remember(rule.id) { mutableStateOf(rule.maxDepth?.toString().orEmpty()) }
    var trimStringsText by remember(rule.id) { mutableStateOf(rule.trimStrings.joinToString("\n")) }
    var showAdvanced by remember(rule.id) { mutableStateOf(rule.minDepth != null || rule.maxDepth != null || rule.trimStrings.isNotEmpty()) }

    val regexError = remember(findRegex) {
        SillyTavernRegexCodec.validateFindRegex(findRegex)
    }

    fun buildCurrentRule(): PresetRegexRule = rule.copy(
        scriptName = scriptName.trim().ifBlank { "Untitled Regex" },
        findRegex = findRegex,
        replaceString = replaceString,
        placement = placements.toList().ifEmpty { listOf(PresetRegexRule.PLACEMENT_AI_OUTPUT) },
        markdownOnly = markdownOnly,
        promptOnly = promptOnly,
        runOnEdit = runOnEdit,
        minDepth = minDepthText.trim().toIntOrNull(),
        maxDepth = maxDepthText.trim().toIntOrNull(),
        trimStrings = trimStringsText.lines().filter { it.isNotEmpty() },
    )

    PresetGlassDialog(
        title = if (isCreating) "Add $scopeLabel" else "Edit $scopeLabel",
        subtitle = "SillyTavern compatible (/pattern/gi, {{match}}, \$1, HTML/CSS)",
        onDismiss = onDismiss,
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(max = 480.dp)
                .verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(11.dp),
        ) {
            OutlinedTextField(
                value = scriptName,
                onValueChange = { scriptName = it },
                label = { Text("Script Name") },
                placeholder = { Text("e.g. Colored Dialogue, Status Dropdown") },
                singleLine = true,
                keyboardOptions = SentenceCapitalizationKeyboardOptions,
                modifier = Modifier.fillMaxWidth(),
                shape = AppShapes.InputField,
                colors = appFieldColors(),
            )

            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                OutlinedTextField(
                    value = findRegex,
                    onValueChange = { findRegex = it },
                    label = { Text("Find Regex") },
                    placeholder = { Text("""e.g. /"([^"]+)"/g""") },
                    isError = regexError != null,
                    minLines = 2,
                    maxLines = 4,
                    textStyle = MaterialTheme.typography.bodySmall.copy(
                        fontFamily = FontFamily.Monospace,
                        color = Color.White,
                    ),
                    modifier = Modifier.fillMaxWidth(),
                    shape = AppShapes.InputField,
                    colors = appFieldColors(),
                )
                if (regexError != null) {
                    Text(
                        text = "Invalid regex: $regexError",
                        fontSize = 11.sp,
                        color = DestructiveRed,
                        modifier = Modifier.padding(start = 4.dp),
                    )
                }
            }

            OutlinedTextField(
                value = replaceString,
                onValueChange = { replaceString = it },
                label = { Text("Replace With") },
                placeholder = { Text("HTML, CSS, or replacement text (empty = strip match)") },
                minLines = 3,
                maxLines = 7,
                textStyle = MaterialTheme.typography.bodySmall.copy(
                    fontFamily = FontFamily.Monospace,
                    lineHeight = 18.sp,
                    color = Color.White,
                ),
                modifier = Modifier.fillMaxWidth(),
                shape = AppShapes.InputField,
                colors = appFieldColors(),
            )

            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                listOf("{{match}}", "\$1", "\$2", "<details><summary>...</summary>{{match}}</details>").forEach { snippet ->
                    val label = if (snippet.startsWith("<details>")) "<details>" else snippet
                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(8.dp))
                            .background(Color.White.copy(alpha = 0.07f))
                            .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(8.dp))
                            .clickable {
                                haptics.perform(HapticPattern.Pop)
                                replaceString += snippet
                            }
                            .padding(horizontal = 8.dp, vertical = 4.dp),
                    ) {
                        Text(label, fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = Color.White.copy(alpha = 0.88f))
                    }
                }
            }

            // Applies To (ST placement)
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("Applies To", fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold, color = Color.White.copy(alpha = 0.6f))
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    listOf(
                        PresetRegexRule.PLACEMENT_AI_OUTPUT to "AI Output",
                        PresetRegexRule.PLACEMENT_USER_INPUT to "User Input",
                        PresetRegexRule.PLACEMENT_REASONING to "Reasoning",
                    ).forEach { (code, label) ->
                        val selected = code in placements || (code == PresetRegexRule.PLACEMENT_USER_INPUT && 0 in placements)
                        PresetPillButton(
                            text = label,
                            primary = selected,
                            onClick = {
                                haptics.perform(HapticPattern.Pop)
                                placements = if (selected) placements - code - (if (code == 1) 0 else -1) else placements + code
                            },
                        )
                    }
                }
            }

            // Mode toggles
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("Mode", fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold, color = Color.White.copy(alpha = 0.6f))
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    PresetPillButton(
                        text = "Display Only",
                        primary = markdownOnly,
                        onClick = {
                            haptics.perform(HapticPattern.Pop)
                            markdownOnly = !markdownOnly
                        },
                    )
                    PresetPillButton(
                        text = "Prompt Only",
                        primary = promptOnly,
                        onClick = {
                            haptics.perform(HapticPattern.Pop)
                            promptOnly = !promptOnly
                        },
                    )
                    PresetPillButton(
                        text = "Run on Edit",
                        primary = runOnEdit,
                        onClick = {
                            haptics.perform(HapticPattern.Pop)
                            runOnEdit = !runOnEdit
                        },
                    )
                }
            }

            // Collapsible Advanced (Depth & Trim Strings)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(10.dp))
                    .background(Color.White.copy(alpha = 0.04f))
                    .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(10.dp))
                    .clickable {
                        haptics.perform(HapticPattern.Pop)
                        showAdvanced = !showAdvanced
                    }
                    .padding(horizontal = 10.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text("Advanced (Depth & Trim Strings)", fontSize = 12.sp, fontWeight = FontWeight.Medium, color = Color.White.copy(alpha = 0.78f))
                Icon(
                    imageVector = if (showAdvanced) Icons.Rounded.KeyboardArrowUp else Icons.Rounded.KeyboardArrowDown,
                    contentDescription = null,
                    tint = Color.White.copy(alpha = 0.65f),
                    modifier = Modifier.size(18.dp),
                )
            }

            AnimatedVisibility(visible = showAdvanced) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        OutlinedTextField(
                            value = minDepthText,
                            onValueChange = { raw -> minDepthText = raw.filter { it.isDigit() }.take(4) },
                            label = { Text("Min Depth") },
                            placeholder = { Text("None") },
                            singleLine = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                            modifier = Modifier.weight(1f),
                            shape = AppShapes.InputField,
                            colors = appFieldColors(),
                        )
                        OutlinedTextField(
                            value = maxDepthText,
                            onValueChange = { raw -> maxDepthText = raw.filter { it.isDigit() }.take(4) },
                            label = { Text("Max Depth") },
                            placeholder = { Text("None") },
                            singleLine = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                            modifier = Modifier.weight(1f),
                            shape = AppShapes.InputField,
                            colors = appFieldColors(),
                        )
                    }
                    OutlinedTextField(
                        value = trimStringsText,
                        onValueChange = { trimStringsText = it },
                        label = { Text("Trim Out (one per line)") },
                        placeholder = { Text("Optional substrings to strip from {{match}}") },
                        minLines = 2,
                        maxLines = 4,
                        textStyle = MaterialTheme.typography.bodySmall.copy(
                            fontFamily = FontFamily.Monospace,
                            color = Color.White,
                        ),
                        modifier = Modifier.fillMaxWidth(),
                        shape = AppShapes.InputField,
                        colors = appFieldColors(),
                    )
                }
            }

            Spacer(Modifier.height(2.dp))

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    if (onDelete != null) {
                        Box(
                            modifier = Modifier
                                .clip(RoundedCornerShape(999.dp))
                                .background(DestructiveRed.copy(alpha = 0.14f))
                                .border(0.5.dp, DestructiveRed.copy(alpha = 0.45f), RoundedCornerShape(999.dp))
                                .clickable { onDelete() }
                                .padding(horizontal = 11.dp, vertical = 7.dp),
                        ) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(4.dp),
                            ) {
                                Icon(Icons.Rounded.Delete, null, tint = DestructiveRed, modifier = Modifier.size(14.dp))
                                Text("Delete", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = DestructiveRed)
                            }
                        }
                    }
                    if (onExportSingle != null) {
                        IconButton(
                            onClick = { onExportSingle(buildCurrentRule()) },
                            modifier = Modifier.size(32.dp),
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.FileUpload,
                                contentDescription = "Export ST Regex JSON",
                                tint = Color.White.copy(alpha = 0.8f),
                                modifier = Modifier.size(17.dp),
                            )
                        }
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    PresetPillButton("Cancel", primary = false, onClick = onDismiss)
                    PresetPillButton(
                        text = if (isCreating) "Add Rule" else "Save",
                        primary = true,
                        onClick = { onSave(buildCurrentRule()) },
                    )
                }
            }
        }
    }
}
