# cloudstream-anime

CloudStream extensions running on a Yorin Server (or the Android CloudStream add-on) are managed Stremio add-ons.
`cases.json` holds two rules (`about` states them) that every platform runs:

- `modes`: which Browse modes an extension serves from its `tvTypes` (Anime, AnimeMovie, OVA are anime types; all
  anime = Anime only, mixed = both, none or unknown = Movies & TV only). Used by Browse, the Sources page, Customize
  Browse and search.
- `matches`: "Watching from" an extension. The extension is searched by the anime's titles and the strict match picks
  its entry (title score >= 88, a different season number rejected, years within one when both are known). The entry
  moves to the extension's episode list with progress kept per episode number.
- `moves`: switching a title's source moves its episode rows in one transaction. A url listed twice keeps the first,
  rows that take each other's urls never collide on the (media, url) key, and a failure leaves the old source as it
  was. After a switch to an extension, Play asks that extension first (even when its manifest wouldn't claim the id).

Readers:

- iOS: `MediaCore/CloudStreamModes.swift`, `MediaCore/CloudStreamAnimeMatch.swift`; tests
  `MediaCoreTests/CloudStreamModesTests.swift`, `MediaCoreTests/CloudStreamAnimeMatchTests.swift`
  (`moves`: `MangaDataTests/Media/MediaMoveTests.swift`)
- Android: `mihon/feature/media/cloudstream/CloudStreamModes.kt`; test `CloudStreamModesTest.kt` (`moves`:
  `MediaSyncTest.kt`, the transaction in `data-media` `MediaRepositoriesTest.kt`)
- Desktop: `crates/yorin-media-core/src/cloudstream_anime.rs`; test `crates/yorin-media-core/tests/cloudstream_anime.rs`
  (`moves`: `crates/yorin-db/src/media.rs` `every_fixture_move`)
