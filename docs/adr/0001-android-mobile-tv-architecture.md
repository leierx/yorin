# ADR 0001: Unified Android Mobile & Android TV Architecture (Single APK)

- **Status:** Accepted; Wave 1 implemented
- **Date:** 2026-12-17
- **Scope:** `apps/android` (Yorin Android + Android TV)

## 1. Context & Diagnosis

Yorin ships one APK for handheld devices and Android TV. Touch and D-pad users need different browsing layouts, navigation and media controls, but should share business logic and utility screens.

Before the split, screens and ViewModels detected TV independently. Mobile and TV themes competed over surfaces, typography and focus indications. Touch-only overlays, clipped focus rings and unwanted keyboard activation were recurring symptoms. The `TvPhoneScreen` and `TvPhonePage` wrappers also spread responsibility for TV focus restoration across navigation call sites.

## 2. Decision

Use two independent UI shells in one APK. Select the shell at entry, share typed routes and device capabilities, and let one design system adapt common controls to touch or D-pad input. Keep shared feature logic independent of either shell.

### Implementation Status (Wave 1 vs. Future Waves)

**Wave 1 — implemented on `feat/tv-manga`:** Separate launcher activities and shell modules, capability-based bootstrap, shared navigation contracts, `YorinTheme` and adaptive controls, TV utility hosting, architecture checks, and screenshot and focus tests. The split isolates the shells; it does **not** finish extracting features or replacing Voyager. Existing ViewModels and shared utility screens still live in `:feature-runtime`.

**Future waves — not yet executed:**

| Wave | Planned change |
|---|---|
| 2 | Create `:feature-vm` and extract pure ViewModels, state and actions into it for unidirectional data flow. Move shared utility and CRUD screens incrementally into `:feature-shared-ui`. |
| 3 | Replace the internal `LocalIsTv` bridge with direct `LocalInputProfile` or `LocalDeviceCapabilities` reads. Replace the nested TV utility `Navigator` with a flat route stack backed by `:navigation`. |
| 4 | Decompose remaining `:feature-runtime` services and retire remaining Voyager coupling. |

### 2.1 Gradle Module Graph (Wave 1)

Selected direct dependencies from `apps/android` (not the full build graph):

```text
:app               -> :shell-mobile, :shell-tv, :feature-runtime, :feature-shared-ui
:shell-mobile      -> :feature-runtime, :feature-shared-ui, :design-system, :navigation, :core-capabilities
:shell-tv          -> :feature-runtime, :feature-shared-ui, :design-system, :navigation, :core-capabilities
:feature-runtime   -> :feature-shared-ui, :design-system, :navigation, :core-capabilities
:feature-shared-ui -> :design-system, :navigation, :core-capabilities
:design-system     -> :core-capabilities
```

Neither shell depends on the other. `:feature-runtime` depends on shared UI infrastructure, not vice versa. Wave 1 keeps ViewModels in `:feature-runtime` and does not create `:feature-vm`. `:test:arch` inspects sources and build scripts separately from the APK.

### 2.2 Module Responsibilities

| Module | Wave 1 responsibility |
|---|---|
| `:app` | APK assembly, Metro `AppGraph`, launcher activities, `DeepLinkRouterActivity`, `AndroidDeviceCapabilitiesFactory`, route factories and HUD renderer bindings. |
| `:core-capabilities` | Kotlin/JVM `InputProfile` (`TOUCH` or `DPAD`), `DeviceCapabilities` and capability defaults. |
| `:navigation` | Kotlin/JVM `Route`, `RouteRegistry` and `AppNavigator` contracts. No Compose or Voyager dependency; the shells still use Voyager to implement navigation. |
| `:design-system` | `YorinTheme`, shared focus tokens, adaptive `Yorin*` components and legacy `tachiyomi.presentation.core` components. |
| `:feature-runtime` | Shared services, engines, ViewModels, utility screens, media activities and HUD contracts. This is still a mixed UI and runtime module. |
| `:feature-shared-ui` | `LocalAppNavigator` and `sourceGridColumns`. Screen extraction starts in Wave 2. |
| `:shell-mobile` | `MobileNavigationRoot`, `MobileRouteRegistry`, handheld home, tabs and detail screens, `TouchPlayerControls` and `TouchReaderOverlay`. |
| `:shell-tv` | `TvNavigationRoot`, `TvRouteRegistry`, TV rail and browsing screens, utility host, `DpadPlayerControls` and `DpadReaderOverlay`. |
| `:test:arch` | Source and dependency checks described in §5.1. |

#### Entry points and device capabilities

`MainActivity` handles `LAUNCHER`; `TvMainActivity` handles `LEANBACK_LAUNCHER` in landscape. `DeepLinkRouterActivity` forwards incoming intents addressed to it to the appropriate activity. It and `AndroidDeviceCapabilitiesFactory` are the only app callers of `Context.isTelevision()`, defined in `:design-system`. The factory also probes browser and file picker availability on TV.

`YorinTheme` supplies both Material 3 themes from shared colors and typography. It provides `LocalDeviceCapabilities` and `LocalInputProfile`, and installs the D-pad focus indication for TV. Legacy design-system components still read `LocalIsTv`: the theme sets it from `capabilities.isDpad`, the same value exposed by `LocalDeviceCapabilities.current.isDpad`. This is a compatibility bridge, not a second device check.

#### Navigation and utility screens

`AppRouteRegistries.kt` maps routes to Voyager screens for both shells. For example, both use the same `SettingsScreen` and `SourcesScreen` from `:feature-runtime`. `TvRouteRegistry` wraps routes marked `Route.isUtilityRoute` in `TvUtilityHostScreen`. `TvRootScreen` embeds Sources and Settings directly via `TvEmbeddedUtilityHost` with the side-rail offset enabled. Standalone utility routes do not reserve rail space.

Both paths use the same nested Voyager `Navigator` in `TvUtilityHostScreen.kt`. Pushed sub-screens stay inside the host, retaining per-screen focus memory, `yorinFreshPress` key handling and the applicable rail padding. This replaces `TvPhoneScreen` and `TvPhonePage`, not Voyager itself. Flat utility navigation is planned for Wave 3.

#### Media flows

`PlayerActivity`, `ReaderActivity` and `NovelReaderActivity` live in `:feature-runtime`, not `:app`. The player and reader share `PlayerHudAction` and `ReaderHudAction` contracts with their respective shell controls. `AppBindings` in `:app` selects touch or D-pad HUD renderers using `DeviceCapabilities.supportsTouchGestures`, so the runtime need not import either shell.

## 3. Rejected Alternatives

| Alternative | Why rejected |
|---|---|
| Separate APKs | Duplicate distribution, signing and update pipelines. |
| Scale the handheld UI for TV | Does not solve viewing distance, remote navigation or spatial focus. |
| Duplicate settings and utility screens | Requires every feature and fix to be implemented twice. |
| Keep inline TV detection across features | Distributes input, focus and overlay policy across unrelated screens. |

## 4. How to Add a Feature in Wave 1

- **Shared utility:** Reuse one screen for both shells. Keep existing runtime-dependent screens in `:feature-runtime` until their dependencies can move. Use adaptive controls such as `YorinRow`, `YorinTextField`, `YorinSelect` and `YorinSheet`. Check specific capabilities such as `hasFilePicker` rather than detecting TV.
- **Player or reader control:** Extend the relevant runtime HUD contract and implement the interaction in the corresponding shell renderers. Adding an action alone does not render it.
- **Distinct handheld and TV experience:** Share state and actions, but implement each layout in its shell. For a new typed destination, define the route and its utility classification in `:navigation`, then wire the shared or shell-specific screens in `AppRouteRegistries.kt`. Check both registries and D-pad focus on entry and return.

## 5. Non-Negotiable Invariants & Visual Quality Bar

### 5.1 Automated Guardrails (Wave 1, `:test:arch`)

`ArchitectureInvariantsTest` uses Konsist to inspect Kotlin files under `src/main` and checks selected Gradle scripts. These are the checks performed by `:test:arch:test`, not guarantees about every build or every possible dependency:

1. **TV detection:** No `LocalIsTv` or `isTelevision` references outside `:design-system` and designated `:app` bootstrap files. No feature, shell or app code currently reads `LocalIsTv`. The test exempts bootstrap files for both names; only `isTelevision()` is needed there.
2. **Material 3 overlays and inputs:** No direct `androidx.compose.material3` imports of `AlertDialog`, `ModalBottomSheet`, `ExposedDropdownMenuBox`, `DropdownMenu`, `TextField`, `OutlinedTextField` or `Slider` outside `:design-system`.
3. **Shell isolation:** Checks prohibit cross-shell imports and dependencies, TV imports in mobile, and shell or TV imports in runtime and shared UI. Shared UI must not import `InputProfile` or `LocalInputProfile`. The app binds the shells without importing `androidx.tv` directly.
4. **ViewModel imports:** Files declaring a class named `*ViewModel` or directly extending `ViewModel` must not import `androidx.compose.ui`, `android.view`, `LocalIsTv` or `isTelevision`. This applies to existing runtime ViewModels; it is not a blanket check of standalone state and action classes.
5. **Removed shims:** No `TvPhoneScreen` or `TvPhonePage` references in production Kotlin.

### 5.2 Visual Quality Bar

`YorinPrimitivesScreenshotTest` in `:design-system` uses Roborazzi for touch and D-pad snapshots of representative controls in idle, focused, pressed and disabled states. Dialog, sheet and select snapshots use a populated Settings layout. `YorinFocusBehaviorTest` uses Compose tests for slider stepping and escape, tab selection, disabled controls, panel focus containment and navigation between panes. These are representative scenarios, not exhaustive coverage of every primitive or screen.

Before sign-off, check opaque overlay surfaces and scrims, unclipped focus rings and scale animations, consistent sibling focus treatment, visible disabled states and keyboard behavior on D-pad entry. Use `YorinFocusTokens` for TV safe margins (`48.dp` horizontal, `27.dp` vertical) and focus styling.
