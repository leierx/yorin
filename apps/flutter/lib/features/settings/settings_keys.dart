/// Settings keys of the pages in this folder that `SettingKeys` does not have, under the names iOS uses
/// (`ShellPreferences`, `HapticsSettings`, `DuplicateManga`, `LibraryInsightsSettings`, `TitleAliases`,
/// `DetailsExtras`, `BrowseStyleStore`, `Onboarding`, `WhatsNew`, `AppUpdater`). All are per device, as they are
/// plain `UserDefaults` on iOS and not in `SyncedSettings`.
library;

import '../../data/settings/setting_keys.dart';
import '../../data/settings/setting_value.dart';

abstract final class AppSettingKeys {
  // General.
  /// The tab bar's optional Search tab (`ShellKeys.showSearchTab`).
  static const showSearchTab = BoolKey('show_search_tab', SettingKind.bool, true, synced: false);
  static const haptics = BoolKey('haptics_enabled', SettingKind.bool, true, synced: false);

  // Library.
  static const warnDuplicatesOnAdd = BoolKey('library_duplicate_warning', SettingKind.bool, true, synced: false);
  static const englishTitles = BoolKey('titles.english', SettingKind.bool, false, synced: false);
  static const moreLikeThis = BoolKey('details.showMoreLikeThis', SettingKind.bool, true, synced: false);
  static const personalRows = BoolKey('details.showPersonalRows', SettingKind.bool, false, synced: false);

  /// The "1h 5m read · …" line under a series page's header (`SeriesStatsRow`). Off by default, so the page matches
  /// the iPhone app's; Yorin's own setting.
  static const seriesStatsRow = BoolKey('details.showSeriesStats', SettingKind.bool, false, synced: false);

  /// Library sections as `LibrarySectionsStore` keeps them: the order and the enabled ones, each comma separated.
  /// An enabled list that was never set means the defaults.
  static const librarySectionsOrder = StringKey('library_sections_order', SettingKind.string, '', synced: false);
  static const librarySectionsEnabled = StringKey('library_sections_enabled', SettingKind.string, '', synced: false);
  static const upNextDays = IntKey('library_up_next_days', SettingKind.int, 14, synced: false);

  /// Run a library update when the interval says so, on the next launch or resume (`LibraryUpdater` background).
  static const sourceHealthChecks = BoolKey('source_health_checks', SettingKind.bool, true, synced: false);

  // Browse.
  /// `traditional` or `modern` (`BrowseStyleStore.Keys.style`).
  static const browseStyle = StringKey('pref_browse_style', SettingKind.string, 'traditional', synced: false);

  /// Settings › Sources' "Run extensions on this iPhone" (beta) switch (`LocalExtensionsHub.Keys.enabled`). The
  /// iPhone build has no extension runtime yet, so the switch cannot be turned on there, but a stored on shows.
  static const localExtensionsEnabled = BoolKey('manga.localExtensions.enabled', SettingKind.bool, false, synced: false);

  // Reader.
  /// The Reader page's own switch for the long tap (`ReaderCapture.longTapKey`).
  static const readerLongTap = BoolKey('reader_long_tap', SettingKind.bool, true);

  // Appearance.
  /// The home screen icon picked in Appearance (`AppIconOption.rawValue`); the platform holds the truth, this is
  /// what the picker shows until it answers.
  static const appIcon = StringKey('app_icon', SettingKind.string, 'Yorin', synced: false);

  /// The tab bar's look (`TabBarStyle.name`): `native` (the system bar) or `floating` (an experimental dock drawn by
  /// Flutter). Yorin's own setting, not in the iPhone app.
  static const tabBarStyle = StringKey('tab_bar_style', SettingKind.string, 'native', synced: false);

  /// Frosted blur behind bars, menus and sheets, off by default (Android; iOS is always on). Yorin's own setting.
  /// With Glass effects off: 'solid' (opaque fill) or 'transparent' (the tint, no blur).
  static const glassOffStyle = StringKey('glass_off_style', SettingKind.string, 'solid', synced: false);
  /// Settings > Advanced > Debugging: the FPS overlay, and Flutter's raster/UI graphs.
  static const showFps = BoolKey('debug_show_fps', SettingKind.bool, false, synced: false);
  static const showPerfGraphs = BoolKey('debug_show_perf_graphs', SettingKind.bool, false, synced: false);
  static const glassEffects = BoolKey('glass_effects', SettingKind.bool, false, synced: false);

  /// The tab icons the Flutter-drawn bars use (`TabBarIcons.name`): `native` (the iPhone app's filled SF Symbols) or
  /// `outlined` (the Cupertino outlines). Yorin's own setting.
  static const tabBarIcons = StringKey('tab_bar_icons', SettingKind.string, 'native', synced: false);

  // Onboarding and What's new.
  static const onboardingCompleted = BoolKey('onboarding_completed', SettingKind.bool, false, synced: false);
  static const whatsNewLastSeen = StringKey('whats_new_last_seen', SettingKind.string, '', synced: false);

  // Updates.
  static const updateAutomatic = BoolKey('app_update_automatic', SettingKind.bool, true, synced: false);

  /// Milliseconds since the epoch of the last check, 0 never.
  static const updateLastCheck = IntKey('app_update_last_check', SettingKind.int, 0, synced: false);
  static const updateSkippedTags = StringsKey('app_update_skipped_tags', SettingKind.strings, [], synced: false);

  /// The known update as JSON, empty none (`AppUpdate.encode`).
  static const updatePending = StringKey('app_update_pending', SettingKind.string, '', synced: false);
  static const updateSnoozedUntil = IntKey('app_update_snoozed_until', SettingKind.int, 0, synced: false);
}
