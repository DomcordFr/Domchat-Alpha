package me.lucid.domchat.ui.pages.setting

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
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
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Block
import androidx.compose.material.icons.rounded.ChatBubbleOutline
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Clear
import androidx.compose.material.icons.rounded.Forum
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.PersonAdd
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Verified
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.decodeFromString
import me.lucid.common.http.urlEncode
import me.lucid.common.platform.PlatformHttpClient
import me.lucid.common.platform.PlatformHttpRequest
import me.lucid.domchat.R
import me.lucid.domchat.data.datastore.SavedJanitorCreator
import me.lucid.domchat.ui.components.chat.formatRoleplayTextWithCdnImages
import me.lucid.domchat.ui.components.richtext.MarkdownBlock
import me.lucid.domchat.ui.components.richtext.RichHtmlCard
import me.lucid.domchat.ui.components.richtext.RichHtmlDetector
import me.lucid.domchat.ui.components.richtext.SimpleHtmlBlock
import me.lucid.domchat.ui.hooks.HapticPattern
import me.lucid.domchat.ui.hooks.rememberPremiumHaptics
import me.lucid.domchat.ui.modifier.fadeEdges
import me.lucid.domchat.ui.theme.AppShapes
import me.lucid.domchat.ui.theme.LiquidGlassTokens
import me.lucid.domchat.ui.theme.appFieldColors
import me.lucid.domchat.utils.JsonInstant
import java.util.Locale

private val JaiPureBlack = Color(0xFF000000)
private val JaiSolidRed = Color(0xFFE53935)
private val JaiNsfwBg = Color(0xFF3A0F1A)
private val JaiNsfwBorder = Color(0xFFFF4D6D)
private val JaiNsfwText = Color(0xFFFF8FA3)
private val JaiLimitedBg = Color(0xFF0D2B22)
private val JaiLimitedBorder = Color(0xFF2DD4BF)
private val JaiLimitedText = Color(0xFF5EEAD4)
private val JaiActionBtnShape = RoundedCornerShape(12.dp)
private val JaiCardBorder = Brush.verticalGradient(
    listOf(
        Color.White.copy(alpha = 0.20f),
        Color.White.copy(alpha = 0.06f),
        Color.White.copy(alpha = 0.02f),
    )
)

@Serializable
data class JanitorCreatorSummary(
    @SerialName("id") val id: String = "",
    @SerialName("name") val name: String = "Creator",
    @SerialName("avatar") val avatar: String = "",
    @SerialName("aboutMe") val aboutMe: String = "",
    @SerialName("cleanBio") val cleanBio: String = "",
    @SerialName("followersCount") val followersCount: Long = 0L,
    @SerialName("isVerified") val isVerified: Boolean = false,
    @SerialName("createdAt") val createdAt: String = "",
    @SerialName("botCount") val botCount: Int = 0,
    @SerialName("totalChats") val totalChats: Long = 0L,
    @SerialName("totalMessages") val totalMessages: Long = 0L,
    @SerialName("recentBots") val recentBots: List<JanitorCharacter> = emptyList(),
)

@Serializable
data class JanitorCreatorsResponse(
    @SerialName("creators") val creators: List<JanitorCreatorSummary> = emptyList(),
)

@Serializable
data class JanitorCreatorProfileResponse(
    @SerialName("id") val id: String = "",
    @SerialName("name") val name: String = "Creator",
    @SerialName("avatar") val avatar: String = "",
    @SerialName("aboutMe") val aboutMe: String = "",
    @SerialName("cleanBio") val cleanBio: String = "",
    @SerialName("followersCount") val followersCount: Long = 0L,
    @SerialName("isVerified") val isVerified: Boolean = false,
    @SerialName("createdAt") val createdAt: String = "",
    @SerialName("botCount") val botCount: Int = 0,
    @SerialName("totalChats") val totalChats: Long = 0L,
    @SerialName("totalMessages") val totalMessages: Long = 0L,
    @SerialName("bots") val bots: List<JanitorCharacter> = emptyList(),
)

@Serializable
private data class JanitorFollowingCreatorRef(
    @SerialName("id") val id: String = "",
    @SerialName("name") val name: String = "",
)

@Serializable
private data class JanitorFollowingRequest(
    @SerialName("creators") val creators: List<JanitorFollowingCreatorRef>,
)

@Serializable
private data class JanitorFollowingResponse(
    @SerialName("creators") val creators: List<JanitorCreatorSummary> = emptyList(),
)

data class JanitorProfileTarget(
    val id: String = "",
    val name: String = "",
    val avatar: String = "",
    val isVerified: Boolean = false,
)

internal fun formatCompactCount(count: Long): String = when {
    count >= 1_000_000_000L -> String.format(Locale.US, "%.1fB", count / 1_000_000_000.0)
    count >= 1_000_000L -> String.format(Locale.US, "%.1fM", count / 1_000_000.0)
    count >= 1_000L -> String.format(Locale.US, "%.1fK", count / 1_000.0)
    else -> count.toString()
}

internal fun isCreatorMatch(saved: SavedJanitorCreator, id: String, name: String): Boolean {
    if (id.isNotBlank() && saved.id.isNotBlank() && saved.id.equals(id, ignoreCase = true)) return true
    if (name.isNotBlank() && saved.name.isNotBlank() && saved.name.equals(name, ignoreCase = true)) return true
    return false
}

@Composable
internal fun JanitorBottomFadeChin(modifier: Modifier = Modifier) {
    Box(
        modifier = modifier
            .fillMaxWidth()
            .height(110.dp)
            .background(
                Brush.verticalGradient(
                    colors = listOf(Color.Transparent, JaiPureBlack)
                )
            )
    )
}

@Composable
internal fun NsfwOrLimitedPill(
    isNsfw: Boolean,
    modifier: Modifier = Modifier,
) {
    val bg = if (isNsfw) JaiNsfwBg else JaiLimitedBg
    val border = if (isNsfw) JaiNsfwBorder.copy(alpha = 0.65f) else JaiLimitedBorder.copy(alpha = 0.65f)
    val textColor = if (isNsfw) JaiNsfwText else JaiLimitedText
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(7.dp))
            .background(bg)
            .border(0.75.dp, border, RoundedCornerShape(7.dp))
            .padding(horizontal = 6.dp, vertical = 2.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = if (isNsfw) "NSFW" else "Limited",
            fontSize = 9.5.sp,
            lineHeight = 11.sp,
            fontWeight = FontWeight.Bold,
            color = textColor,
            maxLines = 1,
        )
    }
}

/**
 * Animated Follow / Following button with spring bounce, smooth border/color shift, and icon+label transition.
 */
@Composable
internal fun AnimatedFollowButton(
    isFollowing: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    compact: Boolean = false,
) {
    val haptics = rememberPremiumHaptics()
    var bounceTrigger by remember { mutableIntStateOf(0) }
    val scale by animateFloatAsState(
        targetValue = if (bounceTrigger % 2 == 1) 0.94f else 1f,
        animationSpec = spring(dampingRatio = Spring.DampingRatioMediumBouncy, stiffness = Spring.StiffnessMedium),
        label = "follow_bounce",
    )
    LaunchedEffect(bounceTrigger) {
        if (bounceTrigger % 2 == 1) {
            delay(110)
            bounceTrigger++
        }
    }

    val bgColor by animateColorAsState(
        targetValue = if (isFollowing) JaiPureBlack else Color.White,
        animationSpec = tween(220),
        label = "follow_bg",
    )
    val contentColor by animateColorAsState(
        targetValue = if (isFollowing) Color.White else JaiPureBlack,
        animationSpec = tween(220),
        label = "follow_fg",
    )

    Surface(
        onClick = {
            haptics.perform(if (isFollowing) HapticPattern.Tick else HapticPattern.Success)
            bounceTrigger++
            onClick()
        },
        shape = JaiActionBtnShape,
        color = bgColor,
        border = BorderStroke(
            width = if (isFollowing) 1.dp else 0.5.dp,
            brush = if (isFollowing) LiquidGlassTokens.SpecularBorderBrush else LiquidGlassTokens.SpecularBorderSubtle,
        ),
        modifier = modifier.scale(scale),
    ) {
        AnimatedContent(
            targetState = isFollowing,
            transitionSpec = {
                (fadeIn(tween(180)) + slideInHorizontally(tween(180)) { if (targetState) it / 4 else -it / 4 }) togetherWith
                    (fadeOut(tween(140)) + slideOutHorizontally(tween(140)) { if (targetState) -it / 4 else it / 4 })
            },
            label = "follow_btn_content",
        ) { following ->
            Row(
                modifier = Modifier.padding(
                    horizontal = if (compact) 11.dp else 14.dp,
                    vertical = if (compact) 7.dp else 10.dp,
                ),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.Center,
            ) {
                Icon(
                    imageVector = if (following) Icons.Rounded.Check else Icons.Rounded.PersonAdd,
                    contentDescription = null,
                    tint = contentColor,
                    modifier = Modifier.size(if (compact) 14.dp else 16.dp),
                )
                Spacer(Modifier.width(5.dp))
                Text(
                    text = if (following) "Following" else "Follow",
                    fontSize = if (compact) 11.5.sp else 13.sp,
                    fontWeight = FontWeight.Bold,
                    color = contentColor,
                    maxLines = 1,
                )
            }
        }
    }
}

/**
 * Animated solid red Block / Blocked button with pure white icon & text and spring bounce.
 */
@Composable
internal fun AnimatedBlockButton(
    isBlocked: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    compact: Boolean = false,
) {
    val haptics = rememberPremiumHaptics()
    var bounceTrigger by remember { mutableIntStateOf(0) }
    val scale by animateFloatAsState(
        targetValue = if (bounceTrigger % 2 == 1) 0.94f else 1f,
        animationSpec = spring(dampingRatio = Spring.DampingRatioMediumBouncy, stiffness = Spring.StiffnessMedium),
        label = "block_bounce",
    )
    LaunchedEffect(bounceTrigger) {
        if (bounceTrigger % 2 == 1) {
            delay(110)
            bounceTrigger++
        }
    }

    val bgColor by animateColorAsState(
        targetValue = if (isBlocked) Color(0xFFB71C1C) else JaiSolidRed,
        animationSpec = tween(220),
        label = "block_bg",
    )

    Surface(
        onClick = {
            haptics.perform(HapticPattern.Pop)
            bounceTrigger++
            onClick()
        },
        shape = JaiActionBtnShape,
        color = bgColor,
        border = BorderStroke(
            width = if (isBlocked) 1.dp else 0.5.dp,
            brush = if (isBlocked) LiquidGlassTokens.SpecularBorderBrush else LiquidGlassTokens.SpecularBorderSubtle,
        ),
        modifier = modifier.scale(scale),
    ) {
        AnimatedContent(
            targetState = isBlocked,
            transitionSpec = {
                (fadeIn(tween(180)) + slideInHorizontally(tween(180)) { if (targetState) it / 4 else -it / 4 }) togetherWith
                    (fadeOut(tween(140)) + slideOutHorizontally(tween(140)) { if (targetState) -it / 4 else it / 4 })
            },
            label = "block_btn_content",
        ) { blocked ->
            Row(
                modifier = Modifier.padding(
                    horizontal = if (compact) 11.dp else 14.dp,
                    vertical = if (compact) 7.dp else 10.dp,
                ),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.Center,
            ) {
                Icon(
                    imageVector = Icons.Rounded.Block,
                    contentDescription = null,
                    tint = Color.White,
                    modifier = Modifier.size(if (compact) 14.dp else 16.dp),
                )
                Spacer(Modifier.width(5.dp))
                Text(
                    text = if (blocked) "Blocked" else "Block",
                    fontSize = if (compact) 11.5.sp else 13.sp,
                    fontWeight = FontWeight.Bold,
                    color = Color.White,
                    maxLines = 1,
                )
            }
        }
    }
}

/**
 * Tab 1: Creators (Browse | Blocked sliding sub-tabs).
 */
@Composable
internal fun JanitorCreatorsTab(
    httpClient: PlatformHttpClient,
    baseUrl: String,
    followedCreators: List<SavedJanitorCreator>,
    blockedCreators: List<SavedJanitorCreator>,
    onToggleFollow: (SavedJanitorCreator) -> Unit,
    onUnblockCreator: (SavedJanitorCreator) -> Unit,
    onOpenCreatorProfile: (JanitorProfileTarget) -> Unit,
) {
    val haptics = rememberPremiumHaptics()
    val scope = rememberCoroutineScope()
    var subTab by remember { mutableIntStateOf(0) } // 0 = Browse, 1 = Blocked
    var creatorSearch by remember { mutableStateOf("") }
    var creatorSort by remember { mutableStateOf("popular") }
    var sortMenuOpen by remember { mutableStateOf(false) }
    var creators by remember { mutableStateOf<List<JanitorCreatorSummary>>(emptyList()) }
    var isLoading by remember { mutableStateOf(true) }
    var loadError by remember { mutableStateOf<String?>(null) }

    suspend fun fetchCreators(query: String, sort: String) {
        isLoading = true
        loadError = null
        try {
            val qParam = if (query.isNotBlank()) "&q=${query.trim().urlEncode()}" else ""
            val resp = withContext(Dispatchers.IO) {
                httpClient.execute(
                    PlatformHttpRequest(
                        method = "GET",
                        url = "$baseUrl/api/creators?sort=$sort&page=1$qParam",
                    )
                )
            }
            if (resp.statusCode in 200..299) {
                val parsed = JsonInstant.decodeFromString<JanitorCreatorsResponse>(String(resp.body, Charsets.UTF_8))
                creators = parsed.creators
            } else {
                loadError = "Failed to load creators (HTTP ${resp.statusCode})"
            }
        } catch (e: Exception) {
            loadError = e.message ?: "Failed to load creators"
        } finally {
            isLoading = false
        }
    }

    LaunchedEffect(creatorSort) {
        fetchCreators(creatorSearch, creatorSort)
    }

    LaunchedEffect(creatorSearch) {
        delay(350)
        fetchCreators(creatorSearch, creatorSort)
    }

    Column(
        modifier = Modifier.fillMaxSize(),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        // Sub-tabs: Browse | Blocked (zero-grey pure black specular segmented bar)
        Surface(
            shape = RoundedCornerShape(14.dp),
            color = JaiPureBlack,
            border = BorderStroke(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle),
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp),
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(3.dp),
                horizontalArrangement = Arrangement.spacedBy(3.dp),
            ) {
                val subTabs = listOf(
                    "Browse",
                    if (blockedCreators.isNotEmpty()) "Blocked (${blockedCreators.size})" else "Blocked",
                )
                subTabs.forEachIndexed { idx, label ->
                    val selected = subTab == idx
                    val pillShape = RoundedCornerShape(11.dp)
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .clip(pillShape)
                            .background(if (selected) JaiPureBlack else Color.Transparent)
                            .then(
                                if (selected) Modifier.border(1.dp, LiquidGlassTokens.SpecularBorderBrush, pillShape)
                                else Modifier
                            )
                            .clickable {
                                haptics.perform(HapticPattern.Pop)
                                subTab = idx
                            }
                            .padding(vertical = 8.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            text = label,
                            fontSize = 12.sp,
                            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                            color = if (selected) Color.White else Color.White.copy(alpha = 0.56f),
                            maxLines = 1,
                        )
                    }
                }
            }
        }

        AnimatedContent(
            targetState = subTab,
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f),
            transitionSpec = {
                val forward = targetState > initialState
                (slideInHorizontally(spring(dampingRatio = 0.86f, stiffness = 360f)) { if (forward) it / 3 else -it / 3 } + fadeIn(tween(180))) togetherWith
                    (slideOutHorizontally(spring(dampingRatio = 0.86f, stiffness = 360f)) { if (forward) -it / 3 else it / 3 } + fadeOut(tween(140)))
            },
            label = "jai_creators_subtab",
        ) { activeSubTab ->
            if (activeSubTab == 0) {
                // BROWSE CREATORS
                val listState = rememberLazyListState()
                val canScrollBack by remember { derivedStateOf { listState.canScrollBackward } }
                val topFade by animateFloatAsState(if (canScrollBack) 1f else 0f, tween(200), label = "creators_browse_fade")

                val visibleCreators = remember(creators, blockedCreators) {
                    creators.filterNot { c -> blockedCreators.any { isCreatorMatch(it, c.id, c.name) } }
                }

                Box(modifier = Modifier.fillMaxSize()) {
                    LazyColumn(
                        state = listState,
                        modifier = Modifier
                            .fillMaxSize()
                            .fadeEdges(topProgress = topFade, fadeHeight = 44f),
                        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 2.dp, bottom = 116.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        item(key = "creator_search_bar") {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                OutlinedTextField(
                                    value = creatorSearch,
                                    onValueChange = { creatorSearch = it },
                                    placeholder = { Text("Search creators...", maxLines = 1, overflow = TextOverflow.Ellipsis) },
                                    leadingIcon = { Icon(Icons.Rounded.Search, null, tint = Color(0xFF8A8A96)) },
                                    trailingIcon = if (creatorSearch.isNotEmpty()) {
                                        {
                                            IconButton(onClick = { creatorSearch = "" }) {
                                                Icon(Icons.Rounded.Clear, "Clear", tint = Color(0xFF8A8A96))
                                            }
                                        }
                                    } else null,
                                    singleLine = true,
                                    shape = AppShapes.SearchField,
                                    colors = appFieldColors(),
                                    modifier = Modifier
                                        .weight(1f)
                                        .clip(AppShapes.SearchField)
                                        .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, AppShapes.SearchField),
                                )
                                Box {
                                    val arrowRot by animateFloatAsState(if (sortMenuOpen) 180f else 0f, tween(180), label = "csort_rot")
                                    Surface(
                                        onClick = { sortMenuOpen = true },
                                        shape = JaiActionBtnShape,
                                        color = JaiPureBlack,
                                        border = BorderStroke(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle),
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 14.dp),
                                            verticalAlignment = Alignment.CenterVertically,
                                            horizontalArrangement = Arrangement.spacedBy(4.dp),
                                        ) {
                                            Text(
                                                text = when (creatorSort) {
                                                    "trending" -> "Trending"
                                                    "latest" -> "Latest"
                                                    else -> "Popular"
                                                },
                                                fontSize = 12.sp,
                                                fontWeight = FontWeight.SemiBold,
                                                color = Color.White,
                                            )
                                            Icon(
                                                Icons.Rounded.KeyboardArrowDown,
                                                null,
                                                tint = Color.White,
                                                modifier = Modifier.size(16.dp).rotate(arrowRot),
                                            )
                                        }
                                    }
                                    DropdownMenu(
                                        expanded = sortMenuOpen,
                                        onDismissRequest = { sortMenuOpen = false },
                                        containerColor = JaiPureBlack,
                                        shape = RoundedCornerShape(16.dp),
                                        modifier = Modifier.border(0.5.dp, LiquidGlassTokens.SpecularBorderBrush, RoundedCornerShape(16.dp)),
                                    ) {
                                        listOf("popular" to "Popular", "trending" to "Trending", "latest" to "Latest").forEach { (key, title) ->
                                            DropdownMenuItem(
                                                text = { Text(title, color = Color.White) },
                                                trailingIcon = if (creatorSort == key) {
                                                    { Icon(Icons.Rounded.Check, null, tint = Color.White, modifier = Modifier.size(16.dp)) }
                                                } else null,
                                                onClick = {
                                                    haptics.perform(HapticPattern.Pop)
                                                    creatorSort = key
                                                    sortMenuOpen = false
                                                },
                                            )
                                        }
                                    }
                                }
                            }
                        }

                        if (isLoading && visibleCreators.isEmpty()) {
                            item(key = "creators_loading") {
                                Box(
                                    modifier = Modifier.fillMaxWidth().padding(vertical = 48.dp),
                                    contentAlignment = Alignment.Center,
                                ) {
                                    JanitorOrbitalLoader()
                                }
                            }
                        } else if (loadError != null && visibleCreators.isEmpty()) {
                            item(key = "creators_error") {
                                Surface(
                                    shape = RoundedCornerShape(16.dp),
                                    color = JaiPureBlack,
                                    border = BorderStroke(0.5.dp, JaiCardBorder),
                                    modifier = Modifier.fillMaxWidth(),
                                ) {
                                    Column(
                                        modifier = Modifier.padding(18.dp),
                                        horizontalAlignment = Alignment.CenterHorizontally,
                                        verticalArrangement = Arrangement.spacedBy(8.dp),
                                    ) {
                                        Text(loadError.orEmpty(), color = Color(0xFFFF6B6B), fontSize = 13.sp, textAlign = TextAlign.Center)
                                        Surface(
                                            onClick = { scope.launch { fetchCreators(creatorSearch, creatorSort) } },
                                            shape = JaiActionBtnShape,
                                            color = JaiPureBlack,
                                            border = BorderStroke(1.dp, LiquidGlassTokens.SpecularBorderBrush),
                                        ) {
                                            Text("Retry", color = Color.White, fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(horizontal = 14.dp, vertical = 7.dp))
                                        }
                                    }
                                }
                            }
                        } else if (visibleCreators.isEmpty()) {
                            item(key = "creators_empty") {
                                Box(
                                    modifier = Modifier.fillMaxWidth().padding(vertical = 48.dp),
                                    contentAlignment = Alignment.Center,
                                ) {
                                    Text("No creators found", color = Color.White.copy(alpha = 0.56f), fontSize = 13.5.sp)
                                }
                            }
                        } else {
                            items(visibleCreators, key = { it.id.ifBlank { it.name } }) { creator ->
                                val isFollowing = followedCreators.any { isCreatorMatch(it, creator.id, creator.name) }
                                Surface(
                                    onClick = {
                                        haptics.perform(HapticPattern.Pop)
                                        onOpenCreatorProfile(
                                            JanitorProfileTarget(
                                                id = creator.id,
                                                name = creator.name,
                                                avatar = creator.avatar,
                                                isVerified = creator.isVerified,
                                            )
                                        )
                                    },
                                    shape = RoundedCornerShape(18.dp),
                                    color = JaiPureBlack,
                                    border = BorderStroke(0.5.dp, JaiCardBorder),
                                    modifier = Modifier.fillMaxWidth(),
                                ) {
                                    Column(
                                        modifier = Modifier.padding(14.dp),
                                        verticalArrangement = Arrangement.spacedBy(8.dp),
                                    ) {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            verticalAlignment = Alignment.CenterVertically,
                                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                                        ) {
                                            CreatorAvatarCircle(avatarUrl = creator.avatar, name = creator.name, sizeDp = 46)
                                            Column(
                                                modifier = Modifier.weight(1f),
                                                verticalArrangement = Arrangement.spacedBy(2.dp),
                                            ) {
                                                Row(
                                                    verticalAlignment = Alignment.CenterVertically,
                                                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                                                ) {
                                                    Text(
                                                        text = creator.name,
                                                        fontSize = 14.5.sp,
                                                        lineHeight = 18.sp,
                                                        fontWeight = FontWeight.Bold,
                                                        color = Color.White,
                                                        maxLines = 1,
                                                        overflow = TextOverflow.Ellipsis,
                                                        modifier = Modifier.weight(1f, fill = false),
                                                    )
                                                    if (creator.isVerified) {
                                                        Icon(Icons.Rounded.Verified, null, tint = Color(0xFF60A5FA), modifier = Modifier.size(15.dp))
                                                    }
                                                }
                                                Text(
                                                    text = buildString {
                                                        append("${formatCompactCount(creator.followersCount)} followers")
                                                        if (creator.totalChats > 0) append(" · ${formatCompactCount(creator.totalChats)} chats")
                                                    },
                                                    fontSize = 11.5.sp,
                                                    lineHeight = 14.sp,
                                                    color = Color.White.copy(alpha = 0.56f),
                                                    maxLines = 1,
                                                    overflow = TextOverflow.Ellipsis,
                                                )
                                            }
                                            AnimatedFollowButton(
                                                isFollowing = isFollowing,
                                                compact = true,
                                                onClick = {
                                                    onToggleFollow(
                                                        SavedJanitorCreator(
                                                            id = creator.id,
                                                            name = creator.name,
                                                            avatar = creator.avatar,
                                                            isVerified = creator.isVerified,
                                                        )
                                                    )
                                                },
                                            )
                                        }
                                        if (creator.cleanBio.isNotBlank()) {
                                            Text(
                                                text = creator.cleanBio.replace('\n', ' ').trim(),
                                                fontSize = 12.sp,
                                                lineHeight = 16.sp,
                                                color = Color.White.copy(alpha = 0.68f),
                                                maxLines = 2,
                                                overflow = TextOverflow.Ellipsis,
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                    JanitorBottomFadeChin(modifier = Modifier.align(Alignment.BottomCenter))
                }
            } else {
                // BLOCKED CREATORS
                val listState = rememberLazyListState()
                val canScrollBack by remember { derivedStateOf { listState.canScrollBackward } }
                val topFade by animateFloatAsState(if (canScrollBack) 1f else 0f, tween(200), label = "creators_blocked_fade")

                Box(modifier = Modifier.fillMaxSize()) {
                    LazyColumn(
                        state = listState,
                        modifier = Modifier
                            .fillMaxSize()
                            .fadeEdges(topProgress = topFade, fadeHeight = 44f),
                        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 116.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        if (blockedCreators.isEmpty()) {
                            item(key = "blocked_empty") {
                                Surface(
                                    shape = RoundedCornerShape(18.dp),
                                    color = JaiPureBlack,
                                    border = BorderStroke(0.5.dp, JaiCardBorder),
                                    modifier = Modifier.fillMaxWidth(),
                                ) {
                                    Column(
                                        modifier = Modifier.padding(24.dp),
                                        horizontalAlignment = Alignment.CenterHorizontally,
                                        verticalArrangement = Arrangement.spacedBy(6.dp),
                                    ) {
                                        Icon(Icons.Rounded.Block, null, tint = Color.White.copy(alpha = 0.42f), modifier = Modifier.size(32.dp))
                                        Text("No blocked creators", fontSize = 14.5.sp, fontWeight = FontWeight.SemiBold, color = Color.White)
                                        Text(
                                            text = "Bots from creators you block will automatically be hidden from your browse and search feeds.",
                                            fontSize = 12.sp,
                                            lineHeight = 16.sp,
                                            color = Color.White.copy(alpha = 0.56f),
                                            textAlign = TextAlign.Center,
                                        )
                                    }
                                }
                            }
                        } else {
                            items(blockedCreators, key = { it.id.ifBlank { it.name } }) { blocked ->
                                Surface(
                                    onClick = {
                                        haptics.perform(HapticPattern.Pop)
                                        onOpenCreatorProfile(
                                            JanitorProfileTarget(
                                                id = blocked.id,
                                                name = blocked.name,
                                                avatar = blocked.avatar,
                                                isVerified = blocked.isVerified,
                                            )
                                        )
                                    },
                                    shape = RoundedCornerShape(18.dp),
                                    color = JaiPureBlack,
                                    border = BorderStroke(0.5.dp, JaiCardBorder),
                                    modifier = Modifier.fillMaxWidth(),
                                ) {
                                    Row(
                                        modifier = Modifier.padding(14.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                                    ) {
                                        CreatorAvatarCircle(avatarUrl = blocked.avatar, name = blocked.name, sizeDp = 42)
                                        Column(
                                            modifier = Modifier.weight(1f),
                                            verticalArrangement = Arrangement.spacedBy(2.dp),
                                        ) {
                                            Text(
                                                text = blocked.name,
                                                fontSize = 14.sp,
                                                fontWeight = FontWeight.SemiBold,
                                                color = Color.White,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis,
                                            )
                                            Text(
                                                text = "Hidden from Bots & Browse",
                                                fontSize = 11.5.sp,
                                                color = Color.White.copy(alpha = 0.52f),
                                            )
                                        }
                                        Surface(
                                            onClick = {
                                                haptics.perform(HapticPattern.Pop)
                                                onUnblockCreator(blocked)
                                            },
                                            shape = JaiActionBtnShape,
                                            color = JaiPureBlack,
                                            border = BorderStroke(1.dp, LiquidGlassTokens.SpecularBorderBrush),
                                        ) {
                                            Text(
                                                text = "Unblock",
                                                fontSize = 12.sp,
                                                fontWeight = FontWeight.SemiBold,
                                                color = Color.White,
                                                modifier = Modifier.padding(horizontal = 12.dp, vertical = 7.dp),
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                    JanitorBottomFadeChin(modifier = Modifier.align(Alignment.BottomCenter))
                }
            }
        }
    }
}

/**
 * Tab 2: Following feed — each followed creator shows PFP, name, animated Following button,
 * and a scrollable horizontal row of their most recent bots right below.
 */
@Composable
internal fun JanitorFollowingTab(
    httpClient: PlatformHttpClient,
    baseUrl: String,
    followedCreators: List<SavedJanitorCreator>,
    onToggleFollow: (SavedJanitorCreator) -> Unit,
    onOpenCreatorProfile: (JanitorProfileTarget) -> Unit,
    onSelectBot: (JanitorCharacter) -> Unit,
) {
    val haptics = rememberPremiumHaptics()
    var bundles by remember { mutableStateOf<List<JanitorCreatorSummary>>(emptyList()) }
    var isLoading by remember { mutableStateOf(false) }

    val followedKey = remember(followedCreators) {
        followedCreators.joinToString("|") { "${it.id}:${it.name}" }
    }

    LaunchedEffect(followedKey) {
        if (followedCreators.isEmpty()) {
            bundles = emptyList()
            isLoading = false
            return@LaunchedEffect
        }
        isLoading = true
        try {
            val reqBody = JsonInstant.encodeToString(
                JanitorFollowingRequest(
                    creators = followedCreators.map { JanitorFollowingCreatorRef(id = it.id, name = it.name) }
                )
            ).toByteArray()
            val resp = withContext(Dispatchers.IO) {
                httpClient.execute(
                    PlatformHttpRequest(
                        method = "POST",
                        url = "$baseUrl/api/following",
                        body = reqBody,
                        mediaType = "application/json",
                    )
                )
            }
            if (resp.statusCode in 200..299) {
                val parsed = JsonInstant.decodeFromString<JanitorFollowingResponse>(String(resp.body, Charsets.UTF_8))
                bundles = parsed.creators
            }
        } catch (_: Exception) {
        } finally {
            isLoading = false
        }
    }

    val listState = rememberLazyListState()
    val canScrollBack by remember { derivedStateOf { listState.canScrollBackward } }
    val topFade by animateFloatAsState(if (canScrollBack) 1f else 0f, tween(200), label = "following_top_fade")

    Box(modifier = Modifier.fillMaxSize()) {
        LazyColumn(
            state = listState,
            modifier = Modifier
                .fillMaxSize()
                .fadeEdges(topProgress = topFade, fadeHeight = 44f),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 116.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            if (followedCreators.isEmpty()) {
                item(key = "following_empty") {
                    Surface(
                        shape = RoundedCornerShape(18.dp),
                        color = JaiPureBlack,
                        border = BorderStroke(0.5.dp, JaiCardBorder),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Column(
                            modifier = Modifier.padding(26.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Icon(Icons.Rounded.PersonAdd, null, tint = Color.White.copy(alpha = 0.45f), modifier = Modifier.size(34.dp))
                            Text("Not following anyone yet", fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Color.White)
                            Text(
                                text = "Follow creators from the Creators tab or any bot card to see their newest releases right here.",
                                fontSize = 12.5.sp,
                                lineHeight = 17.sp,
                                color = Color.White.copy(alpha = 0.56f),
                                textAlign = TextAlign.Center,
                            )
                        }
                    }
                }
            } else if (isLoading && bundles.isEmpty()) {
                item(key = "following_loading") {
                    Box(
                        modifier = Modifier.fillMaxWidth().padding(vertical = 56.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        JanitorOrbitalLoader()
                    }
                }
            } else {
                val displayItems = if (bundles.isNotEmpty()) {
                    bundles
                } else {
                    followedCreators.map {
                        JanitorCreatorSummary(id = it.id, name = it.name, avatar = it.avatar, isVerified = it.isVerified)
                    }
                }
                items(displayItems, key = { it.id.ifBlank { it.name } }) { creator ->
                    val stillFollowing = followedCreators.any { isCreatorMatch(it, creator.id, creator.name) }
                    Surface(
                        shape = RoundedCornerShape(20.dp),
                        color = JaiPureBlack,
                        border = BorderStroke(0.5.dp, JaiCardBorder),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = 14.dp),
                            verticalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            // Creator header row: PFP, Name, Following button
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable {
                                        haptics.perform(HapticPattern.Pop)
                                        onOpenCreatorProfile(
                                            JanitorProfileTarget(
                                                id = creator.id,
                                                name = creator.name,
                                                avatar = creator.avatar,
                                                isVerified = creator.isVerified,
                                            )
                                        )
                                    }
                                    .padding(horizontal = 14.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(12.dp),
                            ) {
                                CreatorAvatarCircle(avatarUrl = creator.avatar, name = creator.name, sizeDp = 44)
                                Column(
                                    modifier = Modifier.weight(1f),
                                    verticalArrangement = Arrangement.spacedBy(2.dp),
                                ) {
                                    Row(
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                                    ) {
                                        Text(
                                            text = creator.name,
                                            fontSize = 14.5.sp,
                                            lineHeight = 18.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = Color.White,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                            modifier = Modifier.weight(1f, fill = false),
                                        )
                                        if (creator.isVerified) {
                                            Icon(Icons.Rounded.Verified, null, tint = Color(0xFF60A5FA), modifier = Modifier.size(15.dp))
                                        }
                                    }
                                    Text(
                                        text = "${formatCompactCount(creator.followersCount)} followers · ${creator.botCount} bots",
                                        fontSize = 11.5.sp,
                                        lineHeight = 14.sp,
                                        color = Color.White.copy(alpha = 0.54f),
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                }
                                AnimatedFollowButton(
                                    isFollowing = stillFollowing,
                                    compact = true,
                                    onClick = {
                                        onToggleFollow(
                                            SavedJanitorCreator(
                                                id = creator.id,
                                                name = creator.name,
                                                avatar = creator.avatar,
                                                isVerified = creator.isVerified,
                                            )
                                        )
                                    },
                                )
                            }

                            // Horizontal row of their most recent bots
                            if (creator.recentBots.isEmpty()) {
                                Text(
                                    text = if (isLoading) "Loading recent bots..." else "No recent bots yet",
                                    fontSize = 12.sp,
                                    color = Color.White.copy(alpha = 0.48f),
                                    modifier = Modifier.padding(horizontal = 14.dp),
                                )
                            } else {
                                LazyRow(
                                    contentPadding = PaddingValues(horizontal = 14.dp),
                                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                                ) {
                                    items(creator.recentBots, key = { it.id }) { bot ->
                                        FollowingRecentBotCard(
                                            bot = bot,
                                            onClick = {
                                                haptics.perform(HapticPattern.Pop)
                                                onSelectBot(bot)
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
        JanitorBottomFadeChin(modifier = Modifier.align(Alignment.BottomCenter))
    }
}

@Composable
private fun FollowingRecentBotCard(
    bot: JanitorCharacter,
    onClick: () -> Unit,
) {
    val imageUrl = bot.resolvedAvatarUrl()
    Box(
        modifier = Modifier
            .width(126.dp)
            .aspectRatio(0.72f)
            .clip(RoundedCornerShape(15.dp))
            .background(JaiPureBlack)
            .border(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle, RoundedCornerShape(15.dp))
            .clickable(onClick = onClick),
    ) {
        if (imageUrl.isNotBlank()) {
            AsyncImage(
                model = imageUrl,
                contentDescription = bot.name,
                modifier = Modifier.fillMaxSize(),
                alignment = Alignment.TopCenter,
                contentScale = ContentScale.Crop,
                placeholder = painterResource(id = R.drawable.default_generical_pfp),
                fallback = painterResource(id = R.drawable.default_generical_pfp),
            )
        }
        NsfwOrLimitedPill(
            isNsfw = bot.isNsfw,
            modifier = Modifier
                .align(Alignment.TopStart)
                .padding(6.dp),
        )
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .fillMaxHeight(0.52f)
                .align(Alignment.BottomCenter)
                .background(
                    Brush.verticalGradient(
                        listOf(Color.Transparent, JaiPureBlack.copy(alpha = 0.92f))
                    )
                )
        )
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .align(Alignment.BottomStart)
                .padding(horizontal = 8.dp, vertical = 7.dp),
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Text(
                text = bot.name.ifBlank { "Character" },
                fontSize = 12.sp,
                lineHeight = 14.5.sp,
                fontWeight = FontWeight.Bold,
                color = Color.White,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            if (bot.chatCount > 0 || bot.messageCount > 0) {
                Text(
                    text = "${formatCompactCount(bot.chatCount)} · ${formatCompactCount(bot.messageCount)}",
                    fontSize = 10.sp,
                    lineHeight = 12.sp,
                    color = Color.White.copy(alpha = 0.72f),
                    maxLines = 1,
                )
            }
        }
    }
}

/**
 * Full-screen bannerless Creator Profile that slides smoothly horizontally over JanitorAI Hub.
 * Features: PFP, display name, handle, stats row, side-by-side animated Follow & Block buttons,
 * collapsed Bio preview with Expand/Collapse button + sanitized bio CSS, and sortable bot grid.
 */
@Composable
internal fun JanitorCreatorProfileOverlay(
    target: JanitorProfileTarget?,
    httpClient: PlatformHttpClient,
    baseUrl: String,
    followedCreators: List<SavedJanitorCreator>,
    blockedCreators: List<SavedJanitorCreator>,
    onToggleFollow: (SavedJanitorCreator) -> Unit,
    onToggleBlock: (SavedJanitorCreator) -> Unit,
    onSelectBot: (JanitorCharacter) -> Unit,
    onClose: () -> Unit,
) {
    var lastTarget by remember { mutableStateOf<JanitorProfileTarget?>(null) }
    if (target != null) {
        lastTarget = target
    }

    BackHandler(enabled = target != null) {
        onClose()
    }

    AnimatedVisibility(
        visible = target != null,
        enter = slideInHorizontally(spring(dampingRatio = 0.88f, stiffness = 360f)) { it } + fadeIn(tween(180)),
        exit = slideOutHorizontally(spring(dampingRatio = 0.92f, stiffness = 400f)) { it } + fadeOut(tween(160)),
    ) {
        val activeTarget = target ?: lastTarget ?: return@AnimatedVisibility
        JanitorCreatorProfileScreen(
            target = activeTarget,
            httpClient = httpClient,
            baseUrl = baseUrl,
            followedCreators = followedCreators,
            blockedCreators = blockedCreators,
            onToggleFollow = onToggleFollow,
            onToggleBlock = onToggleBlock,
            onSelectBot = onSelectBot,
            onClose = onClose,
        )
    }
}

@Composable
private fun JanitorCreatorProfileScreen(
    target: JanitorProfileTarget,
    httpClient: PlatformHttpClient,
    baseUrl: String,
    followedCreators: List<SavedJanitorCreator>,
    blockedCreators: List<SavedJanitorCreator>,
    onToggleFollow: (SavedJanitorCreator) -> Unit,
    onToggleBlock: (SavedJanitorCreator) -> Unit,
    onSelectBot: (JanitorCharacter) -> Unit,
    onClose: () -> Unit,
) {
    val haptics = rememberPremiumHaptics()
    val scope = rememberCoroutineScope()

    var profile by remember(target.id, target.name) { mutableStateOf<JanitorCreatorProfileResponse?>(null) }
    var bots by remember(target.id, target.name) { mutableStateOf<List<JanitorCharacter>>(emptyList()) }
    var isLoading by remember(target.id, target.name) { mutableStateOf(true) }
    var isLoadingMore by remember(target.id, target.name) { mutableStateOf(false) }
    var errorMsg by remember(target.id, target.name) { mutableStateOf<String?>(null) }
    var botSort by remember(target.id, target.name) { mutableStateOf("latest") }
    var botPage by remember(target.id, target.name) { mutableIntStateOf(1) }
    var bioExpanded by remember(target.id, target.name) { mutableStateOf(false) }

    suspend fun loadProfile(sort: String, pageNum: Int, append: Boolean) {
        if (append) isLoadingMore = true else {
            isLoading = true
            errorMsg = null
        }
        try {
            val queryPart = if (target.id.isNotBlank()) {
                "id=${target.id.urlEncode()}"
            } else {
                "name=${target.name.urlEncode()}"
            }
            val resp = withContext(Dispatchers.IO) {
                httpClient.execute(
                    PlatformHttpRequest(
                        method = "GET",
                        url = "$baseUrl/api/creator?$queryPart&sort=$sort&page=$pageNum",
                    )
                )
            }
            if (resp.statusCode in 200..299) {
                val parsed = JsonInstant.decodeFromString<JanitorCreatorProfileResponse>(String(resp.body, Charsets.UTF_8))
                profile = parsed
                bots = if (append) (bots + parsed.bots).distinctBy { it.id } else parsed.bots
            } else if (!append) {
                errorMsg = "Could not load creator profile (HTTP ${resp.statusCode})"
            }
        } catch (e: Exception) {
            if (!append) errorMsg = e.message ?: "Failed to load creator profile"
        } finally {
            isLoading = false
            isLoadingMore = false
        }
    }

    LaunchedEffect(target.id, target.name, botSort) {
        botPage = 1
        loadProfile(botSort, 1, append = false)
    }

    val resolvedId = profile?.id?.ifBlank { target.id } ?: target.id
    val resolvedName = profile?.name?.ifBlank { target.name } ?: target.name.ifBlank { "Creator" }
    val resolvedAvatar = profile?.avatar?.ifBlank { target.avatar } ?: target.avatar
    val resolvedVerified = profile?.isVerified ?: target.isVerified
    val savedRef = SavedJanitorCreator(
        id = resolvedId,
        name = resolvedName,
        avatar = resolvedAvatar,
        isVerified = resolvedVerified,
    )
    val isFollowing = followedCreators.any { isCreatorMatch(it, resolvedId, resolvedName) }
    val isBlocked = blockedCreators.any { isCreatorMatch(it, resolvedId, resolvedName) }

    val gridState = rememberLazyGridState()
    val canScrollBack by remember { derivedStateOf { gridState.canScrollBackward } }
    val topFade by animateFloatAsState(if (canScrollBack) 1f else 0f, tween(200), label = "creator_profile_top_fade")

    Surface(
        modifier = Modifier.fillMaxSize(),
        color = JaiPureBlack,
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding(),
        ) {
            // Compact top navigation bar (NO banner)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 8.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                IconButton(
                    onClick = {
                        haptics.perform(HapticPattern.Pop)
                        onClose()
                    }
                ) {
                    Icon(
                        imageVector = Icons.AutoMirrored.Rounded.ArrowBack,
                        contentDescription = "Back",
                        tint = Color.White,
                    )
                }
                Text(
                    text = resolvedName,
                    fontSize = 17.sp,
                    fontWeight = FontWeight.Bold,
                    color = Color.White,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
            }

            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f),
            ) {
                LazyVerticalGrid(
                    state = gridState,
                    columns = GridCells.Fixed(2),
                    modifier = Modifier
                        .fillMaxSize()
                        .fadeEdges(topProgress = topFade, fadeHeight = 40f),
                    contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 6.dp, bottom = 120.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp),
                    horizontalArrangement = Arrangement.spacedBy(14.dp),
                ) {
                    // Bannerless Profile Hero Card
                    item(span = { GridItemSpan(maxLineSpan) }, key = "profile_hero") {
                        Surface(
                            shape = RoundedCornerShape(22.dp),
                            color = JaiPureBlack,
                            border = BorderStroke(0.5.dp, JaiCardBorder),
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Column(
                                modifier = Modifier.padding(16.dp),
                                verticalArrangement = Arrangement.spacedBy(14.dp),
                            ) {
                                // Avatar + Identity Row
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(14.dp),
                                ) {
                                    CreatorAvatarCircle(avatarUrl = resolvedAvatar, name = resolvedName, sizeDp = 68)
                                    Column(
                                        modifier = Modifier.weight(1f),
                                        verticalArrangement = Arrangement.spacedBy(3.dp),
                                    ) {
                                        Row(
                                            verticalAlignment = Alignment.CenterVertically,
                                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                                        ) {
                                            Text(
                                                text = resolvedName,
                                                fontSize = 18.sp,
                                                lineHeight = 22.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = Color.White,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis,
                                                modifier = Modifier.weight(1f, fill = false),
                                            )
                                            if (resolvedVerified) {
                                                Icon(Icons.Rounded.Verified, null, tint = Color(0xFF60A5FA), modifier = Modifier.size(18.dp))
                                            }
                                        }
                                        val handle = "@${resolvedName.lowercase().replace(Regex("\\s+"), "")}"
                                        val joinedYear = profile?.createdAt?.take(4)?.takeIf { it.length == 4 }
                                        Text(
                                            text = if (joinedYear != null) "$handle · Joined $joinedYear" else handle,
                                            fontSize = 12.sp,
                                            color = Color.White.copy(alpha = 0.56f),
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                        )
                                    }
                                }

                                // Stats Row (Followers, Bots, Chats, Messages)
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                ) {
                                    ProfileStatChip(
                                        label = "Followers",
                                        value = formatCompactCount(profile?.followersCount ?: 0L),
                                        modifier = Modifier.weight(1f),
                                    )
                                    ProfileStatChip(
                                        label = "Bots",
                                        value = (profile?.botCount ?: bots.size).toString(),
                                        modifier = Modifier.weight(1f),
                                    )
                                    ProfileStatChip(
                                        label = "Chats",
                                        value = formatCompactCount(profile?.totalChats ?: 0L),
                                        modifier = Modifier.weight(1f),
                                    )
                                    ProfileStatChip(
                                        label = "Msgs",
                                        value = formatCompactCount(profile?.totalMessages ?: 0L),
                                        modifier = Modifier.weight(1f),
                                    )
                                }

                                // Side-by-side animated Follow & Block buttons
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                                ) {
                                    AnimatedFollowButton(
                                        isFollowing = isFollowing,
                                        onClick = { onToggleFollow(savedRef) },
                                        modifier = Modifier.weight(1f),
                                    )
                                    AnimatedBlockButton(
                                        isBlocked = isBlocked,
                                        onClick = { onToggleBlock(savedRef) },
                                        modifier = Modifier.weight(1f),
                                    )
                                }
                            }
                        }
                    }

                    // Sanitized Creator Bio Card with Preview + Expand Button
                    val rawBioHtml = profile?.aboutMe.orEmpty().trim()
                    val cleanBioText = profile?.cleanBio.orEmpty().trim()
                    if (rawBioHtml.isNotBlank() || cleanBioText.isNotBlank()) {
                        item(span = { GridItemSpan(maxLineSpan) }, key = "profile_bio") {
                            val sanitizedBio = remember(rawBioHtml) {
                                RichHtmlDetector.sanitizeRichHtmlForSandbox(rawBioHtml)
                            }
                            val hasRichCss = remember(sanitizedBio) {
                                RichHtmlDetector.isRichStyledHtmlBlock(sanitizedBio) ||
                                    sanitizedBio.contains("<style", ignoreCase = true)
                            }
                            val hasHtml = remember(sanitizedBio) {
                                hasRichCss ||
                                    sanitizedBio.contains("<p", ignoreCase = true) ||
                                    sanitizedBio.contains("<div", ignoreCase = true) ||
                                    sanitizedBio.contains("<img", ignoreCase = true) ||
                                    sanitizedBio.contains("<br", ignoreCase = true)
                            }
                            val isLongBio = cleanBioText.length > 160 || rawBioHtml.length > 260 || hasRichCss

                            Surface(
                                shape = RoundedCornerShape(20.dp),
                                color = JaiPureBlack,
                                border = BorderStroke(0.5.dp, JaiCardBorder),
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .animateContentSize(spring(dampingRatio = 0.85f, stiffness = 340f)),
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(14.dp),
                                    verticalArrangement = Arrangement.spacedBy(8.dp),
                                ) {
                                    Text(
                                        text = "Creator Bio",
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = Color.White.copy(alpha = 0.65f),
                                    )

                                    Box(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .then(
                                                if (!bioExpanded && isLongBio) {
                                                    Modifier.heightIn(max = 136.dp).clip(RoundedCornerShape(10.dp))
                                                } else {
                                                    Modifier
                                                }
                                            )
                                    ) {
                                        when {
                                            hasRichCss -> {
                                                RichHtmlCard(
                                                    html = sanitizedBio,
                                                    modifier = Modifier.fillMaxWidth(),
                                                )
                                            }
                                            hasHtml -> {
                                                SimpleHtmlBlock(html = sanitizedBio)
                                            }
                                            else -> {
                                                MarkdownBlock(
                                                    content = formatRoleplayTextWithCdnImages(cleanBioText),
                                                )
                                            }
                                        }

                                        if (!bioExpanded && isLongBio) {
                                            Box(
                                                modifier = Modifier
                                                    .align(Alignment.BottomCenter)
                                                    .fillMaxWidth()
                                                    .height(44.dp)
                                                    .background(
                                                        Brush.verticalGradient(
                                                            listOf(Color.Transparent, JaiPureBlack)
                                                        )
                                                    )
                                            )
                                        }
                                    }

                                    if (isLongBio) {
                                        Surface(
                                            onClick = {
                                                haptics.perform(HapticPattern.Pop)
                                                bioExpanded = !bioExpanded
                                            },
                                            shape = JaiActionBtnShape,
                                            color = JaiPureBlack,
                                            border = BorderStroke(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle),
                                            modifier = Modifier.fillMaxWidth(),
                                        ) {
                                            Row(
                                                modifier = Modifier.padding(vertical = 8.dp),
                                                horizontalArrangement = Arrangement.Center,
                                                verticalAlignment = Alignment.CenterVertically,
                                            ) {
                                                Text(
                                                    text = if (bioExpanded) "Show Less" else "Expand Bio",
                                                    fontSize = 12.sp,
                                                    fontWeight = FontWeight.SemiBold,
                                                    color = Color.White.copy(alpha = 0.88f),
                                                )
                                                Spacer(Modifier.width(4.dp))
                                                Icon(
                                                    imageVector = if (bioExpanded) Icons.Rounded.KeyboardArrowUp else Icons.Rounded.KeyboardArrowDown,
                                                    contentDescription = null,
                                                    tint = Color.White.copy(alpha = 0.8f),
                                                    modifier = Modifier.size(16.dp),
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Sort bar for creator's bots
                    item(span = { GridItemSpan(maxLineSpan) }, key = "profile_bots_header") {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(top = 4.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.SpaceBetween,
                        ) {
                            Text(
                                text = "Bots (${profile?.botCount ?: bots.size})",
                                fontSize = 14.sp,
                                fontWeight = FontWeight.Bold,
                                color = Color.White,
                            )
                            Surface(
                                shape = RoundedCornerShape(12.dp),
                                color = JaiPureBlack,
                                border = BorderStroke(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle),
                            ) {
                                Row(
                                    modifier = Modifier.padding(2.dp),
                                    horizontalArrangement = Arrangement.spacedBy(2.dp),
                                ) {
                                    listOf("latest" to "Latest", "popular" to "Popular", "trending" to "Trending").forEach { (key, label) ->
                                        val sel = botSort == key
                                        val chipShape = RoundedCornerShape(10.dp)
                                        Box(
                                            modifier = Modifier
                                                .clip(chipShape)
                                                .background(if (sel) JaiPureBlack else Color.Transparent)
                                                .then(
                                                    if (sel) Modifier.border(1.dp, LiquidGlassTokens.SpecularBorderBrush, chipShape)
                                                    else Modifier
                                                )
                                                .clickable {
                                                    haptics.perform(HapticPattern.Pop)
                                                    botSort = key
                                                }
                                                .padding(horizontal = 10.dp, vertical = 5.dp),
                                        ) {
                                            Text(
                                                text = label,
                                                fontSize = 11.5.sp,
                                                fontWeight = if (sel) FontWeight.SemiBold else FontWeight.Medium,
                                                color = if (sel) Color.White else Color.White.copy(alpha = 0.56f),
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if (isLoading && bots.isEmpty()) {
                        item(span = { GridItemSpan(maxLineSpan) }, key = "profile_loading") {
                            Box(
                                modifier = Modifier.fillMaxWidth().padding(vertical = 40.dp),
                                contentAlignment = Alignment.Center,
                            ) {
                                JanitorOrbitalLoader()
                            }
                        }
                    } else if (errorMsg != null && bots.isEmpty()) {
                        item(span = { GridItemSpan(maxLineSpan) }, key = "profile_error") {
                            Text(
                                text = errorMsg.orEmpty(),
                                color = Color(0xFFFF6B6B),
                                fontSize = 13.sp,
                                textAlign = TextAlign.Center,
                                modifier = Modifier.fillMaxWidth().padding(vertical = 24.dp),
                            )
                        }
                    } else if (bots.isEmpty()) {
                        item(span = { GridItemSpan(maxLineSpan) }, key = "profile_no_bots") {
                            Text(
                                text = "No public bots found for this creator.",
                                color = Color.White.copy(alpha = 0.54f),
                                fontSize = 13.sp,
                                textAlign = TextAlign.Center,
                                modifier = Modifier.fillMaxWidth().padding(vertical = 28.dp),
                            )
                        }
                    } else {
                        items(bots, key = { it.id }) { bot ->
                            CharacterCard(
                                character = bot,
                                onClick = { onSelectBot(bot) },
                                modifier = Modifier.animateItem(),
                            )
                        }

                        val totalCount = profile?.botCount ?: bots.size
                        if (!isLoadingMore && bots.size < totalCount) {
                            item(span = { GridItemSpan(maxLineSpan) }, key = "profile_load_more") {
                                Box(
                                    modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp),
                                    contentAlignment = Alignment.Center,
                                ) {
                                    Surface(
                                        onClick = {
                                            haptics.perform(HapticPattern.Pop)
                                            botPage++
                                            scope.launch { loadProfile(botSort, botPage, append = true) }
                                        },
                                        shape = JaiActionBtnShape,
                                        color = JaiPureBlack,
                                        border = BorderStroke(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle),
                                    ) {
                                        Text(
                                            text = "Load More",
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            color = Color.White,
                                            modifier = Modifier.padding(horizontal = 20.dp, vertical = 9.dp),
                                        )
                                    }
                                }
                            }
                        } else if (isLoadingMore) {
                            item(span = { GridItemSpan(maxLineSpan) }, key = "profile_loading_more") {
                                Box(
                                    modifier = Modifier.fillMaxWidth().padding(vertical = 12.dp),
                                    contentAlignment = Alignment.Center,
                                ) {
                                    JanitorOrbitalLoader(modifier = Modifier.size(30.dp))
                                }
                            }
                        }
                    }
                }
                JanitorBottomFadeChin(modifier = Modifier.align(Alignment.BottomCenter))
            }
        }
    }
}

@Composable
private fun ProfileStatChip(
    label: String,
    value: String,
    modifier: Modifier = Modifier,
) {
    Surface(
        shape = RoundedCornerShape(12.dp),
        color = JaiPureBlack,
        border = BorderStroke(0.5.dp, LiquidGlassTokens.SpecularBorderSubtle),
        modifier = modifier,
    ) {
        Column(
            modifier = Modifier.padding(horizontal = 6.dp, vertical = 8.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Text(
                text = value,
                fontSize = 13.sp,
                lineHeight = 16.sp,
                fontWeight = FontWeight.Bold,
                color = Color.White,
                maxLines = 1,
            )
            Text(
                text = label,
                fontSize = 10.sp,
                lineHeight = 12.sp,
                color = Color.White.copy(alpha = 0.54f),
                maxLines = 1,
            )
        }
    }
}

@Composable
internal fun CreatorAvatarCircle(
    avatarUrl: String,
    name: String,
    sizeDp: Int,
) {
    Box(
        modifier = Modifier
            .size(sizeDp.dp)
            .clip(CircleShape)
            .background(JaiPureBlack)
            .border(0.75.dp, LiquidGlassTokens.SpecularBorderSubtle, CircleShape),
        contentAlignment = Alignment.Center,
    ) {
        if (avatarUrl.isNotBlank()) {
            AsyncImage(
                model = avatarUrl,
                contentDescription = name,
                modifier = Modifier.fillMaxSize(),
                contentScale = ContentScale.Crop,
                placeholder = painterResource(id = R.drawable.default_generical_pfp),
                fallback = painterResource(id = R.drawable.default_generical_pfp),
            )
        } else {
            Icon(
                imageVector = Icons.Rounded.Person,
                contentDescription = null,
                tint = Color.White.copy(alpha = 0.6f),
                modifier = Modifier.size((sizeDp * 0.52f).dp),
            )
        }
    }
}
