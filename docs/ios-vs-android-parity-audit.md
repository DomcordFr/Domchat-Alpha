# DomChat Exhaustive Parity Audit: iOS (`ios-native`) vs Android (`main` v1.1.1)

- **Android Baseline (`main`):** `ee0ef49` (`versionName = "1.1.1"`, `versionCode = 48`) — `/home/antigravity/DomcordFr/Domchat-Alpha`
- **iOS Target (`ios-native`):** `ea27c52` (`MARKETING_VERSION = "1.1.0"`, `CURRENT_PROJECT_VERSION = "36"`, 20 commits ahead / 5 behind `main`, diverged at `60f3bea`) — `iosNative/` (25,420 LOC Swift)
- **Legacy Note:** `main` still contains the older Compose Multiplatform `iosApp/` and a broken `.github/workflows/ios-build.yml` pointing at non-existent `AetherChatIOS.xcodeproj`.
- **Severity Key:** `CRITICAL` (data loss, fake/broken control, crash, dead engine wiring, core UX failure) · `HIGH` (major feature/visual/flow gap, wrong scope, missing core screen/sheet) · `MEDIUM` (noticeable layout, copy, motion, sizing, or interaction drift) · `LOW` (polish, icon, pluralization, default tweak) · `MISSING` (entire subsystem unported; `N/A` if OS-restricted).

> [!CAUTION]
> **Verdict:** While `ios-native` compiles, passes 20 basic unit tests, and renders a sleek OLED skeleton in CI, it is **nowhere close to feeling identical to Android** yet. There are **15 completely dead `DisplaySetting` UI controls**, **multiple fake/no-op save handlers that silently discard user input**, **severe SQLite & backup data-loss bugs**, **broken Light Mode & 15/16 wrong theme `outline` colors**, **zero swipe-back gesture on 29+ pushed screens**, **an inline-only Markdown parser (no blocks, code blocks, tables, LaTeX, or Mermaid)**, and **zero tool-calling / reasoning-config / search / local-model support**.

---

## Executive Summary & P0 Blockers

### Verified Dead `DisplaySetting` Controls (0 non-settings reads across all of `DomChatKit`)
All **15** of these properties are exposed in Settings UI and persisted, yet **never read by any renderer or engine**:
`glassBlur`, `chatBubbleBlur`, `glassBaseLuminance`, `glassDepthScale`, `bubbleDepthScale`, `glassChromaticDispersion`, `barGradientBlur`, `linkChromeToGlass`, `enableBlurEffect`, `animationSpeedMultiplier`, `codeBlockWordWrap`, `codeBlockAutoCollapse`, `streamingContinuousFluid`, `streamingFadeDurationMs`, `streamingFadeOpacity`.

### Top 20 CRITICAL Bugs (Data Loss, Fake/No-Op UI & Broken Core Flows)
1. **SQLite drops 19 `Conversation` fields on every save/load** (`AppDatabase.swift:5-35, 79-92, 246-318`) — silently wipes `authorNote`, `authorNoteDepth`, all `overrideWallpaper*`, all `override*` samplers, `compactedSummary`, `compactedUpToIndex`, `isCompacting`, `quickSuggestions`, `lastSpontaneousAt`; failed `MessageNode` decode silently overwrites history with `[]` (`:283, 287`).
2. **Broken Android ↔ iOS Backup Compatibility** (`StatsAndMediaServices.swift:438-817`) — drops every character's `firstMessage` (Android uses `presetMessages`), drops `apiKeyPool`/inline secrets/TTS keys/all 15 media dirs/`prefs/`/`MemoryEntity` metadata; `exportBackupZip` writes incompatible `domchat.sqlite` + `api_keys.json` AND nests `providers`/`chatPresets`/`globalRegexes` inside `if options.includeSettings` (`:651-672`).
3. **`AuthorsNoteSheet.onSave` is a fake no-op** (`ChatScreen.swift:263-265`) — shows toast `"Updated Author's Note"` and discards both text and depth.
4. **`PerChatWallpaperSheet.onApply` clobbers GLOBAL wallpaper** (`ChatScreen.swift:286-294`) and `Reset` (`path = nil`) does nothing.
5. **`.pickCamera` opens Photo Library** (`ChatScreen.swift:1014` → `showPhotoPicker = true`).
6. **`isTemporaryChat` still saves permanently** (`ChatScreen.swift:58, 954`) — never passed to `sendUserMessage`.
7. **`showExportSheet` is dead/unreachable** (`ChatScreen.swift:47, 402`) — never set to `true` anywhere; lacks PNG export, copy card, and 3 detail toggles.
8. **`Generical` / portrait card clipping bug** (`CharacterHubView.swift:290-355, 824-875`) — unconstrained `.scaledToFill()` on 1:1 square image inside `ZStack` + `.aspectRatio(0.68)` widens layout bounds by +82pt, clipping `"Generical"` to `"enerical"` (same bug in `janitorPortraitCard`).
9. **Local Character Card Import silently drops embedded lorebooks & regexes** (`CharacterHubView.swift:810-819`) — leaves dangling UUID in `enabledLorebookIds` and swallows parse errors with `try?`.
10. **JanitorAI Quick Import immediately exits the Hub** (`FeatureModels.swift:717`) — `startChatImmediately` defaults to `true`, and `JanitorCharacterInspectorSheet` (`CharacterHubView.swift:902-970`) is a 68-line stub missing auto `/api/extract`, tabs, HTML rendering, token stats, and `/api/creators` + `/api/following` endpoints.
11. **Light Mode completely broken + 15/16 theme `outline` hex values wrong** (`ThemePalette.swift` + `DomChatPrimitives.swift`) — only 10 lines in all of `DomChatFeatures` read `palette.*`; primitives hardcode `Color.black`/`.white`.
12. **Swipe-back pop gesture broken on 29+ screens + unmasked status bar** (`DomChatPrimitives.swift:220-314`) — `.toolbar(.hidden, for: .navigationBar)` disables `interactivePopGestureRecognizer` with no UIKit restore, and header background stops below the status bar.
13. **Inline-only Markdown renderer** (`RoleplayTextFormatter.swift:110-113`) — no headings, lists, blockquotes, code blocks, tables, LaTeX (even though `makeGenericalAssistant()` system prompt claims LaTeX works!), Mermaid, `<think>` tags, or inline images.
14. **Starter chips auto-send instead of populating composer** (`ChatScreen.swift:661-673`) and active-chat `+` button hardcodes `defaultAssistantID` (`:582`).
15. **Broken Context Popover & v1.1 accuracy failure** (`ChatModalsView.swift:167-320`, `ContextBudgetCalculator.swift:12-94`) — hardcodes `memoryTokens: 0`, omits lorebooks/summaries/attachments/reserved tokens, hardcodes `262_144` max / `131_072` reset, mutates global limit, misses `Chat Volume`, `Cumulative Billed`, `Context Sources`, confidence badge, `Images: X / Y`.
16. **Broken Message Actions / Editing / Copy / Branching** — Edit uses cramped `.alert`; Regenerate appears on *every* assistant message (`ChatScreen.swift:1315`) but regenerates the *last* turn; `< 1/N >` hides at `1/1` and wraps modulo instead of generating alternates; trash deletes entire node (no swipe-delete); Copy sheet uses paragraph checkboxes instead of freeform text selection.
17. **Dead AI Engine Settings** — zero tool-calling, no OpenAI Responses API (`useResponseApi`), no Gemini `safetySettings: OFF` (breaks NSFW/RP) or `thinkingConfig`, no Claude/OpenAI reasoning config, no `conversation.override*` samplers, no OpenAI `top_k`/`min_p`/`repetition_penalty`, sends `temperature` to `o1`/`o3`/`o4`/`gpt-5` (HTTP 400), ignores `disabledKeyIds`/`keyRotationStrategy`, `model.customHeaders`/`customBodies`/`reasoningEffort`, and `balance*`.
18. **Fake Probes, Fake Sliders, Fake Updates**:
    - `"Probe Live Capabilities"` (`ProvidersSettingsView.swift:1602`) is a local catalog lookup (0 network calls).
    - `"Credits Active"` (`ProvidersSettingsView.swift:1783`) is hardcoded fake text.
    - `"Prefer Lightweight Reasoning"` (`ProvidersSettingsView.swift:2147-2156`) is `.constant(true)`.
    - Memory `similarityThreshold`/`ragLimit` (`StatsAndImagineViews.swift:319-320`) and Storage `resolutionIdx`/`autoDeleteIdx` (`:437-438`) are local `@State` variables (never persisted).
    - `About` `checkUpdates()` (`RoleplaySettingsViews.swift:1262-1268`) is a fake 450ms `Task.sleep`.
19. **TTS Destructive Bugs** — cannot delete TTS providers or saved voices; speaker preview plays the *wrong* voice (`RoleplaySettingsViews.swift:1010-1017` never applies `v.providerVoiceId`); missing PlayHT `userId` & `.playht`/`.groq`/`.openrouter` branches; raw Gemini PCM passed straight to `AVAudioPlayer`.
20. **Presets / Lorebooks / RP Bugs** — Presets multi-file `.json`+`.zip` import drops remaining files (`PresetsSettingsView.swift:607-615`); `SillyTavernPresetCodec` drops `stop`/`top_a`/`preservedExtraJson`/legacy post-processing; Lorebooks ignore `sticky`/`cooldown`/recursion/`.atDepth`/`.role`; RP `"Plain Text"` uses `""` (no-op) instead of `"plain"`; Stats `"12 Months"` renders 12 weeks (84 days).

---

## Domain 1: Design System, Themes, Surfaces, Motion, Haptics, Sliders, Avatars, Primitives, Icons & App Shell

### 1.1 Theme System & All 8 Presets (`ThemePalette.swift` vs `ui/theme/*`)
- **CRITICAL — `DomChatThemePalette` unused & Light Mode broken:** `grep "palette\."` across `DomChatFeatures` returns only **10 lines** (`RoleplayTextFormatter.swift:90,106,137,199`, `ChatScreen.swift:1142,1151,1184`, `SideDrawerView.swift:120,180,324`). All primitives (`DomChatOneUIScaffold`, `DomChatSettingsGroup`, `DomChatSettingItem`, `DomChatGlassSwitch`, `DomChatSegmentedTabs`, `DomChatSheetHeader`, `DomChatSheetDragHandle`, `DomChatToastOverlay`, `DomChatSearchBar`, `DomChatSlider`) hardcode `Color.black`/`.white`.
- **CRITICAL — Missing M3 ColorScheme roles:** `DomChatThemePalette` (`ThemePalette.swift:35-46`) has 9 roles; missing 20+ (`secondary*`, `tertiary*`, `error*`, `outlineVariant`, `scrim`, `inverse*`, `surfaceDim/Bright`, `surfaceContainerLowest/Low/High/Highest`).
- **CRITICAL — AMOLED dark override divergence:** Android unconditionally forces `#000000` for dark surface roles (`Theme.kt:79-81`, `ColorMode.kt:35-46` hardcoded `true`). iOS only flattens when `isOled && dark` (`ThemePalette.swift:259-272`) and additionally overrides `outline = #262626` (Android keeps preset `outline`).
- **HIGH — 15 of 16 preset `outline` values on iOS are copied from Android's `outlineVariant`:**

| Preset ID | Mode | Android `outline` | iOS `outline` (`ThemePalette.swift`) | Other Notes |
|---|---|---|---|---|
| `oled_liquid_glass` | Dark | `#484856` | `#323340` (`:61`) | Wrong |
| `oled_liquid_glass` | Light | `#D1D1D6` | `#D1D1D6` (`:73`) | Match (adds explicit `onSurfaceVariant`/`surfaceContainer`) |
| `oled_black_white` | Both | Match | Match (`:75-100`) | Exact match |
| `seafoam_mint` | Dark / Light | `#89938E` / `#6F7975` | `#3F4945` / `#BFC9C4` (`:113,125`) | Wrong |
| `ocean` | Dark / Light | `#8A9297` / `#70787D` | `#40484C` / `#C0C8CD` (`:139,151`) | Wrong |
| `sakura` | Dark / Light | `#9F8C8E` / `#847374` | `#524345` / `#D7C1C3` (`:165,177`) | Wrong; **LOW:** Light `primaryContainer` passes 8-digit ARGB `0xFFFFD9DD` to `rgbHex:` (`:171`) |
| `spring` | Dark / Light | `#8F9285` / `#75796C` | `#44483D` / `#C5C8BA` (`:191,203`) | Wrong |
| `autumn` | Dark / Light | `#989080` / `#7E7667` | `#4C4639` / `#CFC6B4` (`:217,229`) | Wrong |
| `black` | Dark / Light | `#8E8E8E` / `#B5B5B5` | `#444444` / `#EBEBEB` (`:243,255`) | Wrong; **LOW:** Named `"Monochrome"` vs `"Neutral Black"`, Light `onPrimary` `#FFFFFF` vs `#FFFCFC` |
| `nightsky_blue` | Legacy | Migrates → `seafoam_mint` | Missing | LOW |

- **HIGH — Missing dynamic theming systems:** Material You dynamic color, `AssistantChatTheme` (HSL bitmap extraction from wallpaper/avatar), `ExtendColors` (50 tokens), `AtomOneDark/LightPalette`, `AppFieldColors`.

### 1.2 Glass / Frosted / OLED Surfaces (`AdaptiveGlassModifier.swift` vs `LiquidGlass.kt`)
- **Matches:** `cardRadius = 20`, `bubbleRadius = 18`, `specularBorderGradient`, `specularBorderSubtle`, `lightSpecularBorder`.
- **HIGH — Surface mode count & tint math:** Android has 4 modes (`SOFT_FROSTED`, `BALANCED_BLEND`, `FULL_WATER_LENS`, `OLED`); iOS has 3 (no `FULL_WATER_LENS`). `AdaptiveGlassModifier.swift:80-88` clamps tint alpha to minimum `0.05` whenever `hex != 0` (cannot reach `0%`), multiplies by `0.65` on iOS 26+ (`:123`), ignores `specularIntensity` scaling on `.frosted`/fallback (`if specularIntensity > 0`), and `.oled` (`:97-105`) paints pure black even over chromatic accents like red Stop buttons (Android preserves `max(r,g,b) > 0.20`). `< iOS 26` light mode omits border completely unless `subtleBorderInLiquid` (`:144`).

### 1.3 Motion, Haptics, Sliders, Avatars & Primitives
- **HIGH — Motion system missing:** No `DomChatMotion` (`0.86 / 260`), no `MotionPolicy` / `accessibilityReduceMotion` / `animationSpeedMultiplier`, no `pressScale` (`0.97` spring `0.55/400` vs iOS `0.985` easeOut `0.11/0.24`), no `entrance()` stagger, no `ExpandableContent` liquid curtain, no `RollingCounterText`, `AnimatedCheckmarkPath`, `OrbitalStatusRing`, `specularSweepOnTrigger`, no `LushGlideEasing (0.22, 0.61, 0.36, 1.0)` transitions or `SharedTransitionLayout`.
- **HIGH — Haptics (`DomChatHaptics.swift` vs `PremiumHaptics.kt`):** Missing **7 of 12** `HapticPattern`s (`Buildup`, `DragStart`, `DragEnd`, `Send`, `ScrollEdge`, `Selection`, `Cancel`). Dead `lightGenerator` allocated & prepared (`:6,15`). Bypasses 65ms debounce for `.thud`/`.success`/`.error` (`:23-25`). Zero haptics on back button, segmented tabs, glass switch, sheet close, and toast swipe-dismiss.
- **HIGH — Sliders (`DomChatSlider.swift` vs `DomChatSlider.kt`):** Missing Living Liquid Tank v4 physics (dual meniscus waves, slosh tilt, 40 micro-particles, caustic glow, pearlescent shimmer, split-color `DstIn` labels, snap dots, `LivingLiquidBudgetBar`). **Bugs:** `DragGesture(minimumDistance: 0)` (`:140`) hijacks vertical scrolling; `badgeTiltDeg` freezes when pausing mid-drag (`:150`); `@Binding value` only updates in `.onEnded` (`:184`). Geometry: full pill `23/18pt` vs `16.dp`; capsule badge `black@0.94` vs `12.dp` `#000000`; default liquid Seafoam `0x86D6BE` vs neutral silver-white.
- **HIGH — Avatars (`DomChatAvatarView.swift` vs `UIAvatar.kt`):** Missing `Cookie6Sided ↔ Circle` morph, 120Hz loading spin + counter-rotation, `EditableUIAvatar` (emoji/URL/crop/reset). Default `36pt` vs `32.dp`; adds `0.5pt` border; tinted backing vs `#000000`; blank-name fallback renders `""` vs `"A"`; 1-frame monogram flash on async load (`:179-185`).
- **CRITICAL — Missing `DomChatDestructiveConfirmDialog`:** Falls back to native `.alert`/`.confirmationDialog` instead of floating `#000000` 20dp glass card + solid `#E53935` Delete button w/ trash icon.
- **HIGH — `DomChatToastOverlay` (`DomChatPrimitives.swift:720-848` vs `AppToast.kt`):** Single toast (Android queues 4), `2.8s` default (Android `6.0s`), no action button, no >80-char expand, no animated checkmark/sweep, `"sparkles"` icon on Normal (Android has none). **BUG:** `dragOffsetX` (`:795,833-835`) is **never reset to `0`** after swipe-dismiss — every subsequent toast spawns shifted off-screen!
- **HIGH — `DomChatGlassSwitch` (`:490-548`):** No drag/recoil/overshoot, no white@0.6 thumb border, no haptic, no light-mode unchecked track, `relativeLuminance` omits sRGB linearization.
- **MEDIUM — Other Primitives:** `DomChatSegmentedTabs` (15/12pt, no haptic, no real-glass mode); `DomChatSheetDragHandle` (`top 8/bottom 6`, no light mode); `DomChatSheetHeader` (no `badge` slot, `32pt` circled close vs Android borderless `20dp`); `DomChatSearchBar` (`46pt` vs `52.dp`, hardcoded black); missing `DomChatGlassPillButton`, `DomChatGlassChip`, `DomChatGlassCard`, `EmptyStateCard`.

### 1.4 Catalog Icons & SVG Parser (Cross-Verified)
- Both bundle `188,186`-byte `domchat_catalog.json` + **124 SVGs** (zero diff on disk).
- **HIGH — `SvgPathParser.parseSVG` (`DomChatSvgIcons.swift:124`)** uses regex `\sd="([^"]+)"` and ignores non-`<path>` elements and `stroke`/`fill="none"`:
  - **4 icons render COMPLETELY BLANK** (no `\sd="..."` match): `monsterapi.svg`, `openpipe.svg`, `predibase.svg`, `reka.svg`.
  - **9 icons drop non-path primitives** (`<circle>`, `<rect>`, `<ellipse>`, `<polygon>`, `<polyline>`, `<line>`): `aiml.svg`, `lepton.svg`, `monday.svg`, `monsterapi.svg`, `openpipe.svg`, `portkey.svg`, `predibase.svg`, `writer.svg`, `yi.svg`.
  - **4 icons use `fill="none"` + `stroke=`** (filled solid instead of stroked): `helicone.svg`, `monsterapi.svg`, `openpipe.svg`, `predibase.svg`.
  - **11 unique affected SVGs** total.
- **MEDIUM:** Missing `tavern.png`, `SiliconFlowPowerByIcon`, LobeHub CDN disk cache.

### 1.5 App Entry, `Info.plist`, Navigation Shell & Safe Areas
- **CRITICAL:** `.toolbar(.hidden, for: .navigationBar)` (`DomChatPrimitives.swift:314`) disables interactive swipe-back on all 29+ pushed screens (0 `interactivePopGestureRecognizer` patches in repo).
- **CRITICAL:** `DomChatOneUIScaffold` header background (`Color.black.opacity(0.92)`, `:289`) does not extend into top safe area — scrolled content bleeds behind status bar / Dynamic Island.
- **HIGH:** Empty `UILaunchScreen` (`Info.plist:41-42`); missing `SplashRevealOverlay`.
- **HIGH:** `Info.plist` missing `NSCameraUsageDescription`, `NSPhotoLibraryAddUsageDescription`, `CFBundleURLTypes` (`domchat://assistant`), `NSAppTransportSecurity` (local LAN HTTP servers like Ollama/LM Studio will be blocked by ATS).
- **HIGH:** Missing `RouteActivity` flows: Share Sheet target, Quick Ask, shortcuts, spontaneous notification deep-link routing, `KeyRoulette` auth error toast, backup cleanup toast, `AdaptiveSettingsScaffold` on iPad (`width >= 840dp && height >= 600dp`).
- **MEDIUM — `DomChatOneUIScaffold` vs `OneUITopAppBar`:** Fixed `170pt` height vs `30%` screen height; `52pt` nav bar vs `56.dp`; fade-in threshold `0.72` vs `0.80`; bottom fade comment says `64pt` but renders `36pt` unblurred vs `64.dp` with `5.dp` blur; back button `40pt` circle chevron w/o haptic vs borderless `48.dp` `ArrowBack` w/ spring+Pop; bottom optical chin `72pt` vs `56.dp`.
- **MEDIUM — `DomChatIOSApp.swift`:** `fatalError` if SQLite init fails (`:46`); `scheduled-message.refresh` posts hardcoded stub notification (`:95-113`); `memory.refresh` is a no-op (`:88-94`); unconditionally schedules both BG tasks on launch (`:115-123`).

---

## Domain 2: Onboarding, Chat Screen, Side Drawer, Roleplay Text & HTML Cards

### 2.1 Onboarding (`OnboardingView.swift` vs `OnboardingPage.kt`)
- **CRITICAL:** Reduced from **13 states** to **5 linear states** (`intro` → `providerOverview` → `guidedKey` → `manualDefaults` → `success`); no back navigation.
- **CRITICAL:** Missing `ManualModels` live model fetching + multi-select; `commitSelectedProvider()` picks `models.first` (`:283`).
- **CRITICAL:** `ManualDefaults` rows (`:194-206`) are **static read-only rows** (no dropdown selectors, no required-model guard).
- **HIGH:** Missing `Bridge`, `GuidedChoice`, `GuidedSignup`, `GuidedKeyLink`, `ManualKeyLink`, `CustomProviderKeyPage`, `LocalModels` cards; no `ON_PAUSE`/`ON_RESUME` auto-advance.
- **HIGH:** Intro icon animation completely wrong: drops vertically `y:-140→0` with 3 infinite white circles (`:78-109`) instead of `2.4x→1.0x` scale drop → `Thud` → 3 theme-colored blurred ellipses + `0.34/340` bounce → `-64dp` shift + text fade-in.
- **MEDIUM:** Copy/styling drift: missing `"Skip intro"` on Intro; buttons solid white/black (`48pt`) vs `#000000` / `#F2F2F7` (`52.dp`); fires both `.pop` AND `.success` back-to-back on finish (`:240,252`); `Skip` exits without saving `apiKeyInput`.

### 2.2 Chat Screen Backdrop, Top Bar & Empty Stage (`ChatScreen.swift` vs `ChatPage.kt`, `Background.kt`, `NewChatContent.kt`)
- **Cold-Start Default:** Same UUID (`0950e2dc-9bd5-4801-afa3-aa887aa36b4e`), but **CRITICAL prompt lie**: `makeGenericalAssistant()` (`DomainModels.swift:1480`) claims `"The UI supports LaTeX rendering"`.
- **HIGH — Backdrop:** 2-tier precedence (`assistant ?? global`) vs Android 4-tier (`per-chat → conv → assistant → global`). `globalBackgroundBlurStyle` (`BOTTOM_FADE`) and `globalBackgroundBlurHeightFraction` are **ignored at render time** (`ChatScreen.swift:483`). Center crop vs `BiasAlignment(0,-0.4)`; no crossfade; flat black vs radial `#1E2235@0.40` caustic; bottom `200pt` fade stays visible on empty chat.
- **HIGH — Top Bar (`ChatToolbar`):** Right `+` button in active chat hardcodes `DomChatDefaults.defaultAssistantID` (`:582`) instead of current assistant! Only 2 action modes vs Android's 4 (missing `CompactNewChat` & preview/share `Close` button). Title pill adds `black@0.35` box (Android is transparent). Context ring is in top bar (missing reserved-output arc) — **bonus Android bug:** Android's `ContextMeterAnchor`/`ContextMeterButton` (`ChatPage.kt:4463-4585`) are dead code never called by `ChatToolbar`.
- **MISSING:** Search Preview Mode (`ChatSearchModeBar`) and Share Multi-Select Mode (`ChatShareSelectionModeBar`).
- **CRITICAL — Starter Chips:** Tap **immediately sends** 3 of 4 hardcoded non-RP prompts (`:661-673`) instead of populating composer & focusing keyboard with Android's exact `*...*` starter text (`NewChatContent.kt:76-79`).
- **HIGH — Empty Stage Visibility & Temp Chat:** Stays visible when typing without focus; avatar not tappable (no `AssistantPickerSheet`); `isTemporaryChat` never passed to `sendUserMessage` (`:954`). Always 2×2 capsule grid (no distinct `TEMPLATES` card layout or stagger). Different greeting/temp-chat copy.

### 2.3 Message List, Bubbles, Streaming & Composer (`ChatScreen.swift` vs `ChatList.kt`, `ChatMessageV2.kt`, `MinimalChatInput.kt`)
- **HIGH — Streaming Auto-Scroll:** Only fires on `onChange(of: nodes.count)` (`:777-781`) — does NOT follow growing streamed tokens and lacks drag-detach / `isAtBottom` reattach.
- **HIGH — `MessageJumper`:** Always visible (`:784-804`, blocks content!) instead of auto-hiding `1500ms` after scroll stop; chevrons hard-jump to `count-3`/`count-2` instead of `firstVisible ± 1`.
- **HIGH — `CompactionBadge`:** Not gated on `enableCompaction`. *(Bonus Android bug: Android collapsed text says `"Compacting…"` even after finishing at `ChatPage.kt:5166`.)*
- **MISSING:** `PhantomLoadingTurn` / waiting pill, `"Clear Context"` truncate divider, consecutive-turn grouping & corner morphing, entrance stagger.
- **CRITICAL — Action Toolbar & Swipe Gestures:** No horizontal drag-swipe pagination on bubbles (Android: `50px` user / `48.dp` assistant). Same toolbar order for user & assistant (Android differs). Regenerate shown on *all* assistant turns (mutates last turn!). Branch `< 1/N >` hides at `1/1` and wraps modulo instead of generating alternates. Trash deletes entire node (no swipe-delete).
- **HIGH — Bubble Styling & Headers:** No `maxWidth: 85%` cap; no Messenger blue `#0A84FF` user bubble; no glass/frosted bubbles. Assistant header truncates at 28 chars (vs 3 words), ignores `showModelIcon`, shows inline `· modelDisplayName`, places timestamp *below* name (inverted). User header gates avatar on `showUserAvatarInHeader`, omits date on older days.
- **HIGH — Reasoning Dropdown:** Always says `"Thinking process"` (no `"Thought for X.Xs"`), plain text (no Markdown/reasoning regex), auto-expands on streaming start (`:1208`).
- **MISSING — `CustomGreetingDialog`**, **Composer STT** (long-press `+`, waveform, mic), **floating `36.dp` scroll-to-bottom FAB**, **fullscreen composer editor (`>=5` lines)**, **inline `"Editing"` badge**, **long-press Send without reply**, **clipboard image paste & attachment crop**, **inline composer cards** (`WorkspaceRequired`, `CharacterQuestions`, `ToolApproval`).
- **HIGH — Send/Stop Button Visuals:** Send is solid white/black (Android: `#000000` glass/white arrow); Stop is flat red circle (Android: `#5A0C0C@0.45` + spinning `#FF5A5A` `OrbitalStatusRing` + `#FF1E1E` square). Placeholder adds `"..."` (`"Message \(name)..."`).
- **LOW:** Token usage omits cached count & number formatting; attachment tiles `140pt` vs `72.dp` (no archived placeholder); `errorBanner` is persistent inline red card.

### 2.4 Side Drawer (`SideDrawerView.swift` vs `ChatDrawer.kt`, `ConversationList.kt`)
- **HIGH:** Fixed `320pt` (does not animate to `600.dp` on search, no `80.dp` tablet rail). Discrete `24pt` edge-strip drag (`onEnded` snap — does **not** follow finger!).
- **HIGH:** Search filters **titles only** (Android searches titles + message body w/ `"Message content match"` badge); quick actions stay pinned above search instead of scrolling inside list below search.
- **HIGH:** Bare single-line text rows — **missing** `72.dp` height, right-edge 35% faded character portrait, fork icon, 3-word truncation, `"X messages · time"`, active spinner, completion dot.
- **HIGH:** Missing `"Redo Title"` in context menu; **deletes immediately with ZERO confirmation dialog** (only inline Undo banner).
- **MEDIUM:** Quick-action labels shortened (`"Stats"`, `"Janitor"`, `"Characters"`). Greetings reduced from Android's **8 time buckets** to 4 generic ones. Date headers plain white text vs `PinnedHeader` + pin icon + primary tint. Empty state copy differs (no icon). Footer docked below scrollview (no `96.dp` bottom fade). Active row `white@0.14` vs `#000000` + subtle border.

### 2.5 Roleplay Text & HTML Cards (`RoleplayTextFormatter.swift`, `HtmlCardWebView.swift` vs `Markdown.kt`, `RichHtmlCard.kt`, `SimpleHtmlBlock.kt`)
- **CRITICAL — Inline-only Markdown (`RoleplayTextFormatter.swift:110-113`):** **No** headings, lists, blockquotes, horizontal rules, fenced code blocks (highlighting/copy/save/HTML preview), GFM tables, LaTeX, Mermaid, `<think>`/`<thinking>` stripping, inline Markdown images, `==highlight==`/`++underline++`, inline HTML (`<span>`/`<font>`/`<u>`/`<mark>`/`<sub>`/`<sup>`), streaming fade-in reveal, or BiDi/RTL.
- **HIGH — RP Style Bugs:** Custom rules cannot match across newlines (`[^\n]+?`) and overwrite delimiters visibly; quote loop (`:163-180`) clobbers inner `*action*` colors and uses fragile character offsets; `RoleplayRichTextView.==` (`:87-96, 191-200`) **omits `customActionColorHex`, `customDialogueColorHex`, `customUserTextColorHex`, `useSystemFont`** (color changes don't re-render!), and caches by `text.hashValue`.
- **CRITICAL — HTML Card Detection & Security (`HtmlCardWebView.swift`):** Naive whole-message substring check (`<div`, `<style`, `<details`, `<table`, `<section`) hijacks entire mixed Markdown+HTML messages into `WKWebView`! Pure `<style>` blocks render `120pt` blank boxes. **Zero HTML/CSS sanitization** (`<iframe>`, `<object>`, `<embed>`, `<form>`, `@import`, `position:fixed`, `100vh` not stripped).
- **HIGH — HTML Styling & Sizing:** Missing all `--SmartTheme*` CSS vars, `<details>`/`<summary>` styling, `img/svg { max-width: 100% }`, `overflow-x: hidden`, `#93C5FD` links, `700dp` height cap + internal scroll + `"Full View"` reader modal, shimmer placeholder, `baseURL: "https://janitorai.com/"`, and `140ms` streaming reload debounce.

---

## Domain 3: Chat Modals, Popovers, Bottom Sheets & Message Actions

- **HIGH — Presentation Architecture:** All sheets use native SwiftUI `.sheet` with opaque `Color.black` and arbitrary detents (`0.55`–`0.92`) instead of Android's translucent floating `DomChatInWindowBottomSheet` / anchored overlay popovers (loses live wallpaper blur). `CharacterNotesBottomSheet` rolls a custom header/close circle instead of `DomChatSheetHeader`.
- **CRITICAL — Edit Message:** Uses cramped native `.alert("Edit Message")` (`ChatScreen.swift:439-455`) instead of inline composer editing.
- **HIGH — Delete Message:** Native `.alert` with wrong copy (omits `"subsequent replies"`), no Undo toast, no swipe-only deletion.
- **3-Tab "Add to Chat" Sheet (`ChatModalsView.swift:9-163`):** No horizontal swipe paging between tabs; `0.64` detent leaves huge dead space on `232pt` Media tab; **CRITICAL:** Camera opens Photo Library (`:1014`); Roleplay & Models rows show hardcoded static subtitles (no live active counts/depth/temp/min-p/streaming ms); missing Skills/Plugins/Search pickers.
- **Context Usage Popover (`ChatModalsView.swift:167-320` vs `ChatPage.kt:4375-5097`):**
  - Opens as bottom `.sheet` instead of anchored toolbar popover.
  - Wrong formatting (`"used / total tok"` uncompacted vs `"12.4k of 128k tokens"` + `"available"`); hardcoded `"Floor: 8,192 tok"`.
  - **CRITICAL math:** `memoryTokens: 0`, omits lorebooks/summaries/attachments/skills/tools/reserved output from bar & percentage.
  - **CRITICAL slider:** Hardcodes `262_144` max / `131_072` reset and clobbers **global** `maxContextTokens` instead of per-model limit.
  - **CRITICAL v1.1 gap:** Missing `Chat Volume` (words & chars), `Cumulative Billed` (shows `Last Billed` only), `Context Sources` breakdown, confidence badge (`Estimated`/`Provider counted`/`Exact`), `"Summarizing older messages…"`, and `Images: X / Y`. `Available Input` shows `total - reserved` instead of remaining after used!
  - `ChatInfoBottomSheet.kt` missing entirely.
- **Sub-sheets:**
  - `AuthorsNoteSheet`: **CRITICAL** no-op save (`ChatScreen.swift:263-265`).
  - `PerChatWallpaperSheet`: **CRITICAL** overwrites global wallpaper; Reset is no-op (`:286-294`).
  - `ChatSamplersSheet`: defaults `0.8/0.95` vs `1.0/1.0`; writes to assistant globally (ignores `conversation.override*`).
  - `CharacterNotesBottomSheet`: raw plain text (no HTML/CSS/Markdown), hardcodes `"By Unknown · v1.0"`, no empty state.
  - `PromptPresetsBottomSheet`: total vs enabled block count in tab, allows disabling `CHAT_HISTORY` (`Core` guard missing), no empty states, doesn't clear `activeChatPresetId`.
  - `LorebooksPickerSheet`: **HIGH** mutates assistant globally instead of `conversation.enabledLorebookIds`, no cover thumbnails, no empty state.
  - `PersonaPickerBottomSheet`: closes immediately on tap (no toast/animation), no fallback default persona if empty, no delete.
  - `ContextBudgetSheet` & `TextStylingSheet`: open **global** settings views instead of per-chat override sheets.
  - `StreamingAnimationSheet`: missing Cancel button; global instead of per-assistant.
- **Message Actions & More Sheet:**
  - **PASS:** Button order matches (`[ContextStack] → Copy → Regen → Edit → More → Branch → Delete → Fork`, Delete left of Fork!).
  - **CRITICAL:** `HStack(spacing: 12)` lacks `FlowRow` wrapping & hit padding; Regenerate shown on older turns; Branch hidden at `1/1` & wraps; trash deletes whole node; `continueLastMessage()` & `impersonateUserDraft()` dead (no UI trigger).
  - **HIGH:** `ChatMessageActionsSheet` missing `"Render with WebView"`, Delete row is black outline instead of solid `#E53935` red fill w/ white text, `"Read Aloud (TTS)"` copy drift.
  - **MISSING:** `UserMessageDropdown` long-press menu.
  - **CRITICAL — `ChatMessageCopySheet`:** Paragraph checkbox picker (`selectedLines`) instead of freeform word-level `SelectionContainer` + empty state.
- **Context Sources (`ContextSourcesSheet`):** Plain green capsule vs stacked `24×32dp` miniature covers. Missing `Skills/Modes` section; Memories only shows aggregate count (no text/reason); Lorebooks shows names only (no covers/`#N`/reason).
- **MISSING Subsystems:** `ChatMessageTranslation` (10-language dialog + inline collapsible), `SearchPicker`, `ActivityPill` & `ActivityTimelineSheet` (4,665 LOC Android), `ChatMessageTools` previews (tool parts silently dropped!), `ask_user` questionnaire card, `UpdateDialog`, `TextSelectionSheet` (Quick Ask), `ShareSheet` (QR multi-page).
- **Chat Export (`Export.kt` vs `ChatModalsView.swift:1364-1394`):** **CRITICAL** unreachable (`showExportSheet` never set `true`); lacks Image PNG export, Copy to Clipboard card, per-message selection, and 3 toggles (`Include reasoning`, `Include tool calls`, `Troubleshooting details`).
- **Image Preview (`ZoomableImageSheet`):** `.sheet` instead of fullscreen dialog, single image only (no pager), no pan when zoomed, close button top-leading `36pt` (Android top-end `52dp`), no Save/Download button, no prompt caption.
- **Model Picker / Reasoning Picker / Voice Selector:**
  - `ChatModelPickerSheet`: no drag-reorder favorites, no auto-scroll to active, no long-press provider detail, fake `"Credits Active"`, text tags vs modality icons, no empty state, duplicates recents in favorites.
  - `ReasoningPickerSheet`: **HIGH** hardcoded 6 static options regardless of model (no `BINARY` / `EFFORT` / `BUDGET` model-aware modes); auto-closes on tap; global assistant scope.
  - `VoiceSelectorSheet`: pills at bottom (no icons), no auto-scroll, no speed/pitch/locale tags, no empty state, **bug:** no checkmark on individual saved voice rows (`ProvidersSettingsView.swift:2239`).

---

## Domain 4: Character Hub, JanitorAI Hub, Character Inspector, Codecs & Cropping

- **Size Gap:** ~14,181+ LOC Android vs ~2,678 LOC iOS.
- **CRITICAL — Exact Root Cause of `"Generical"` → `"enerical"` Clipping (`CharacterHubView.swift:290-355, 824-875`):**
  - `GenericalAvatar.imageset/generical.jpg` is `1024×1024` (1:1). Inside `LazyVGrid` (`174×256pt` slot at `aspectRatio 0.68`), unconstrained `Image.resizable().scaledToFill()` scales to `256×256pt`, expanding `ZStack` width by `+82pt` (`-41pt` offset left). `.clipShape` slices off the leading `"G"` (and hits **every square/landscape JanitorAI card** too!).
  - **Fix:** Move image into `.background { ... }` / `.overlay { ... }.clipped()` and align `.top` (Android uses `Alignment.TopCenter` everywhere; iOS `CharacterInspectorSheet` also center-crops heads off!).
- **Local Character Hub:**
  - **HIGH:** Missing `"Filter"` tag dialog; `Recent` sort is a **no-op** (`:639`), missing `Newest`/`Oldest`/DB activity sort & persistence; Groups/Folders CRUD is dead stub (`newGroupAlert` unused at `:604-605`), no long-press `CharacterActionPopover`; delete has **no Undo** or impact count; batch/webp/zip import missing; **CRITICAL** drops `embeddedLorebook` & `embeddedRegexes` + swallows errors with `try?` (`:810-819`).
  - **MEDIUM/LOW:** `"1 Character(s)"` / `"N greeting(s)"` hardcoded `(s)`; `lineLimit(1)` vs `2`; only first 3 tags w/ static `24pt` fade; white FAB vs `#000000` bordered FAB; list row `48×48` w/ no blurb vs `48×64`; clone naming `" Copy"` vs `" (Copy)"`.
- **Character Inspector Sheet (`CharacterInspectorSheet.swift` vs `CharacterHubPage.kt:2411-3938`):**
  - **HIGH:** No `Deleted` creator badge, no URL resolution, `onOpenCreator` passed `nil` from local hub (`:770-801`); raw unstripped HTML leaks in Notes blurb & tab (`HtmlCardWebView.swift` unused here!); Lorebooks tab is **read-only** (no toggle/detach/attach); missing inline `Character Voice` TTS selector.
  - **MEDIUM:** Hero center-crops instead of `.top`; full-screen viewer lacks pinch/save/`.asset` support; token stats formula mismatches Android (`perm`/`temp` swapped `personality` vs `exampleDialogue`); Personality & Greetings tabs lack markdown/HTML/carousel; hardcoded `(s)` badges.
  - **Start Chat Haptic Timing (`294b5f1` / `d2dcfe1`):** Android `Pop` on tap → `520ms` → stage 2 → `620ms` → `Success` → `220ms` → `onStartChat()`. iOS skips tap `Pop`, runs `360ms` → `460ms` → `.success` → `160ms` → `onStartChat()` (misses liquid wave & sparks).
- **JanitorAI Hub (`CharacterHubView.swift` + `CharacterHubClient.swift` vs `SettingJanitorPage.kt` + `JanitorCreatorsUi.kt`):**
  - **CRITICAL:** `HubImportOptions.startChatImmediately` defaults to `true` (exits hub immediately!). Drops `tags`, `characterVersion`, clean `chatName`, and inverts `bio`/`description` priority.
  - **CRITICAL:** **Never calls `GET /api/creators` or `POST /api/following`** — Creators tab only scrapes already-loaded bots; Following tab has no avatars/stats/Latest Feed!
  - **CRITICAL:** `JanitorCharacterInspectorSheet` (`:902-970`) is a **68-line stub** vs Android's 1,095 lines — no auto `POST /api/extract`, no verified badge, no counts/tokens/tags, no `"Import Again"`, no emerald wipe, **zero tabs (`Notes`/`Personality`/`Greetings`)**, no HTML/markdown, no full-screen hero viewer.
  - **HIGH:** Sends `&nsfw=` param (Android doesn't) and omits `NSFW`/`Limited` card badges; tag filter is single-select 8 plain strings (Android: 14 emoji multi-select w/ `&min_count=20` & odd-count buffer); Creator Profile Sheet missing avatar/verified/stats/sort/search/pagination/bio strip.
  - **MEDIUM:** Missing `"Trending 24h"` feed mode & persistence; `sortOption` duplicates feed; link paste lacks 350ms debounce & skips preview; **0 retries** (Android 3x backoff) & no shimmer skeletons; card drops msg count & compact formatting (`1.2K`).
- **Character Editor (`SettingsHubView.swift:970-1559` vs `assistant/detail/`):**
  - **CRITICAL (`AssistantModelsSubPage`):** Missing **Chat Model**, **Background Model**, **TTS Voice**, **Reasoning Level**, and per-sampler nil/Global reset toggles.
  - **HIGH:** **No interactive image cropper** (`CropImageScreen`/`SquareCropImageScreen` missing — silently center-crops to 512×512 PNG); **missing `assistant.background` wallpaper field**; Profile missing **Creator**, **Version**, **visible/removable tag chips** (can add tags, cannot see or remove them!), active hours `RangeSlider`, spontaneous mode picker; Detail Export is JSON only (`exportCharacterCardPNG` dead!) and Delete has no confirm dialog; Advanced `"Add Regex Script"` adds uneditable empty script, missing custom headers/body, `postHistoryInstructions`, `authorNote`; **Tools/MCP/Skills intentionally omitted**.
  - **MEDIUM:** Markdown editor previews render raw plain text; Greetings missing reorder/preview/tokens/macros; Memory page exists separately but **not linked from Assistant Detail**; UI subpage missing jumper pos, code wrap/collapse, per-char font scale, tri-state reset.
- **Codecs (`PNGCharacterCardCodec.swift` vs `AssistantExportImport.kt`):**
  - **CRITICAL/HIGH:** Missing WebP, ZIP/CharX, DomChat/LastChat Bundle import/export, PNG export UI, V2 JSON export drops `character_book`/`tags`/`character_version`/`post_history_instructions`/regex `extensions`; import drops `post_history_instructions`, `character_version`, `tags`, HTTP avatar URL, object `alternate_greetings`; PNG export throws if source isn't already PNG.

---

## Domain 5: Settings Hub, Display, UI Customization, Fonts, About, All Chats, Storage & Unported Routes

### 5.1 Settings Hub (`SettingsHubView.swift` vs `SettingPage.kt`)
- **HIGH:** Search keeps all 5 empty category shells visible (no `"Search Results (N)"`, no empty state) and skips subtitles/categories/many keywords.
- **HIGH:** Warning banner logic false-positives on keyless local providers (`!anyKey` vs `all { models.isEmpty() }`), hides during search, uses red tint + chevron + different copy (`"Provider Configuration Required"` vs `"Please configure API"`).
- **HIGH:** Standalone `Storage & Cache` row missing (merged into `"Backup, Restore & Storage"`). No `developerMode` wrench icon. Hardcoded `"Version 1.1.0 (36)"` vs `"1.1.1 (48)"`.
- **LOW:** Pluralization bugs everywhere (`"1 personas"`, `"1 characters"`, `"1 lorebooks"`, `"1 rules"`, `"1 presets"`, `"1 entries"`, `"1 greeting(s)"`, `"1 saved voices"`, etc.). Colorful SF Symbols + generic `globe` (vs monochrome white + `janitorai_logo`). `24pt` corner radius vs `16.dp`; dividers added; no entrance stagger; `131072 / 1000` prints `"131k"` instead of `"128k"`.
- **MISSING (HIGH):** **No iPad adaptive two-pane layout** (`SettingsAdaptiveScaffold.kt` — `336.dp` pane at `>= 840×600`). Zero `horizontalSizeClass` / `isPad` checks in `DomChatKit`.

### 5.2 Display, Bubbles, Wallpaper & Chat Layout (`DisplaySettingsView.swift`, `RoleplaySettingsViews.swift`)
- **HIGH:** Root live preview (`232pt`) lacks context ring, `MoreVert`, `PreviewMiniComposerRow`, ignores `chatMessageStyle` & `bubbleSurfaceTier`, and misses `BOTTOM_FADE`.
- **HIGH:** `SurfaceOpticsSubPage` & `ChatBubblesSubPage` lack swipeable **`TabbedPreviewDeck`** live specimen carousels, lack **`TintColorPickerDialog`** (`glassTintHex`/`chatBubbleTintHex` unreachable!), lack **`bubbleDepthScale`** slider, lack **`AnimationSpeedLevel`** (`0.5x`/`1.0x`/`1.5x`), lack `Motion` subpage (replaced with `Fonts`), fail to hide OLED sliders / show `"Pure OLED Bubbles Active"`, and notification toggle skips `UNUserNotificationCenter` permission request!
- **MEDIUM:** Wallpaper preview is stubbed text overlay (no mini chrome/bubbles, no `BOTTOM_FADE` preview), sliders stay visible even when no wallpaper is set. Shader restart toast has no Restart action.
- **UI Customization (`ChatsSettingsView`):** Near parity on controls, **but** misses conditional hiding (`Show Avatar in Header` when `NONE`, `Jumper on Left` when disabled), omits subtitles, and **all 5 code-block & streaming flags are dead in `ChatScreen.swift`**.

### 5.3 Fonts & Typography (`DisplaySettingsView.swift:508-652` vs `SettingFontsPage.kt`)
- **CRITICAL:** **0 `.ttf`/`.otf` fonts bundled** in iOS (uses `Georgia`/`Palatino`/`Baskerville`/`Avenir Next`/`Menlo` instead of `Geist Serif`, `SF Pro`, `Geist`, `Google Sans`, `New York`, `Instrument Serif`, `Geist Mono`, `SF Mono`, `Google Sans Code`).
- **HIGH:** `codeFontName` is read-only (**no Code/Mono font picker or importer**); **`fontSizeRatio` out-of-range bug** (`0.5...2.0` on Chat Layout vs unclamped `0.85...1.35` on Fonts!). Missing `Reset All`, `All`/`Sans`/`Serif` tabs, 2-col `"Aa"` grid, collapse when system font ON, custom font delete dialog, variable axes/OpenType toggles, silent `CTFontManager` errors.

### 5.4 All Chats & History (`SettingsHubView.swift:864-948` vs `SettingChatsPage.kt`)
- **HIGH:** Missing character avatars, character tag pill, **`Branch` badge (v1.1.1 black glassy border — `conv.isFork` unused!)**, **`Merged` badge (`isConsolidated` missing)**, chat/msg counts, **SillyTavern `.jsonl` import/export**, **Sort menu**, **multi-select batch delete**, **Manage Chat sheet**, delete confirmation, and empty state. Pin icon emerald vs `#FFD60A` yellow.

### 5.5 Storage & Cache / About / Unported Routes
- **CRITICAL — Storage:** Dead `@State resolutionIdx`/`autoDeleteIdx` sliders (never persisted; wrong label `"Auto-Delete Old Chats"` vs `"Delete old chat images"`). Missing entire 1,898-line `SettingChatStoragePage` (hero pills, 14 categories, duplicate space, maintenance worker, embeddings cache inspector, 2-col file browser grid w/ filters/sort, orphaned uploads).
- **CRITICAL — About (`RoleplaySettingsViews.swift:1150-1269`):** `checkUpdates()` is a **fake 450ms sleep**; `autoCheckUpdates` unused; hardcoded `1.1.0 (36)`; missing `Source Code` GitHub link & `System Information` (OS/Device/Arch); `88pt` logo vs `240.dp`; solid white pill vs `#000000` bordered button.
- **Unported Routes:** `SettingWeb` (MISSING, foreground-only possible), `SettingSkills` (MISSING, HIGH), `Workspaces`/`Terminal` (MISSING / N/A sandboxed iOS), `Developer` (MISSING / LOW stub), `SettingLocalLlm` (MISSING), `SettingAndroidIntegration` + `WaveOriginPicker` (N/A Android OS), `BackupWebDav` (MISSING).

---

## Domain 6: Providers, Models, Reasoning Config, Key Pool, Balance, Search, TTS & Local LLM/STT

- **HIGH — Icon Picker:** Only 124 local SVGs — no local image picker (even though `customIconPath` is supported in render!), no live LobeHub PNG search/CDN fetch, no reset button.
- **MEDIUM/HIGH — Provider Presets:** `NanoGPT` URL/desc/balance/setupModels drift; **`ComfyUI`** is a fake `type: "openai"` stub (no workflow JSON or node mapping); **`LiteRtLocal`** missing; catalog drops `streamOptionsMode`, `imageResponseModalitiesMode`, `reasoningContentReplayMode`, `promptCacheMode`, `reasoningBehavior`, `setupDefaults`, `setupSearchService`. Default seeded providers differ (iOS seeds 3 hardcoded; Android `emptyList()`).
- **Providers List & Detail:**
  - **CRITICAL:** Dead `useResponseApi`, `balanceEnabled`/`ApiPath`/`ResultPath` (fake `"Credits Active"` text!), `model.customHeaders`, `model.customBodies`, `model.reasoningEffort`.
  - **HIGH:** Missing **Google Vertex AI** (`serviceAccountEmail`, `privateKey`, `location`, `projectId`), **QR Import/Export**.
  - **MEDIUM:** Missing drag-reorder, swipe-delete, list search bar, protocol URL rewriting, `ConnectionTester` model picker (blindly picks `models.first`!). Bare `SecureField` (no eye reveal toggle). Disabled providers not desaturated; missing `AiHubMix` `"10% off"` badge; single-select tag filter.
- **API Key Pool:**
  - **CRITICAL:** `disabledKeyIds` and `keyRotationStrategy` **completely ignored** in `ChatService.swift:915-926`! Disabled keys still get sent!
  - **HIGH:** Primary key split out of pool; missing drag-reorder, swipe-delete w/ Undo, custom key names, edit dialog, reveal toggle, health error indicators, `ApiKeyPoolSettingsDialog`, and active count pill.
  - **Bug:** `EditModelSheet` (`:1556-1557`) stores untrimmed custom header keys.
- **Models & Reasoning Config:**
  - **CRITICAL:** `"Probe Live Capabilities"` (`:1602`) is **fake** (local catalog lookup only; 0 network calls!).
  - **HIGH:** Missing `ModelReasoningConfigEditor` (`EFFORT`/`BUDGET`/`BINARY` + 5 presets + token bounds) and per-model `ProviderOverrideSettings`.
  - **MEDIUM:** `RemoteModelDiscoverSheet` discards server `context_length`/`inputTokenLimit` (`:1420-1422`), has **empty-list `"Deselect"` bug** (`:1311`), can't toggle already-added models; `EditModelSheet` uses **213-tap `Stepper`** for `128k→1M` instead of numeric field, misses `maxImagesInContext`, `ImageGenerationMethod`, `ModelSttOptionsForm`, `outputModalities`, icon selector; no drag-reorder/swipe-delete/confirm on model delete.
- **Default Models (`SettingModelPage`):**
  - **HIGH:** `ChatModelPickerSheet` does **not** filter by `ModelType` or `isBackendModel` (shows IMAGE/EMBEDDING/STT/backend models in Chat picker!).
  - **HIGH:** Fake `"Prefer Lightweight Reasoning"` switch (`.constant(true)`, `:2147-2156`); stubbed embedding refresh button (`:2010-2020`); missing Clear buttons on Suggestion/Summarizer/Subagent. Default Voice subtitle displays *provider* name instead of *voice* name (`:1972`).
- **CRITICAL / MISSING — Search Providers (incl. SearXNG):** All 16 catalog entries exist in JSON, but **0 Swift code** consumes them (no `search_web`, no SearXNG URL/engines/language/Basic Auth, no `SearchPicker`).
- **TTS Providers & Voices:**
  - **CRITICAL:** Cannot delete TTS providers or saved voices; speaker preview plays **wrong voice** (`RoleplaySettingsViews.swift:1010-1017` omits `providerVoiceId`/`modelOverride`/`emotion`/`languageType`); missing PlayHT `userId` & `.playht`/`.groq`/`.openrouter` branches in `IOSSpeechSynthesizer`.
  - **HIGH:** Missing `ProviderVoicesSheet` (ElevenLabs fetch, presets, all-locale system voices — iOS filters English only!); missing provider-specific dropdowns (OpenAI fetch, MiniMax emotion, Qwen languageType, Fish speed, System engine); no `"Custom OpenAI-compatible TTS"`.
  - **MEDIUM:** Stale hardcoded `fallbackTTSPresets` (MiniMax, Qwen, Fish Audio, Cartesia, Groq, OpenRouter, PlayHT mismatch `domchat_catalog.json`!); no drag-reorder; `TtsTextFilter` mode/toggle/edit mismatch; `VoiceEditorSheet` leaks MiniMax/Qwen fields on every provider.
- **CRITICAL / MISSING — Local LLM (LiteRT) & Local STT (sherpa-onnx):** 0% implemented on iOS. *(Bonus Android bug: `SettingLocalLlmPage.kt:958-997` renders duplicate `Top-K` and `Top-P` sliders.)*

---

## Domain 7: Presets, Regex, Lorebooks, Personas, Context Budget, Prompt Injections, RP Styling, Memory, Stats, Imagine, Backup & WebView

- **Presets (`60f3bea` Tavo `.zip` & Dedup):**
  - *Parity OK:* PK magic-byte `.zip`, BOM strip, `__MACOSX`/`._*` filter, 25 MB/500-entry guard, natural sort, upsert dedup, `selectPromptOrder` (`100001 → 100000 → last`).
  - **CRITICAL:** Multi-file import hits `return` after first preset — drops co-selected regex `.json`/`.zip` (`PresetsSettingsView.swift:607-615`); skips `.zip` for preset detection (`:608`); drops `preservedExtraJson`.
  - **CRITICAL:** Samplers lack per-field enable/nil toggles; missing `Top A`, `Max Response Tokens` chips/field, `Max Context Tokens`, `Stop Sequences` editor; Prompt Stack lacks drag-reorder, swipe-delete w/ Undo, `chatHistory` delete guard, Before/After Chat placement, macro chips, `Simple/Clone/Blank` dialog, draft/`isDirty`/Save As, delete confirm, Export tab Share/Duplicate.
  - **HIGH:** Stripped import preview (missing editable name, order match, depth count, warnings); missing regex Export All / single-script export. *(iOS-only: `Squash System Messages` toggle.)*
- **Regex Scripts:**
  - **CRITICAL:** Missing `Min Depth`, `Max Depth`, `Trim Out`, `Substitute Macros in Pattern` editor UI (fields exist in model/codec).
  - **HIGH:** Missing inline regex validation; dual-stage (`markdownOnly && promptOnly`) renders `"Display Only"` instead of `"Both"`; misses legacy placement `0` alias for User Input; misses snippet chips. *(iOS-only: Live Tester w/ hardcoded `Vexa`/`User`.)*
- **Lorebooks / World Info:**
  - **CRITICAL:** Missing `Sticky`, `Cooldown`, `Delay` UI (and `sticky`/`cooldown`/recursion **unimplemented in `LorebookEngine`**!); missing per-entry media attachments, lorebook covers/emojis, drag-reorder, swipe-delete w/ Undo, delete confirm, and SillyTavern/Tavern export formats.
  - **HIGH:** Restrictive `Stepper` caps (depth `0...25` vs `0..999`, scan `1...50` vs `1..500`, order `0...1000` step 10); ST `position`/`role` import gaps; missing priority badge, `AutoSaveIndicator`, blank-prompt Save guard. *(Reverse win: iOS allows `0` Unlimited budget cleanly.)*
- **Personas:** **HIGH:** `"Pick & Crop Avatar"` does not crop; instant delete w/ no confirm or active fallback; search skips `pronouns`; whole-card tap doesn't activate; create always switches active.
- **Context Budget:** **CRITICAL:** Presets mismatch (`16k–256k`, decimal `200_000`, missing `8k` vs Android `8k–200k` binary `204_800`). **HIGH:** Sliders allow `history + memory = 130%` overflowing bar; missing absolute token counts in legend/sliders; static `16pt` bar vs `44.dp` `LivingLiquidBudgetBar`.
- **Prompt Injections & Skills:** **CRITICAL / MISSING:** `PromptInjectionsSettingsView` is a **dead unreachable stub** (Settings routes `.promptInjections` → `PresetsSettingsView`); zero Skills UI.
- **RP Optimizations & Text Styling:** **HIGH:** `"Plain Text"` preset uses `""` (skipped by formatter = broken!) instead of `"plain"`; missing Supported Patterns card, inline preset chip strip, 6 color swatches, human-readable titles/hints. *(iOS-only: prefill/continue/impersonate editors + combined rich-text preview.)*
- **Memory UI (`StatsAndImagineViews.swift:310-418`):** **CRITICAL:** `similarityThreshold` & `ragLimit` are fake `@State` (threshold never passed to search!); mode taxonomy 4 vs 5; missing **11** features (`Recent Chats Reference`, `Memory Search Tool`, `Include Core/Episodic`, `Consolidation Delay`/last run, `Re-embed all`, stats card, Core/Episodic tabs, Edit dialog, search/sort, delete confirm, rich debugger).
- **Stats & Heatmap (`StatsAndImagineViews.swift:9-108`):** **CRITICAL:** Header says **`"12 Months"`** but `StatsEngine` renders **12 weeks (84 days)**! Missing `Input Tokens`, `Output Tokens`, `Cached Tokens` cards (shows combined `Total Tokens` only). Flat 14-col grid lacks weekday labels, month headers, horizontal scroll, tappable month selection, today ring, relative scaling, empty state, `K`/`M`/`B` formatting. *(iOS-only: Streak counter.)*
- **Imagine (`StatsAndImagineViews.swift:112-306`):** **CRITICAL:** Zero ComfyUI execution backend; missing model selector, img2img picker, cancel button, fullscreen preview, Save to Photos, delete confirm, model badge, pull-to-refresh, Generator/Gallery mode toggle.
- **Backup & Restore:** **CRITICAL:** Zero WebDAV/cloud sync; silent `includeSettings` gating bug (`:651-672`); missing per-API-key selection & `Select All`; fake storage sliders; no overwrite confirm/restart flow; missing ChatBox/Cherry import; drops `prefs/`, manifest, all media dirs; omits `gallery/` & timestamp in filename; storage subtitle omits `galleryBytes`/`settingsBytes`.
- **WebView (`WebViewPage.kt`):** **CRITICAL / MISSING:** No standalone browser/HTML viewer (navigation, zoom, refresh, base64 HTML, `"Open in Browser"`, JS Console Logs sheet).

---

## Domain 8: Core Engines, DB, Streaming, Prompt Assembly, Codecs & `60f3bea..main` Drift

- **SQLite (`AppDatabase.swift`):** Drops 19 `Conversation` fields; silent `[]` wipe on decode failure; missing composite index `(is_pinned, updated_at_ms)`; Room v41 has 18 tables vs minimal iOS schema.
- **AI Streaming (`UnifiedAIClient.swift`):**
  - Zero tool-calling (`.toolCall`, `.toolResult`, `.audio` dropped); no OpenAI Responses API; no Gemini `safetySettings: OFF` or `thinkingConfig`; no OpenAI/Claude reasoning params or DeepSeek `reasoning_content` replay; `ThinkTagStreamExtractor` only runs on OpenAI; sends `temperature` to `o1`/`o3`/`o4`/`gpt-5`; ignores `conversation.override*`, `top_k`/`min_p`/`repetition_penalty`, `model.customHeaders`/`customBodies`, `assistant.customHeaders`/`customBodies`; Claude ignores `provider.chatPath` & omits cache tokens from `promptTokens`.
  - No 429 retry backoff, no `402`/`403`/`5xx` failover, ignores in-stream `error` frames, sends `stream_options` unconditionally (breaks Mistral/Zhipu), Google drops `http(s)` images & `groundingMetadata`, wrong OpenRouter headers, `allowsEmptyKey` misses `192.168.*`/`172.16-31.*`/`::1`/`*.local`, `fetchModels` skips `supportedGenerationMethods`, Claude embeddings hits `/embeddings`.
- **Prompt Assembly & Dead Features (`ChatService.swift:724-849`):** `authorNote`/`authorNoteDepth` & `compactedSummary` never injected; non-preset path drops `exampleDialogue`, `persona.description`, `persona.pronouns`; preset path puts memory inside `extraSystemPostamble` (demoted to user under `.semiStrict`); `impersonateUserDraft` sends zero RP context/samplers/failover; auto-prune ignores reasoning & media; lorebook dumps `.atDepth`/`.topOfChat`/`.beforeLatest` into `loreAfter`, ignores `role`/persona lorebooks/per-chat budget/World Info regexes; ignores `cycleGreetingsOnNewChat`, `ttsTextFilters`, `titlePrompt`, TTS autoplay; Gemini raw PCM audio bug.
- **Context Math (`ContextBudgetCalculator.swift`):** Naive `chars / 3.7` (no CJK/emoji/model calibration); `memoryTokens: 0`; misses lorebooks/persona/injections/authorNote/summary/tools; media token estimates differ (`1000/256/400` vs `1024/512/2000/4096`).
- **Memory Engine (`MemoryEngine.swift`):** No episodic LLM consolidation worker; adaptive extraction is English cue-substring matching only (max 2/turn, ignores assistant); no `embedding_cache` or `embeddingModelId`; no threshold filter; generates query embedding over network even when memory is empty/off.
- **Concurrency & Race Bugs:** `updateStreamingMessage` / completion writes don't check `activeConversation.id == targetConvId`; `forkConversation` drops 10+ fields; `createNewConversationOnStart` & `quickAssistantKey` written to `UserDefaults` but never read back; `rulesDigest` omits `promptOnly`/`runOnEdit`/`substituteRegex`/`minDepth`/`maxDepth`.
- **Codecs:** `SillyTavernPresetCodec` drops `stop`/`custom_stopping_strings`, `top_a`, `injection_trigger`, `forbid_overrides`, `preservedExtraJson`, numeric/`*_tools` post-processing, missing built-in markers. `SillyTavernRegexCodec` omits full macro eval in `replaceString`, corrupts escaped `\[^]`, doesn't cache invalid regexes. `ThinkTagStreamExtractor` mixes `lowercased()` offsets onto original string (Unicode bug).
- **Cold-Start Defaults Drift (15+ fields):**

| Field | iOS Default | Android Default |
|---|---|---|
| `providers` | 3 hardcoded | `emptyList()` |
| `hasCompletedOnboarding` | `false` init / `true` decode | `false` |
| `reasoningPreviewEnabled` / `showMessageJumper` / `codeBlockWordWrap` / `showContextStacks` | `true` | `false` |
| `codeBlockAutoCollapse` | `false` | `true` |
| `newChatHeaderStyle` | `.bigIcon` | `GREETING` |
| `streamingFadeOpacity` / `chatBubbleAlpha` | `0.20` / `0.08` | `0.0` / `0.0` |
| `glassBlur` / `chatBubbleBlur` / `barGradientBlur` | `14` / `12` / `14` | `2` / `2` / `5` |
| `barGradientDensity` / `glassDepthScale` / `bubbleDepthScale` | `0.85` / `1.5` / `1.5` | `0.70` / `3.0` / `3.0` |
| `useSystemFont` | `true` | `false` (`GeistSerif`) |
| `rpStyleRules` default `colorHex` | `#90EE90` | `#808080` |
| `smartContextManagement` / `authorNoteDepth` / `spontaneousIntervalMinutes` | `false` / `2` / `60` | `true` / `4` / `240` |
| `messageTemplate` | `""` | `"{{ message }}"` |

- **Git Drift (`60f3bea..main` — 5 commits to port):**
  1. `ee0ef49` — Bump version `1.1.0 (36)` → `1.1.1 (48)` (read from `Bundle.main`).
  2. `294b5f1` — All Chats `Branch` badge: solid `#000000` bg, `0.5dp` `SpecularBorderSubtle`, white text.
  3. `294b5f1` + `d2dcfe1` — Start Chat button haptic timing (`520 + 620ms → Success → 220ms`); remove chat-entrance `Pop` haptics.
  4. `3d2de62` / `b99e5d8` — Live sim CI workflows (already on `ios-native`).
- **Test Coverage Gap:** **106** Android unit test files vs **20** iOS unit tests + 1 smoke screenshot test. Zero iOS tests for `UnifiedAIClient`, `SettingsStore`, `KeychainStore`, `ContextBudgetCalculator`, `IOSSpeechSynthesizer`, `ImageGenerationClient`, real Android backup schemas, or full `Conversation` round-trip.

### Bonus Android Bugs Found During Audit
- `ChatPage.kt:4463-4585` — `ContextMeterAnchor` / `ContextMeterButton` are dead code (never called by `ChatToolbar`).
- `ChatPage.kt:5166` — `CompactionBadge` collapsed label displays `"Compacting…"` even after compaction completes.
- `SettingLocalLlmPage.kt:958-997` — Duplicate `Top-K` and `Top-P` sliders rendered verbatim in `ModelSettingsSheet`.

---

## Phased Parity Roadmap (Batched for Remote CI)

Because every Swift compile/test/screenshot round-trip runs on GitHub Actions `macos-26` (~8–17 min), work should be executed in clean, high-leverage batches:

| Phase | Goal | Key Scope | Verification |
|---|---|---|---|
| **Phase 0: Visual QA Harness** | Stop flying blind in CI | Seed demo conversation (wallpaper, glass bubbles, reasoning, swipes, markdown/code, lorebook, Janitor cards) & expand `DomChatScreenshotTests.swift` from 4 empty screens to 15+ populated screens across OLED / Frosted / Liquid Glass / Light Mode. | Inspect CI screenshots |
| **Phase 1: Stop Data Loss & Broken UI** | Make the app trustworthy | Fix `AppDatabase` 19 dropped fields + decode guard; fix `AuthorsNoteSheet`, `PerChatWallpaperSheet`, `.pickCamera`, `isTemporaryChat`, active-chat `+`, `Generical`/`janitorPortraitCard` clipping, `Toast.dragOffsetX`, `Plain Text` `""→"plain"`, Presets multi-file drop, `exportBackupZip` `includeSettings` bug, TTS delete + voice preview + PlayHT `userId`, `SvgPathParser` (11 icons), `disabledKeyIds`/`keyRotationStrategy`, `ChatModelPickerSheet` filtering, `ContextBudget` 130% overflow, `RemoteModelDiscoverSheet` bugs, `1.1.1` version & `Branch` badge. | Unit tests + CI screenshots |
| **Phase 2: AI Engine & Core RP Parity** | Same answers & roleplay behavior | `UnifiedAIClient` (Gemini `safetySettings: OFF` + `thinkingConfig`, OpenAI `o1/o3/gpt-5` guard + `top_k`/`min_p`/`rep_pen` + Responses API + reasoning replay, Claude `chatPath` + cache tokens + reasoning, 429 backoff, error frames, custom bodies/headers, `ThinkTag` on all 3); `SillyTavernPresetCodec` (`stop`, `top_a`, `preservedExtraJson`, legacy post-processing); `LorebookEngine` (`sticky`/`cooldown`/recursion/`.atDepth`/persona); `ChatService` (`authorNote`, `compactedSummary`, `cycleGreetingsOnNewChat`, `ttsTextFilters`, `titlePrompt`, non-preset prompt blocks); `ContextBudgetCalculator` exact math; Android ↔ iOS backup compatibility. | Comprehensive `DomChatCoreTests` |
| **Phase 3: Design System, Navigation & Light Mode** | Identical look & feel | Wire `DomChatThemePalette` + Light Mode into all primitives; fix 15 wrong `outline` hexes + AMOLED rule; restore `interactivePopGestureRecognizer` + status bar safe-area bleed; wire the 15 dead `DisplaySetting` controls; build `DomChatDestructiveConfirmDialog`; add `DomChatMotion` + Reduce Motion + 7 missing haptics; bundle 6 app + 3 mono fonts; upgrade `DomChatSlider` & `DomChatAvatarView`; add `SplashRevealOverlay` & `Info.plist` keys. | Light/Dark/Glass/OLED CI screenshots |
| **Phase 4: Chat, Drawer, Modals & Rich Text** | Identical daily chatting UX | Block GFM Markdown + syntax-highlighted code blocks + tables + `<think>` + inline images + LaTeX + Mermaid; sanitize & cap `HtmlCardWebView`; fix Chat empty-stage starter chips, bubble swipe pagination, swipe-delete, inline Edit, freeform Copy, `ChatMessageActionsSheet` WebView/red Delete, Context Popover v1.1 full details, Export sheet (PNG/toggles), multi-image zoom/save, `SideDrawerView` portraits/message search/delete confirm/drag gesture, composer STT/scroll-to-bottom/fullscreen editor/Orbital Stop ring, `ActivityPill`/`Timeline`, `ChatMessageTranslation`, `SearchPicker`. | Populated chat CI screenshots + Revyl live test |
| **Phase 5: Hubs, Settings & Advanced Subsystems** | Identical power-user tools | Full `JanitorCharacterInspectorSheet` + `/api/creators` + `/api/following` + Tag filter + Local Hub groups/sort/undo + interactive image cropper + character wallpaper + PNG/Bundle export; Settings search/warning/pluralization + iPad two-pane + `TabbedPreviewDeck` + Tint pickers + `AllChats` badges/batch/jsonl + `Storage & Cache` + `Memory` UI + `Stats` real 12-month heatmap & 5 cards + `Imagine` ComfyUI/img2img/preview + `Backup` WebDAV/per-key + `WebViewPage` + real `About` check + `ModelReasoningConfigEditor` + live Balance/Capability probes + `ProviderVoicesSheet` + 13-step `Onboarding` + `Skills` + `Tool Calling` loop. | Full screenshot + live simulator QA |

---

*Note: Local LLM (`LiteRT`), Local STT (`sherpa-onnx`), `Workspaces`/`Terminal`, and `SettingAndroidIntegration`/`WaveOriginPicker` are either Android-OS-specific or heavy native-runtime subsystems that should be explicitly scoped (deferred vs Swift/Metal equivalents).*
