// Media and novels parity, round 3: Modern Browse's Anime sections and Schedule shelf (iOS ModernMediaBrowse,
// ModernSchedule), the catalog menus' icons, What's new 0.22.23, and the Stremio import copy (StremioImportViews).
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorin/domain/manga.dart';
import 'package:yorin/features/browse/modern_shelves.dart';
import 'package:yorin/features/media_show/catalog/catalog_models.dart';
import 'package:yorin/design/widgets/yorin_menu.dart';
import 'package:yorin/features/media_show/discover/catalog_actions.dart';
import 'package:yorin/features/media_show/discover/discover_screen.dart' show DiscoverSection;
import 'package:yorin/features/media_show/discover/modern_anime_sections.dart';
import 'package:yorin/features/media_show/discover/schedule_model.dart';
import 'package:yorin/features/onboarding/whats_new/release_notes.dart';
import 'package:yorin/features/settings/browse_layout.dart';
import 'package:yorin/features/stremio/ui/import_ui.dart';

import '../../../parity/parity_harness.dart';

CatalogMedia _media(int id, String title) => CatalogMedia(id: id, romaji: title, cover: 'https://example.com/$id.jpg');

AiringEntry _entry(int id, DateTime at) => AiringEntry(id: id, episode: id, airingAt: at, media: _media(id, 'Show $id'));

void main() {
  group('Schedule shelf (BrowseScheduleLogic)', () {
    final now = DateTime(2026, 12, 16, 14, 0); // A Wednesday.

    test('today still to come (live first), then the week; aired ones drop out', () {
      final slots = BrowseScheduleLogic.slots([
        _entry(1, DateTime(2026, 12, 18, 20, 0)),
        _entry(2, DateTime(2026, 12, 16, 9, 0)), // Aired this morning.
        _entry(3, DateTime(2026, 12, 16, 13, 50)), // Live (within 30 minutes).
        _entry(4, DateTime(2026, 12, 16, 16, 14)),
        _entry(5, DateTime(2026, 12, 17, 18, 30)),
      ], now);
      expect([for (final s in slots) s.entry.id], [3, 4, 5, 1]);
      expect([for (final s in slots) s.badge], ['LIVE', 'in 2h 14m', 'Tomorrow 6:30 PM', 'Fri 8:00 PM']);
      expect(slots.first.isLive, isTrue);
      expect(slots[1].isLive, isFalse);
    });

    test('at most 30', () {
      final many = [for (var i = 0; i < 40; i++) _entry(i, DateTime(2026, 12, 17, 1, i))];
      expect(BrowseScheduleLogic.slots(many, now), hasLength(BrowseScheduleLogic.limit));
    });
  });

  group('Modern Anime sections', () {
    test('the ids Modern draws itself, and the old airing_today id', () {
      for (final id in ['trending', 'season', 'popular', 'top_rated', 'because', 'genres', 'schedule', 'source:12']) {
        expect(ModernAnimeSections.handles(id), isTrue, reason: id);
      }
      expect(DiscoverSection.forId('featured'), isNull);
      expect(DiscoverSection.forId('airing_today'), isNotNull);
      expect(DiscoverSection.forId('continue'), isNotNull);
    });

    test('the item menu is Watch, Info and Plan to watch with their symbols', () {
      final menu = ModernAnimeSections.itemMenu(CatalogActions.none, _media(1, 'Frieren')).cast<YorinMenuAction>();
      expect([for (final a in menu) a.label], ['Watch', 'Info', 'Plan to watch']);
      expect([for (final a in menu) a.symbol], ['play.fill', 'info.circle', 'plus']);
      expect([for (final a in menu) a.icon], [CupertinoIcons.play_fill, CupertinoIcons.info_circle, CupertinoIcons.plus]);
    });

    testWidgets('a shelf card shows its time badge', (tester) async {
      setUpParityView(tester, dark: false);
      await tester.pumpWidget(parityApp(
        dark: false,
        child: ModernShelf(
          title: 'Schedule',
          header: const ModernSectionHeader(title: 'Schedule', caption: 'Today, then this week'),
          emptyText: 'Nothing else airs this week.',
          items: const [
            ShelfItem(sourceId: 0, manga: SourceManga(url: '1', title: 'Frieren'), badge: 'in 2h 14m'),
          ],
          style: BrowseCardStyle.coverTitle,
          size: BrowseCoverSize.regular,
          onOpen: (_) {},
        ),
      ));
      await paritySettle(tester);
      expect(find.text('Today, then this week'), findsOneWidget);
      expect(find.byType(ShelfTimeBadge), findsOneWidget);
      expect(find.text('in 2h 14m'), findsOneWidget);
    });

    testWidgets('an empty Schedule says nothing else airs this week', (tester) async {
      setUpParityView(tester, dark: false);
      await tester.pumpWidget(parityApp(
        dark: false,
        child: ModernShelf(
          title: 'Schedule',
          header: const ModernSectionHeader(title: 'Schedule'),
          emptyText: 'Nothing else airs this week.',
          items: const [],
          style: BrowseCardStyle.cover,
          size: BrowseCoverSize.regular,
          onOpen: (_) {},
        ),
      ));
      await paritySettle(tester);
      expect(find.text('Nothing else airs this week.'), findsOneWidget);
    });
  });

  test("What's new: 0.22.24 (Extensions on this iPhone) is the latest, then 0.22.23 (iOS WhatsNewTests)", () {
    final latest = ReleaseNotes.latest;
    expect(latest.id, '2026-12-iphone-extensions');
    expect(latest.version, '0.22.24');
    expect(latest.title, 'Extensions on this iPhone');
    expect([for (final h in latest.highlights) h.title], [
      'Extensions on this iPhone (beta)', 'Checked before it runs', 'CloudStream on this iPhone (beta)',
      'A redesigned book reader', 'Downloads keep the page order', //
    ]);
    final yorinServer = ReleaseNotes.all[1];
    expect(yorinServer.id, '2026-12-yorin-server');
    expect(yorinServer.version, '0.22.23');
    expect(yorinServer.title, 'Yorin Server and Stremio');
    expect([for (final h in yorinServer.highlights) h.title],
        ['Connect to a Yorin Server', 'Import from Stremio', 'Your library, your way', 'Contributors', 'Fixes']);
    expect(ReleaseNotes.all[2].id, '2026-12-remove-servers');
    expect(ReleaseNotes.all.map((n) => n.id).toSet(), hasLength(ReleaseNotes.all.length));
  });

  group('Stremio import', () {
    test('the account line: email, last import today or on a day', () {
      final now = DateTime(2026, 12, 16, 18);
      expect(
        StremioImportText.accountLine(email: 'me@mail.com', lastImportAt: DateTime(2026, 12, 16, 10, 42), now: now),
        'me@mail.com · last import today, 10:42 AM',
      );
      expect(StremioImportText.accountLine(lastImportAt: DateTime(2026, 12, 3, 21, 5), now: now), 'last import Dec 3, 9:05 PM');
      expect(StremioImportText.accountLine(), 'Signed in');
    });

    testWidgets('the link code page: title, code, QR, waiting line', (tester) async {
      setUpParityView(tester, dark: false);
      await tester.pumpWidget(parityApp(
        dark: false,
        child: const StremioLinkView(code: 'AB12', link: 'https://link.stremio.com/?code=AB12'),
      ));
      await paritySettle(tester);
      expect(find.text('Sign in on stremio.com'), findsOneWidget);
      expect(find.text('Go to link.stremio.com, sign in and enter this code. Yorin carries on by itself.'), findsOneWidget);
      for (final c in ['A', 'B', '1', '2']) {
        expect(find.text(c), findsOneWidget);
      }
      expect(find.text('Or scan it with another device'), findsOneWidget);
      expect(find.text('Open stremio.com'), findsOneWidget);
      expect(find.text('Waiting for Stremio…'), findsOneWidget);
      expect(find.text('The code works for 10 minutes.'), findsOneWidget);
    });
  });
}
