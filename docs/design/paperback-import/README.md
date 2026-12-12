# Restore a Paperback backup (iOS)

Approved by the maintainer on 2026-12-12 (canvas "Yorin UI", row "Proposed: Restore a Paperback backup (.pas4)" on
the iPhone & iPad page). Boards: `pb-Restore`, `pb-Result`, `pb-ResultLight`.

- Settings › Backup › "Restore from another file…" also takes Paperback `.pas4` (a zip of JSON parts:
  `__LIBRARY_MANGA_V4`, `__SOURCE_MANGA_V4`, `__MANGA_INFO_V4`, `__CHAPTER_V4`, `__CHAPTER_PROGRESS_MARKER_V4-<n>`,
  and `__LIBRARY_TAB_V4` when there are categories; dates are seconds since 2001-01-01). The footer names it.
- Brings over: library titles with details and cover, categories (library tabs), chapters, read state and last page.
- Paperback extensions don't run in Yorin: each title keeps its Paperback source name, shown like any missing source.
  A source with the same name among the installed sources is matched automatically.
- Result screen: "Restored from Paperback", counts (titles, categories, chapters, read), "Sources to connect" with a
  row per Paperback source (Find → migrate those titles by title, keeping read progress; Done when matched) and
  "Find all on my sources".
- Restoring only adds; nothing is removed. No personal backup goes into the repo: tests use a made-up `.pas4`.
