# Browse › Sources and Settings › Sources

Approved by the maintainer on 2026-12-12 on the Yorin UI canvas
(https://claude.ai/artifact/JHZTsy99ucpB4Vnz6fycxG, rows "Proposed: Browse shows your sources, then Get more…" on the
iPhone & iPad and Android pages). Boards: `bs-*.dc.html`, previews `bs-*.png`.

Why: friends could not find sources. Adding one took three steps across separate pages, and the kinds were mixed.
Mihon users expect Browse to *be* the source list and repositories to be managed in one place.

## Browse › Sources (`bs-Browse`, `bs-BrowseView`, `bs-BrowseCompact`, `bs-BrowseModernLight`, `bs-EmptyLight`, `bs-AndroidBrowse`)

1. Shows only the sources of the current mode (Manga, Anime, Movies & TV, Books). To add anime sources you switch to
   Anime. The mode chip stays at the top.
2. Traditional style: Browse opens on this list. Modern style: a `Discover | Sources` segmented control at the top
   (Discover first). The old Extensions tab, the separate Sources hub and the Mihon `Sources / Extensions / Migrate`
   tabs on Android are gone; Migrate moves into the ⋯ menu.
3. Top: search field (filters this list) with a view-options button next to it (sliders icon), then an updates strip
   when this mode has updates (logos, "N updates", names, **Update all**).
4. Sections, in order:
   - **Last used** (header button "Hide")
   - **Pinned** (header button "Hide")
   - Installed sources **grouped by language** (first language header has the button "One list"); when grouping is
     off: one A–Z list titled "Sources · N" with the language under each name
   - **Add-ons**: Stremio, Nuvio and SkyStream add-ons that serve this mode (tag on each row). An add-on that serves
     anime and films shows in both modes.
   - **Get more**: one card per repository that has uninstalled sources of this mode, for the user's languages. Card
     header: logo, name, "N not installed · languages", **Install all**. The first card shows its first 3 sources with
     **Install** and "Show all N" (opens the repository page filtered to this kind); the other repositories are
     collapsed rows that open the repository page.
   Every installed row keeps today's tap (open the source) and the **Latest** button.
5. View options sheet "Show in Sources": switches **Last used**, **Pinned**, **Group by language**, **Get more**, all
   on by default; footer "All on by default. Each section header also has a Hide button." The header buttons flip
   the same settings. Device settings, not synced.
6. Floating **+ Add** button (iOS: pill above the tab bar; Android: extended FAB above the navigation bar) opens the
   existing Add sheet (paste a link; Yorin detects repo, add-on, LNReader plugins, server). Leave bottom padding so
   it never covers the last row.
7. Empty (no sources of this mode): "No Anime sources yet", a paste-a-link card, "Copy from your other devices" when
   the account has sources, and "What is a repository?".

## Settings › Browse (`bs-BrowseSettings`)
Style Traditional / Modern; section "Sources in Browse": **Get more below your sources** (on) and **Show every type
as tabs** (off by default; when on, kind chips for the modes that are on sit above the list and switch the kind
inside Browse only); a **Manage sources** row opening Settings › Sources.

## Settings › Sources (`bs-Manage`, `bs-ManageLight`, `bs-AndroidManage`)
Everything in one place, one section per type, only for modes that are on.
- Header: title, subtitle "Where each type of title comes from", **+** (Add sheet). Search across all sources, jump
  chips per type (scroll to the section), updates strip.
- **Manga**: Extension repositories (row: name, "a of b installed", update count, thin progress bar; opens the
  repository page filtered to manga) · Servers (Suwayomi) · "+ Add a repository or server".
- **Anime**: Extension repositories (anime counts only) · Add-ons with an on/off switch and "Also in Movies & TV" ·
  "+ Add a repository or add-on".
- **Movies & TV**: Add-ons with switches ("Turning one off here turns it off in Anime too") · "+ Add an add-on".
- **Books**: Plugin repositories (LNReader) · Catalogs (OPDS) · "+ Add plugins or a catalog".
- **For every type**: Languages, Source health, Migrate titles, and the Yorin account row where that build has it.
Each section has a one-line explanation under its title. A repository with several kinds appears in each section with
that kind's counts.

## Repository page (`bs-Repo`)
Logo, name, link, kind tags with counts; **Install all <language> (N)** and **Update N**; segmented kind filter
(All / each kind it has); Installed (Update or "Installed") and Not installed (Install) lists, only the user's
languages, with a footer pointing to Languages; **Remove repository** (confirm; "Installed sources stay, but stop
getting updates.").

## Not in this change
Desktop gets the same later (PARITY). No change to sources, repos, backup or sync formats: this is layout only.
