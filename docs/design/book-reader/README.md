# Book reader redesign

Approved by the maintainer on 2026-12-18 (canvas "Book reader redesign", https://claude.ai/artifact/V1KrKdcx9A26WhPTs1Yi7o).

The text reader for books (web novels, light novels, EPUB) gets the same chrome as the manga reader on each platform: top bar at the top, previous and next chapter on a background, progress slider and icon bar. Quick settings include Paged, Scroll and Continuous modes (continuous runs into the next chapter with a divider), text size and themes. There is also a read-aloud panel. The boards are the reference.

| Board | Platform | Screen |
| --- | --- | --- |
| `Main.dc.html` | iPhone | Reader with menu open |
| `Reading.dc.html` | iPhone | Continuous scroll, chapter divider |
| `QuickSettings.dc.html` | iPhone | Quick settings sheet |
| `ReadAloud.dc.html` | iPhone | Read aloud |
| `AndroidMain.dc.html` | Android | Reader with menu open (manga reader style) |
| `AndroidQuick.dc.html` | Android | Quick settings |
| `AndroidReadAloud.dc.html` | Android | Read aloud |

Added after approval, from user requests, using the platform's standard UI:

- Text selection, with the system menu (copy, share, look up, select all) plus Highlight.
- Auto-scroll in Scroll and Continuous modes.
- Open in Web view.
- The book library's ⋮ menu matches the manga library's.
