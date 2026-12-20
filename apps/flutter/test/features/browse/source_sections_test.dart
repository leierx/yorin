import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorin/domain/manga.dart';
import 'package:yorin/features/browse/browse_prefs.dart' show BrowseSourcesOptions;
import 'package:yorin/features/browse/source_sections.dart';
import 'package:yorin/sources/manga_source.dart';
import 'package:yorin/sources/runtime/suwayomi/suwayomi_client.dart';

class _Source implements MangaSource {
  _Source(this.id, this.name, this.lang, this.kind);
  @override
  final int id;
  @override
  final String name;
  @override
  final String lang;
  @override
  final SourceKind kind;
  @override
  bool get supportsLatest => true;
  @override
  Map<String, String> get headers => const {};
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  browseSectionTests();
  final sources = <MangaSource>[
    _Source(1, 'Zeta', 'en', SourceKind.mihon),
    _Source(2, 'alpha', 'en', SourceKind.mihon),
    _Source(3, 'Kumo', 'ja', SourceKind.js),
    _Source(4, 'Multi JS', 'all', SourceKind.js),
    _Source(5, 'Local', 'other', SourceKind.builtIn),
    _Source(6, 'Server Comics', 'fr', SourceKind.yorinServer),
    _Source(7, 'Demo', 'en', SourceKind.demo),
  ];

  test('servers first, then the plain-language group (built in, Mihon), then Our sources, each by language', () {
    final sections = makeSourceSections(sources);
    // iOS SourceSections.make: sources that are neither JS nor Aidoku go under the language alone, first.
    expect(sections.map((s) => s.title), [
      'Yorin server · Suwayomi · 1',
      'English',
      'Other',
      'Our sources · Multi',
      'Our sources · Japanese',
    ]);
    expect(sections[1].sources.map((s) => s.name), ['alpha', 'Demo', 'Zeta']);
  });

  test('the query filters by name, case-insensitively', () {
    final sections = makeSourceSections(sources, query: 'KUM');
    expect(sections, hasLength(1));
    expect(sections.single.sources.single.name, 'Kumo');
    expect(makeSourceSections(sources, query: 'nothing'), isEmpty);
  });

  test('row subtitles name the language and runtime', () {
    // iOS `LocalExtensionSource.runtimeName`.
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(sourceSubtitle(sources[0]), 'English · Mihon on this iPhone');
    debugDefaultTargetPlatformOverride = null;
    expect(sourceSubtitle(sources[0]), 'English · Mihon on this device');
    expect(sourceSubtitle(sources[2]), 'Japanese · JS');
    expect(sourceSubtitle(sources[4]), 'Other');
    expect(languageName('pt-BR'), 'Portuguese (Brazil)');
    expect(languageName('es-ES'), 'Spanish (Spain)');
    expect(languageName('xx'), 'xx');
    expect(sortedLanguages(['ja', 'all', 'en']), ['all', 'en', 'ja']);
  });

  test('unused members of the fake are never called', () {
    expect(() => (sources.first as dynamic).popular(1), throwsUnimplementedError);
    expect(MangasPage(const [], hasNextPage: false).mangas, isEmpty);
  });
}

void browseSectionTests() {
  group('makeBrowseSections (Browse tab)', () {
    final all = <MangaSource>[
      _Source(1, 'Zeta', 'en', SourceKind.mihon),
      _Source(2, 'alpha', 'en', SourceKind.js),
      _Source(3, 'Kumo', 'ja', SourceKind.js),
      _Source(4, 'Hidden One', 'en', SourceKind.js),
      _Source(5, 'Server Comics', 'fr', SourceKind.yorinServer),
    ];

    test('last used and pinned come first and are not repeated below', () {
      final sections = makeBrowseSections(
        all,
        pinned: {'3'},
        hidden: {'4'},
        lastUsed: 2,
        languages: {'en', 'ja', 'fr'},
      );
      expect(sections.map((s) => s.title), ['Last used', 'Pinned', 'Yorin server · Suwayomi · 1', 'English']);
      expect(sections[0].sources.single.id, 2);
      expect(sections[1].sources.single.id, 3);
    });

    test('languages that are off hide their sources, but not a server', () {
      final sections = makeBrowseSections(all, languages: {'en'});
      // The plain-language group before Our sources, as iOS SourceSections.make (and the first test here).
      expect(sections.map((s) => s.title), ['Yorin server · Suwayomi · 1', 'English', 'Our sources · English']);
    });

    test('options turn the sections off, One list gives a single A to Z list', () {
      final sections = makeBrowseSections(
        all,
        pinned: {'3'},
        lastUsed: 2,
        options: const BrowseSourcesOptions(showLastUsed: false, showPinned: false, groupByLanguage: false),
        languages: {'en', 'ja'},
      );
      expect(sections.map((s) => s.kind), [BrowseSectionKind.server, BrowseSectionKind.all]);
      expect(sections.last.sources.map((s) => s.name), ['alpha', 'Hidden One', 'Kumo', 'Zeta']);
      expect(sections.last.title, 'Sources · 4');
    });

    test('each Suwayomi server gets its own section, titled by its name', () {
      final client = SuwayomiClient(base: 'http://mac.local:4567');
      SuwayomiSource server(int serverId, String serverName, String id, String name) => SuwayomiSource(
            serverId: serverId,
            serverName: serverName,
            info: SuwayomiSourceInfo(id: id, name: name, lang: 'ja', displayName: name),
            client: client,
          );
      final sections = makeBrowseSections(
        [server(1, 'Mac', '1', 'Zebra'), server(2, 'NAS', '2', 'Beta'), server(1, 'Mac', '3', 'Alpha')],
        languages: {'en'},
      );
      expect(sections.map((s) => s.title), ['Mac · Suwayomi · 2', 'NAS · Suwayomi · 1']);
      expect(sections.first.sources.map((s) => s.name), ['Alpha', 'Zebra']);
    });

    test('the search narrows by name', () {
      final sections = makeBrowseSections(all, query: 'ku', languages: {'ja'});
      expect(sections.single.sources.single.name, 'Kumo');
    });
  });
}
