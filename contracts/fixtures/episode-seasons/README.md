# episode-seasons

Season numbers for an anime source's flat episode list, so the title page shows the same season chips and cards as
a Movies & TV show. `cases.json` holds the cases and the rule (`about`); every platform runs all of them:

- iOS: `MediaCore/EpisodeSeasonInference.swift`, test `MediaCoreTests/EpisodeSeasonInferenceTests.swift`
- Android: `mihon/feature/media/core/EpisodeSeasonInference.kt`, test `EpisodeSeasonInferenceTest.kt`
- Desktop: `crates/yorin-media-core/src/episode_seasons.rs`, test `crates/yorin-media-core/tests/episode_seasons.rs`

The result is stored in the episode's season number (`-1` = no season) for anime titles from anime sources only (a Stremio title keeps the add-on's seasons).
