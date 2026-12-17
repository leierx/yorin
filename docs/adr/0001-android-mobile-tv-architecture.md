# ADR 0001: Unified Android Mobile & Android TV Architecture (Single APK)

- **Status:** Accepted
- **Date:** 2026-12-17
- **Scope:** `apps/android` (Yorin Android + Android TV)

---

## 1. Context & Diagnosis

Yorin ships a single universal Android APK supporting both handheld (phone/tablet, touch-first) and 10-foot Android TV (D-pad / remote / gamepad) experiences. While `mihon/feature/tv/` already delivers dedicated Compose for TV screens (`androidx.tv:tv-material:1.1.0`, 19 files, 8,382 LOC) sharing existing ViewModels, static audit of `apps/android` (branch `feat/tv-manga`) exposes severe architectural drift:

| Metric (Baseline Audit) | Count | Impact |
|---|---:|---|
| Files referencing `LocalIsTv` / `isTelevision()` | **113** (304 occurrences: 246 `LocalIsTv`, 58 `isTelevision`) | Form-factor branching leaks into feature screens, preferences, ViewModels, readers, player, and utilities |
| Banned raw M3 overlays/inputs outside `:presentation-core` | **61 imports in 55 files** (31 `OutlinedTextField`, 20 `DropdownMenu`, 6 `Slider`, 4 `ModalBottomSheet`) | Call sites open touch-only sheets/menus/keyboards on TV or carry ad-hoc TV patches |
| `TvPhoneScreen` / `TvPhonePage` compatibility wrappers | **5** `TvPhoneScreen` + **2** `TvPhonePage` | Nested Voyager navigators + focus hacks bolted around phone screens instead of shell-level route hosting |
| Voyager-coupled files in `:app` | **187** (122 `: Screen()`, 14 `SearchableSettings`, 7 `Tab`) | Navigation contracts live inside `:app` UI classes; inline `if (isTv)` switches sit inside `MangaScreen`, `MediaDetailScreen`, `MainActivity`, etc. |
| Direct `androidx.compose.material3.MaterialTheme` vs `androidx.tv.material3.MaterialTheme` | **326** M3 vs **16** TV M3 | Two Material theme worlds fight over `LocalIndication`, surface colors, typography, and focus visuals |
| Automated arch / Compose UI / screenshot tests | **0** | Visual regressions (see-through overlays, clipped focus rings, mismatched sibling focus, IME popups on TV dialogs) recur silently |

### Root Cause of Recurring TV Visual Defects
Recurring TV regressions—overlays rendered without an opaque surface or scrim, clipped focus rings inside rounded controls, mismatched focus shapes between sibling controls, accidental IME popups when a sheet opens, and janky focus scaling—are structural symptoms of two root defects:
1. **Two competing Material worlds:** `TachiyomiTheme` (`MaterialExpressiveTheme`) and `TvTheme` (`androidx.tv.material3.MaterialTheme`) both own surfaces, typography, and indications, forcing ad-hoc `LocalIndication` re-providing (`TvLocals`, `GlassPanel`, `TvFocusedRowColors`, `PlayerActivity`).
2. **Distributed form-factor branching:** Individual screens branch on `LocalIsTv.current` instead of consuming adaptive design-system primitives and typed `DeviceCapabilities`.

---

## 2. Decision

Adopt a **single-APK, dual-shell, unified design-system architecture** combining three proven production patterns:
- **VLC for Android:** 1 universal APK with strict Gradle module separation between mobile and TV UI shells.
- **ProtonVPN:** Separate `MainActivity` (`LAUNCHER`) and `TvMainActivity` (`LEANBACK_LAUNCHER`, `landscape`, TV lifecycle/gamepad/WatchNext), fronted by `DeepLinkRouterActivity`.
- **Mullvad VPN:** Unified adaptive `:design-system`, pure ViewModels, and CI-enforced architecture tests (`:test:arch`).

### 2.1 Target Gradle Module Graph

```text
                    ┌─────────────────────────┐
                    │          :app           │  Thin 1-APK assembly & DI root:
                    │ MainActivity (Mobile)   │  App, AppGraph, AndroidManifest,
                    │ TvMainActivity (TV)     │  DeepLinkRouterActivity, PlayerActivity,
                    │ DeepLinkRouterActivity  │  ReaderActivity, NovelReaderActivity
                    └─────┬──────┬──────┬─────┘
                          │      │      │
          ┌───────────────┘      │      └───────────────┐
          ▼                      ▼                      ▼
  ┌───────────────┐    ┌───────────────────┐    ┌───────────────┐
  │ :shell-mobile │    │:feature-shared-ui │    │   :shell-tv   │
  │ (NO tv-mat,   │───▶│ (Utility/Settings │◀───│ (tv-material, │
  │  NO :shell-tv)│    │  Sources/Account) │    │  NO :shell-m) │
  └───────┬───────┘    └─────────┬─────────┘    └───────┬───────┘
          │                      │                      │
          └──────────────────────┼──────────────────────┘
                                 │
          ┌──────────────────────┼──────────────────────┐
          ▼                      ▼                      ▼
  ┌───────────────┐    ┌───────────────────┐    ┌───────────────┐
  │:design-system │    │    :feature-vm    │    │  :navigation  │
  │(ONLY UI aware │    │ (Pure ViewModels, │    │ (Pure Route + │
  │of InputProfile│    │  UiState, Action, │    │ RouteRegistry)│
  │M3 + tv-mat)   │    │  HudAction, DSL)  │    └───────────────┘
  └───────┬───────┘    └─────────┬─────────┘
          │                      ▼
          │            ┌───────────────────┐
          │            │ :feature-runtime  │  Non-UI services/engines/repos
          │            │ (ExoEngine, Sync, │  extracted from :app monolith
          │            │  Managers, Prefs) │
          │            └─────────┬─────────┘
          ▼                      ▼
  ┌────────────────────────────────────────┐    ┌───────────────┐
  │           :core-capabilities           │    │  :test:arch   │
  │   DeviceCapabilities + InputProfile    │    │  Konsist CI   │
  └────────────────────────────────────────┘    └───────────────┘
```

#### Code-Grounded Adaptations
1. **`:feature-runtime` beneath `:feature-vm`:** Static inspection shows ~809 non-UI files currently live in `:app` (services, managers, repositories, `ExoEngine`, `SourceManager`, `DownloadManager`, `MediaSourceManager`, etc.) that `mihon/feature/tv` and ViewModels depend on. Placing non-UI runtime services/engines into `:feature-runtime` (and exposing an `AppBuildConfig` interface in `:core:common` bound by `:app`) breaks `:app` circularity while keeping `:feature-vm` 100% pure (zero Compose UI or `android.view` imports).
2. **Complete elimination of `LocalIsTv`:** Inside `:design-system`, components adapt solely on `LocalInputProfile.current` (`InputProfile.TOUCH` vs `InputProfile.DPAD`) and `LocalDeviceCapabilities.current`. Feature code reads `DeviceCapabilities` (never `InputProfile`, never `LocalIsTv`, never `isTelevision()`). `Context.isTelevision()` is confined strictly to `:app` bootstrap (`DeviceCapabilitiesFactory` and `DeepLinkRouterActivity`).
3. **Activity-based media flows (`PlayerActivity`, `ReaderActivity`, `NovelReaderActivity`):** Engines and ViewModels stay shared in `:feature-runtime` / `:feature-vm`. Touch chrome (`TouchPlayerControls`, `TouchReaderOverlay`) lives in `:shell-mobile`; D-pad chrome (`DpadPlayerControls`, `DpadReaderOverlay`) lives in `:shell-tv`. The thin Activities in `:app` select the shell HUD renderer via `DeviceCapabilities.inputProfile` and bind shared `PlayerHudAction` / `ReaderHudAction` contracts.
4. **Metro DI preservation:** The single `@DependencyGraph AppGraph` stays in `:app`. New modules contribute bindings via `@ContributesBinding` / `@ContributesIntoMap` / narrowed graph projections (matching existing `PresentationWidgetGraph` / `TransferGraph` / `SetupGraph` patterns).

### 2.2 Module Responsibilities

- **`:core-capabilities`** *(pure Kotlin/JVM)*:
  - `enum class InputProfile { TOUCH, DPAD }`
  - `data class DeviceCapabilities(val inputProfile: InputProfile, val hasBrowser: Boolean, val hasFilePicker: Boolean, val supportsPipOnLeave: Boolean, val supportsBackgroundPlay: Boolean, val supportsOrientationLock: Boolean, val supportsNotifications: Boolean, val supportsTouchGestures: Boolean, val alwaysDark: Boolean)`
- **`:navigation`** *(pure Kotlin/JVM, zero Compose/Voyager)*:
  - `sealed interface Route` hierarchy (`Home`, `MangaDetail`, `MediaDetail`, `Search`, `GlobalSearch`, `Sources`, `Settings`, `CatalogInfo`, `DownloadQueue`, `History`, `BingeQueue`, `LibrarySections`, `Account`, `MigrationConfig`, `Categories`, `NovelDetail`, `WebView`, `Reader`, `Player`, etc.)
  - `interface RouteRegistry<S>` and `interface AppNavigator` contracts.
- **`:design-system`** *(evolves `:presentation-core`; Android + Compose + M3 + `tv-material`)*:
  - **Only UI module aware of `InputProfile`.**
  - Single unified token system: `YorinTheme`, `YorinColors`, `YorinTypography`, `YorinFocusTokens` feeding both `androidx.compose.material3` and `androidx.tv.material3` from one token source so **focus = white (`#F2F2F5` / 3dp ring + dark hairline)** and **selected = accent** everywhere by construction, with zero `LocalIndication` clobbering.
  - Complete adaptive primitive set:
    - `YorinScaffold` (overscan-safe margins, TV rail offset, non-tinting top bar on DPAD)
    - `YorinTwoPane` (single/two-pane layout, DPAD pane handoff, Back returns to list pane)
    - `YorinDialog` (opaque centered M3 dialog on TOUCH; full-height right panel `#17171D`@0.97 + gradient scrim + focus trap + `tvFreshPress` on DPAD)
    - `YorinSheet` (opaque modal sheet on TOUCH; right side panel + scrim + focus trap + `tvFreshPress` on DPAD)
    - `YorinDropdownMenu` & `YorinSelect` (menu on TOUCH; side-panel choice picker on DPAD)
    - `YorinRow` (touch list item; DPAD focused near-white fill + dark text + focus memory key)
    - `YorinButton`, `YorinIconButton`, `YorinChip` (unified `YorinFocusTokens`, unclipped focus rings, clear disabled treatment)
    - `YorinTextField`, `YorinSearchField` (`showKeyboardOnFocus = inputProfile == TOUCH`, no accidental IME popup on DPAD window open)
    - `YorinSlider` (DPAD Up/Down focus escape, Left/Right stepping)
    - `YorinTabs` (`selectOnFocus` on DPAD, focused = white, selected = accent, swipe disabled on DPAD)
    - `YorinFocusScope`, `YorinScreenContainer` (automatic initial focus, focus memory, `tvFreshPress`, overscan margins)
    - `YorinQrLinkFallback` (QR link dialog when `!capabilities.hasBrowser`)
- **`:feature-vm`**:
  - Pure UDF/MVI ViewModels (`StateFlow<UiState>`, `onAction(Action)`) and data-driven contracts (`DiscoverSection`, `TitleAction`, `PlayerHudAction`, `PlayerPanelState`, `ReaderHudAction`, `FilterSchema`, `Preference` DSL).
  - Zero `androidx.compose.ui.*`, zero `android.view.*`, zero `LocalIsTv` / `isTelevision()`.
- **`:feature-shared-ui`**:
  - All utility/CRUD/form/list screens: Settings, Sources, Repos, Extensions, Trackers, Media Servers, Backups, Storage, Categories, Account, Migration, Updates, Cleanup, Info, Novels utility UI.
  - Built 100% from `:design-system` + `Preference` DSL + `DeviceCapabilities` + `:navigation`.
  - **Zero** `LocalIsTv`, `isTelevision()`, `InputProfile`, or banned raw M3 imports.
- **`:shell-mobile`**:
  - Mobile `NavigationRoot` + `MobileRouteRegistry`, bottom navigation, phone Home/Library/Browse/Search/VideoTitle/MangaTitle, `TouchPlayerControls`, `TouchReaderOverlay`.
  - Cannot depend on `:shell-tv` or `androidx.tv.*`.
- **`:shell-tv`**:
  - `TvNavigationRoot` + `TvRouteRegistry` (auto-wraps shared utility routes in TV focus-memory + side-menu-offset container, deleting `TvPhoneScreen`/`TvPhonePage`), `TvShell` rail, 10-foot Home/Anime/Movies/Manga/Library/Search/VideoTitle/MangaTitle/Browse/History/Queue, `DpadPlayerControls`, `DpadReaderOverlay`, `TvWatchNext`, gamepad/remote keymaps.
  - Cannot depend on `:shell-mobile`.
- **`:app`**:
  - Thin 1-APK assembly & Metro DI root: `MainActivity` (`LAUNCHER`), `TvMainActivity` (`LEANBACK_LAUNCHER`, `landscape`, TV banner/gamepad/WatchNext), `DeepLinkRouterActivity` (single `isTelevision()` router for intents, shortcuts, search, backups, Watch Next), `DeviceCapabilitiesFactory`, and media Activities mounting shell HUDs.

---

## 3. Rejected Alternatives

| Alternative | Why Rejected |
|---|---|
| **Two separate APKs (Mobile + TV)** | Doubles build/release/update pipelines, fragments signing & sideloading, and prevents universal distribution (Shield / Google TV / Android boxes). VLC proves 1 APK + strict module isolation delivers zero cross-leakage without release overhead. |
| **Tailscale-style letterboxing / scaling phone UI on TV** | Produces second-class 10-foot browsing, tiny typography, broken spatial focus, and poor hero/backdrop media discovery. TV is a first-class experience. |
| **ProtonVPN-style duplicated Settings & utility screens** | Duplicates hundreds of settings/source/account screens across mobile and TV, guaranteeing permanent feature drift. Sharing utility screens via `:design-system` + `:feature-shared-ui` gives automatic parity. |
| **CloudStream-style monolith with inline `isTv` checks** | This is the exact failure mode we are escaping (113 files, 304 refs, recurring overlay/focus regressions, impossible to enforce in CI). |

---

## 4. Canonical "How to Add a Feature" Playbook

### Step 1: Decision Tree

```text
Adding a new feature to Yorin Android?
│
├─► Is it a utility, CRUD, form, list, picker, or settings screen?
│     (e.g. new tracker, media server config, backup option, source repo, preference)
│     └──► PATH A: Shared Utility Screen (:feature-vm + :feature-shared-ui)
│          Automatically works natively on BOTH Mobile and Android TV with zero TV-specific code.
│
├─► Does it add a section, filter, title action, or player/reader HUD control
│   to an existing hero screen?
│     (e.g. new Discover shelf, title quick-action, player panel toggle, reader action)
│     └──► PATH B: Data-Driven Hero Extension (:feature-vm contract)
│          Emit a DiscoverSection / TitleAction / PlayerHudAction / ReaderHudAction from VM.
│          Both :shell-mobile and :shell-tv render it automatically in their native idiom.
│
└─► Does it introduce a genuinely new primary 10-foot vs handheld hero experience?
      (e.g. new top-level media format hub or full-screen interactive canvas)
      └──► PATH C: Dual-Shell Hero Screen (:feature-vm + :navigation + :shell-mobile + :shell-tv)
           Share 100% of state/business logic in :feature-vm; add one Route in :navigation;
           register mobile UI in MobileRouteRegistry and 10-foot UI in TvRouteRegistry.
```

### Step 2: Concrete Code Templates

#### Path A — Shared Utility Screen (Auto-covers Mobile + TV)
```kotlin
// 1. :navigation — add pure route
sealed interface Route {
    data class ServerConfig(val serverId: Long?) : Route
}

// 2. :feature-vm — pure ViewModel (ZERO Compose / android.view imports)
@Inject
@ContributesIntoMap(AppScope::class, binding = binding<ViewModel>())
@ViewModelKey(ServerConfigViewModel::class)
class ServerConfigViewModel(
    private val capabilities: DeviceCapabilities,
    private val repo: ServerRepository,
) : ViewModel() {
    val state: StateFlow<ServerConfigUiState> = ...
    fun onAction(action: ServerConfigAction) { ... }
}

// 3. :feature-shared-ui — built ONLY from :design-system + DeviceCapabilities + :navigation
@Composable
fun ServerConfigScreen(
    state: ServerConfigUiState,
    capabilities: DeviceCapabilities,
    navigator: AppNavigator,
    onAction: (ServerConfigAction) -> Unit,
) {
    YorinScreenContainer(title = stringResource(MR.strings.server_config)) {
        YorinTextField(
            value = state.host,
            onValueChange = { onAction(ServerConfigAction.SetHost(it)) },
            label = stringResource(MR.strings.host),
        )
        YorinRow(
            focusKey = "save",
            title = stringResource(MR.strings.action_save),
            onClick = { onAction(ServerConfigAction.Save) },
        )
        if (capabilities.hasFilePicker) {
            YorinRow(
                focusKey = "import_cert",
                title = stringResource(MR.strings.import_cert),
                onClick = { onAction(ServerConfigAction.PickCertificate) },
            )
        }
    }
}
// MobileRouteRegistry renders it directly; TvRouteRegistry auto-wraps it in the TV rail/focus container.
```

#### Path B — Data-Driven Hero Extension
```kotlin
// :feature-vm — add a declarative action or section; both shells already render lists of these.
sealed interface TitleAction {
    val id: String
    val labelRes: StringResource
    val enabled: Boolean
    data class Play(val episodeId: Long, override val enabled: Boolean = true) : TitleAction { ... }
    data class ToggleLibrary(val inLibrary: Boolean, override val enabled: Boolean = true) : TitleAction { ... }
}
```

#### Path C — New Dual-Shell Hero Screen
1. Define `Route.NewHub` in `:navigation`.
2. Implement pure `NewHubViewModel` (`StateFlow<NewHubUiState>`, `onAction`) in `:feature-vm`.
3. Implement handheld UI in `:shell-mobile` and register `Route.NewHub` in `MobileRouteRegistry`.
4. Implement 10-foot UI (using `YorinTheme` + `YorinFocusTokens` + `androidx.tv.material3`) in `:shell-tv` and register `Route.NewHub` in `TvRouteRegistry`.

---

## 5. Non-Negotiable Invariants & Visual Quality Bar

### 5.1 Automated CI Guardrails (`:test:arch`)
Enforced on every build via Konsist in `:test:arch` (staged allowlists permitted only during Waves 1–3; **0 allowlist entries** by end of Wave 4):
1. **Zero form-factor leaks:** No `LocalIsTv` or `isTelevision()` anywhere outside `:design-system` and `:app` bootstrap (`DeepLinkRouterActivity`, `DeviceCapabilitiesFactory`).
2. **Zero raw M3 overlays/inputs:** No `androidx.compose.material3.{AlertDialog, ModalBottomSheet, ExposedDropdownMenuBox, DropdownMenu, TextField, OutlinedTextField, Slider}` outside `:design-system`.
3. **Strict shell isolation:** `:shell-mobile` never imports `:shell-tv` or `androidx.tv.*`; `:shell-tv` never imports `:shell-mobile`.
4. **Pure ViewModels:** No `androidx.compose.ui.*`, `android.view.*`, or `LocalIsTv` in ViewModel / UiState / Action classes.
5. **Zero compatibility shims:** Zero `TvPhoneScreen` or `TvPhonePage` wrappers anywhere.

### 5.2 Visual Quality Bar
- **Screenshot matrix in `:design-system`:** Every adaptive `Yorin*` primitive has Roborazzi + Compose UI test coverage across `InputProfile.TOUCH` and `InputProfile.DPAD` and interaction states (`idle`, `focused`, `pressed`, `disabled`).
- **Real busy backdrops for overlays:** `YorinDialog`, `YorinSheet`, and `YorinDropdownMenu` screenshots render over a populated two-pane Settings screen—never a blank canvas—so missing opaque surfaces or scrims fail immediately.
- **Visual defect checklist (mandatory before sign-off):**
  1. Overlays are opaque, have a scrim, and are centered/anchored on their own surface.
  2. Nothing focusable has a clipped focus ring or clipped scale growth.
  3. Sibling controls share identical shape and focus treatment from `YorinFocusTokens` (never per-call-site `indication = null` hacks).
  4. Disabled controls visibly read as disabled.
  5. All TV content respects `48.dp` horizontal / `27.dp` vertical overscan-safe margins.
  6. Focus animations have unclipped ancestor bounds and do not force per-frame recomposition.
