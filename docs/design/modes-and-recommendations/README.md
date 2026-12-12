# Modes in one list, and sorted friend recommendations

Approved by the maintainer on 2026-12-12 on the Yorin UI canvas
(https://claude.ai/artifact/JHZTsy99ucpB4Vnz6fycxG): iPhone page row "Proposed: Modes in one list, and sorted
friend recommendations", Android page row "Proposed: Modes in one list (Android)". `boards.png` shows them side by side.

## Modes (`mod-iOS`, `mod-iOSLight`, `mod-Android`)
- Settings › Modes: four switches, Manga, Anime, Movies & TV, Books, each with its icon and title count. They replace
  the two feature switches ("Anime, Movies & TV", "Books") and the "Modes" / "Show in the chip" list.
- Off hides the mode everywhere (mode switch, Library, Recents, Browse, Search); what was added stays. One mode
  always stays on.
- Below, a section per mode's settings, shown only while that mode is on (Anime, Movies & TV while either is on).

## Recommendations (`rec-ForYou`, `rec-ForYouLight`, `rec-Row`)
- Settings › Friends › For you: type filters with counts (All, Anime, Manga, Movies & TV, Books); "New" and
  "Earlier", newest first, a dot on unseen ones; each card shows type, sender, time and note; on the right an
  "In library" badge when the title is already in the library, otherwise Add (adds to the default category, no
  sheet). "Mark all as seen"; swipe to dismiss one.
- Library › From friends row: the same marks on the covers (In library badge, or a + that adds it).
