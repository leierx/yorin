## Yorin 0.22.24 (84)

Mihon manga and CloudStream extensions run on the iPhone itself, and the book reader is redesigned.

### New

- **Extensions on this iPhone (beta):** Mihon manga extensions run on the iPhone itself, without a server. Turn on **Run extensions on this iPhone** in Settings › Sources › Manga, then add a Mihon repository there. The app downloads the extension runtime once (about 42 MB) and checks it against Yorin's signature before using it. Some extensions may not work yet. Before this, it only existed in developer builds.
- **CloudStream on this iPhone (beta):** add a CloudStream repository from Browse › Add, and its extensions run on the iPhone itself, with no computer running Yorin Server. The repository shows in Browse like an extension repository: open it to install, update or remove its extensions. Installed extensions show up in Browse under their repository; tap one to see its titles, or search them. A big extension can take up to a minute to install the first time.
- **Book reader redesign:** the reader looks and works like the manga reader: top bar, previous and next chapter, a progress slider and quick settings (mode, text size, themes, auto-scroll). **Continuous** mode runs chapters on with a divider, and you can scroll up into the previous one. **Auto-scroll** works in Scroll and Continuous. Select text to copy, look up, translate or share it, or to **Highlight** it or **Read aloud** from there. The **Read aloud** panel has speed, voice and a sleep timer. **Open in web view** is there for web novels. The book library ⋯ menu has Update library, Update category and Surprise me.
- **Browse shows where a source comes from:** add-ons from a Yorin Server carry a short **CloudStream** badge and are listed under their repository.

### Fixed

- **Downloaded chapters in the wrong order:** with some sources, the pages of a downloaded chapter came back mixed up. Downloads now keep the chapter's order. Chapters downloaded before this update keep the wrong order until you delete and download them again.
- **Extensions on This iPhone:** it no longer shows Paused after you open the app; extensions load in the background.
- **CloudStream installs:** tapping install twice no longer installs an extension twice, and big extensions no longer run out of memory (4 GB and 6 GB iPhones get more memory).
- **Titles with a repeated video:** a title whose source lists the same video twice no longer fails with "UNIQUE constraint failed".
- **More CloudStream extensions load:** ones that need Android resources, and YouTube.
- **Anime from add-ons:** anime from a CloudStream or Stremio add-on shows and saves as anime, not as a TV series.
