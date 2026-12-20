import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:yorin/data/account/account_session.dart';
import 'package:yorin/data/db/migrations.dart';
import 'package:yorin/data/db/yorin_database.dart';
import 'package:yorin/data/importer/android_importer.dart';
import 'package:yorin/data/importer/friends_session_import.dart';
import 'package:yorin/data/importer/import_models.dart';
import 'package:yorin/data/importer/legacy_secrets.dart';
import 'package:yorin/data/settings/setting_keys.dart';
import 'package:yorin/data/settings/settings_backend.dart';
import 'package:yorin/data/settings/settings_store.dart';
import 'package:yorin/data/tracking/tracker_credentials.dart';
import 'package:yorin/data/tracking/tracking_options.dart';
import 'package:yorin/features/habits/personal_store.dart';

import 'legacy_fixtures.dart';

class _FakeDecryptor implements LegacySecretDecryptor {
  _FakeDecryptor(this.plain);

  final String? plain;
  final calls = <(String, String)>[];

  @override
  Future<String?> decrypt({required String alias, required String base64}) async {
    calls.add((alias, base64));
    return plain;
  }
}

class _MemorySlot implements SecretSlot {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async => this.value = value;
}

const _sessionJson =
    '{"accessToken":"at","refreshToken":"rt","expiresAt":1800000000000,"userId":"u-1","email":"a@b.c","name":"Mako","avatarUrl":null}';

void main() {
  final migrations = loadMigrationsFromDirectory(migrationAssetDir);
  late LegacyInstall install;
  late SettingsStore settings;
  late MemoryTokenStore tokens;
  late MemoryCredentialStore credentials;

  setUp(() {
    install = LegacyInstall.create();
    settings = SettingsStore(MemorySettingsBackend());
    tokens = MemoryTokenStore();
    credentials = MemoryCredentialStore();
  });
  tearDown(() => install.dispose());

  AndroidImportPaths paths() => AndroidImportPaths.fromSupportDirectory(install.filesDir);

  AndroidDataImporter importer({
    bool useIsolate = false,
    LegacySecretDecryptor? decryptor,
    List<LegacyImportExtension> extensions = const [],
    List<ImportProgress>? progress,
    int Function()? clock,
  }) => AndroidDataImporter(
    paths: paths(),
    migrations: migrations,
    settings: settings,
    secrets: LegacySecretsImporter(
      decryptor: decryptor ?? _FakeDecryptor(_sessionJson),
      tokens: tokens,
      credentials: credentials,
      settings: settings,
    ),
    extensions: extensions,
    useIsolate: useIsolate,
    onProgress: progress?.add,
    clock: clock,
  );

  YorinDatabase openTarget() => YorinDatabase.open(paths().target, migrations);

  List<Map<String, Object?>> rows(Database db, String sql, [List<Object?> args = const []]) => [
    for (final r in db.select(sql, args)) Map<String, Object?>.from(r),
  ];

  test('paths: the old folders sit next to Application Support', () {
    final paths = AndroidImportPaths.fromSupportDirectory('/data/user/0/app.yorin.friends/files');
    expect(paths.databasesDir, '/data/user/0/app.yorin.friends/databases');
    expect(paths.sharedPrefsDir, '/data/user/0/app.yorin.friends/shared_prefs');
    expect(paths.packageName, 'app.yorin.friends');
    expect(paths.target, '/data/user/0/app.yorin.friends/files/tachiyomi.sqlite');
  });

  test('a fresh install has nothing to import and is marked done', () async {
    final outcome = await importer().run();
    expect(outcome.status, ImportStatus.nothingToImport);
    expect(settings.get(AndroidImportKeys.completedAt), greaterThan(0));
    expect(settings.get(AndroidImportKeys.completedAs), 'nothing');
    expect((await importer().run()).status, ImportStatus.alreadyDone);
    expect(File(paths().target).existsSync(), isFalse);
  }, skip: !hasAndroidSchema);

  group('a full install', () {
    setUp(() => buildFullInstall(install));

    test('imports the library, media, novels, settings and logins, leaving the old files untouched', () async {
      final before = {
        for (final n in AndroidImportPaths.legacyDatabases) n: install.fingerprint(install.db(n)),
        'prefs': install.fingerprint(p.join(install.sharedPrefsDir, 'app.yorin_preferences.xml')),
      };
      final progress = <ImportProgress>[];
      final friends = _MemorySlot();
      final outcome = await importer(progress: progress, extensions: [FriendsSessionImport(friends)]).run();

      expect(outcome.status, ImportStatus.imported, reason: '${outcome.error} ${outcome.errors}');
      expect(outcome.counts.manga, 3, reason: 'two in the library and one read; the browsed one stays behind');
      expect(outcome.counts.media, 2);
      expect(outcome.counts.novels, 2);
      expect(progress.first.step, ImportStep.checking);
      expect(progress.last.step, ImportStep.done);
      expect(progress.map((e) => e.fraction), orderedEquals([...progress.map((e) => e.fraction)]..sort()));

      final after = {
        for (final n in AndroidImportPaths.legacyDatabases) n: install.fingerprint(install.db(n)),
        'prefs': install.fingerprint(p.join(install.sharedPrefsDir, 'app.yorin_preferences.xml')),
      };
      expect(after, before);
      expect(Directory(paths().workDir).existsSync(), isFalse);
      expect(File(paths().staging).existsSync(), isFalse);

      final db = openTarget();
      addTearDown(db.close);
      final raw = db.raw;

      // Manga.
      final manga = rows(raw, 'SELECT * FROM mangas ORDER BY url');
      expect([for (final m in manga) m['url']], ['/comic/three', '/title/one', '/title/two']);
      final one = manga.firstWhere((m) => m['url'] == '/title/one');
      expect(one['favorite'], 1);
      expect(one['date_added'], 1600000000000);
      expect(one['genre'], 'Action, Adventure');
      expect(one['last_update'], 1700000000001);
      expect(jsonDecode(one['memo'] as String), {'key': 'value'});
      expect(one['filtered_scanlators'], contains('Bad Group'));
      final two = manga.firstWhere((m) => m['url'] == '/title/two');
      expect(two['favorite'], 1, reason: 'favorite_at 0 is in the library with an unknown date');
      expect(manga.firstWhere((m) => m['url'] == '/comic/three')['favorite'], 0);

      final chapters = rows(raw, 'SELECT C.url, C.read, C.bookmark, C.last_page_read FROM chapters C ORDER BY C.url');
      expect(chapters, hasLength(5));
      expect(chapters.firstWhere((c) => c['url'] == '/c/1')['read'], 1);
      expect(chapters.firstWhere((c) => c['url'] == '/c/2')['last_page_read'], 7);
      expect(chapters.firstWhere((c) => c['url'] == '/c/3')['bookmark'], 1);

      final history = rows(
        raw,
        'SELECT C.url, H.history_last_read, H.history_time_read FROM history H JOIN chapters C ON C._id = H.history_chapter_id ORDER BY C.url',
      );
      expect(history, [
        {'url': '/c/1', 'history_last_read': 1690000000000, 'history_time_read': 600000},
        {'url': '/r/1', 'history_last_read': 1691000000000, 'history_time_read': 30000},
      ]);

      expect([for (final c in rows(raw, 'SELECT name FROM categories ORDER BY sort')) c['name']], ['Reading', 'Later']);
      final links = rows(
        raw,
        'SELECT M.url, C.name FROM mangas_categories MC JOIN mangas M ON M._id = MC.manga_id JOIN categories C ON C._id = MC.category_id ORDER BY M.url, C.name',
      );
      expect(links, [
        {'url': '/title/one', 'name': 'Reading'},
        {'url': '/title/two', 'name': 'Later'},
        {'url': '/title/two', 'name': 'Reading'},
      ]);

      final track = rows(raw, 'SELECT * FROM manga_sync').single;
      expect(track['sync_id'], 2);
      expect(track['remote_id'], 21);
      expect(track['score'], 9);
      expect(track['private'], 1);

      expect(rows(raw, 'SELECT _id, name, lang FROM sources ORDER BY _id'), [
        {'_id': 100, 'name': 'MangaDex', 'lang': 'en'},
        {'_id': 200, 'name': 'Comick', 'lang': 'all'},
      ]);

      // Media.
      final media = rows(raw, 'SELECT * FROM media ORDER BY url');
      expect([for (final m in media) m['url']], ['/show', '/show/s2']);
      final season = media.last;
      expect(season['favorite'], 1);
      expect(season['parent_id'], media.first['_id']);
      expect(season['notes'], 'Rewatch');
      expect(season['last_update'], 1700000000001);
      final episodes = rows(raw, 'SELECT url, seen, position_ms, duration_ms FROM media_episode ORDER BY url');
      expect(episodes, hasLength(3));
      expect(episodes[1], {'url': '/e/2', 'seen': 0, 'position_ms': 600000, 'duration_ms': 1440000});
      expect(rows(raw, 'SELECT watch_duration_ms FROM media_history').single['watch_duration_ms'], 1440000);
      expect(rows(raw, 'SELECT provider, value FROM media_external_id ORDER BY provider'), [
        {'provider': 'anilist', 'value': '1234'},
        {'provider': 'stremio:series', 'value': 'tt0001'},
      ]);
      expect(rows(raw, 'SELECT tracker_id FROM media_track').single['tracker_id'], 101);
      expect(
        [for (final a in rows(raw, 'SELECT transport_url FROM stremio_addon')) a['transport_url']],
        ['https://addon/manifest.json'],
      );
      expect(rows(raw, 'SELECT url FROM media_source_repo').single['url'], 'https://media/repo.json');
      expect(rows(raw, 'SELECT catalog_provider, catalog_id, url FROM media_mapping').single, {
        'catalog_provider': 'anilist',
        'catalog_id': '1234',
        'url': '/show/s2',
      });
      expect(rows(raw, 'SELECT english FROM title_alias').single['english'], 'The Show');

      // Novels.
      final novels = rows(raw, 'SELECT * FROM novel ORDER BY url');
      final book = novels.firstWhere((n) => n['url'] == 'book://abc');
      expect(book['file_path'], '/data/user/0/app.yorin/files/books/abc.epub');
      expect(book['file_sha256'], 'abc');
      expect(book['cover_url'], '/data/user/0/app.yorin/files/covers/abc.jpg');
      final web = novels.firstWhere((n) => n['url'] == '/novel/1');
      expect(web['chapter_flags'], 3);
      expect(web['genre'], contains('Isekai'));
      final novelChapters = rows(
        raw,
        'SELECT url, read, volume, progress, locator, downloaded FROM novel_chapter ORDER BY url',
      );
      expect(novelChapters.firstWhere((c) => c['url'] == '/n/1')['downloaded'], 1);
      expect(novelChapters.firstWhere((c) => c['url'] == '/n/1')['volume'], 2);
      expect(novelChapters.firstWhere((c) => c['url'] == '/n/2')['locator'], '{"p":0.5}');
      expect(novelChapters.firstWhere((c) => c['url'] == 'book://abc#1')['downloaded'], 1);
      expect(rows(raw, 'SELECT note FROM novel_annotation').single['note'], 'my note');
      expect(rows(raw, 'SELECT tracker_id FROM novel_track').single['tracker_id'], 7702);
      expect(rows(raw, 'SELECT url, kind FROM novel_source_repo ORDER BY url'), [
        {'url': 'https://ln/plugins.json', 'kind': 'lnreader'},
        {'url': 'https://other/repo', 'kind': 'yorin-epub'},
      ]);
      expect(rows(raw, 'SELECT read_duration_ms FROM novel_history').single['read_duration_ms'], 120000);

      // Settings and the personal data.
      expect(settings.get(SettingKeys.nightMode), 2);
      expect(jsonDecode(settings.get(PersonalKeys.ratings))['100\n/title/one']['note'], 'Best arc: Enies Lobby');

      // Logins: the account and AniList move; MyAnimeList needs a new login.
      final session = await tokens.load();
      expect(session?.userId, 'u-1');
      expect(session?.providerName, 'Mako');
      expect(credentials.values['tracker.aniList.token'], 'al-token');
      expect(credentials.values['tracker.aniList.user_id'], '4242');
      expect(credentials.values['tracker.aniList.score_type'], 'POINT_100');
      expect(settings.get(TrackingKeys.expiredLogins), ['1']);
      expect(outcome.warnings.join(' '), contains('MyAnimeList'));
      expect(jsonDecode(friends.value!), {
        'accessToken': 'acc',
        'refreshToken': 'ref',
        'expiresAt': 1800000000000,
        'userID': 'player-1',
      });

      expect(settings.get(AndroidImportKeys.completedAs), 'imported');
    }, skip: !hasAndroidSchema);

    test('runs once; a forced second run only merges, adding nothing twice', () async {
      expect((await importer().run()).status, ImportStatus.imported);
      expect((await importer().run()).status, ImportStatus.alreadyDone);

      await settings.reset(AndroidImportKeys.completedAt);
      final again = await importer().run();
      expect(again.status, ImportStatus.imported);
      expect(File(paths().preImport).existsSync(), isTrue, reason: 'the previous file is kept');

      final db = openTarget();
      addTearDown(db.close);
      int count(String table) => db.raw.select('SELECT COUNT(*) AS n FROM $table').first['n'] as int;
      expect(count('mangas'), 3);
      expect(count('chapters'), 5);
      expect(count('categories'), 2);
      expect(count('history'), 2);
      expect(count('media'), 2);
      expect(count('media_episode'), 3);
      expect(count('novel'), 2);
      expect(count('novel_chapter'), 3);
      expect(count('novel_annotation'), 1);
      expect(count('media_mapping'), 1);
    }, skip: !hasAndroidSchema);

    test('merges into a database the app already has', () async {
      final existing = openTarget();
      existing.raw.execute(
        "INSERT INTO categories (name, sort, flags, manga_order) VALUES ('Reading', 0, 0, ''), ('Mine', 1, 0, '')",
      );
      existing.close();

      expect((await importer().run()).status, ImportStatus.imported);
      final db = openTarget();
      addTearDown(db.close);
      expect(
        [for (final r in db.raw.select('SELECT name FROM categories ORDER BY sort')) r['name']],
        ['Reading', 'Mine', 'Later'],
      );
    }, skip: !hasAndroidSchema);

    test('imports into an open database in place', () async {
      final db = openTarget();
      addTearDown(db.close);
      final changed = <Set<String>>[];
      final sub = db.changes.listen(changed.add);
      addTearDown(sub.cancel);

      final outcome = await importer().run(database: db);
      expect(outcome.status, ImportStatus.imported);
      expect(db.raw.select('SELECT COUNT(*) AS n FROM mangas').first['n'], 3);
      expect(File(paths().preImport).existsSync(), isTrue);
      expect(changed.expand((e) => e), contains('mangas'));
    }, skip: !hasAndroidSchema);

    test('runs on a background isolate with progress', () async {
      final progress = <ImportProgress>[];
      final outcome = await importer(useIsolate: true, progress: progress).run();
      expect(outcome.status, ImportStatus.imported, reason: '${outcome.error}');
      expect(
        progress.map((e) => e.step),
        containsAll([ImportStep.readingLibrary, ImportStep.writing, ImportStep.done]),
      );
      final db = openTarget();
      addTearDown(db.close);
      expect(db.raw.select('SELECT COUNT(*) AS n FROM mangas').first['n'], 3);
    }, skip: !hasAndroidSchema);

    test('a session that cannot be decrypted is a warning, not a failure', () async {
      final outcome = await importer(decryptor: _FakeDecryptor(null)).run();
      expect(outcome.status, ImportStatus.imported);
      expect(await tokens.load(), isNull);
      expect(outcome.warnings.join(' '), contains('Yorin account'));
    }, skip: !hasAndroidSchema);

    test('removes the old files after enough launches, never before', () async {
      var now = 1000000;
      expect((await importer(clock: () => now).run()).status, ImportStatus.imported);
      final cleaner = importer(clock: () => now);
      expect(await cleaner.cleanUpOldFiles(), isEmpty);
      await cleaner.noteLaunch();
      await cleaner.noteLaunch();
      expect(await cleaner.cleanUpOldFiles(), isEmpty);
      await cleaner.noteLaunch();
      final removed = await cleaner.cleanUpOldFiles();
      expect(removed, contains(install.db('tachiyomi.db')));
      expect(File(install.db('tachiyomi.db')).existsSync(), isFalse);
      expect(settings.get(AndroidImportKeys.oldFilesRemoved), isTrue);

      // Or after 14 days.
      settings = SettingsStore(MemorySettingsBackend());
      buildMangaDb(install.db('tachiyomi.db'));
      now = 1000000;
      await importer(clock: () => now).run();
      now += const Duration(days: 15).inMilliseconds;
      expect(await importer(clock: () => now).cleanUpOldFiles(), isNotEmpty);
    }, skip: !hasAndroidSchema);

    test('keeps the old change stamps and category uuids, logs finished chapters and copies novel downloads', () async {
      final manga = sqlite3.open(install.db('tachiyomi.db'));
      manga.execute("UPDATE category SET sync_uuid = 'uuid-reading' WHERE id = 1");
      manga.execute(
        "INSERT INTO sync_changes (entity, key, field, updated_at) VALUES ('manga', ?, 'favorite', 1600000000000), "
        "('category', 'uuid-reading', 'name', 1500000000000)",
        ['100\n/title/one'],
      );
      manga.close();
      final download = File(p.join(install.filesDir, 'novels', 'downloads', '1', '10.html'))
        ..createSync(recursive: true)
        ..writeAsStringSync('<p>saved</p>');

      final outcome = await importer().run();
      expect(outcome.status, ImportStatus.imported, reason: '${outcome.error}');
      final db = openTarget();
      addTearDown(db.close);
      final raw = db.raw;
      // The old stamps, and none made by the import itself.
      expect(rows(raw, "SELECT key, updated_at FROM sync_changes WHERE entity = 'manga' AND field = 'favorite'"), [
        {'key': '100\n/title/one', 'updated_at': 1600000000000},
      ]);
      expect(raw.select("SELECT sync_uuid FROM categories WHERE name = 'Reading'").first['sync_uuid'], 'uuid-reading');
      expect(
        raw
            .select(
              "SELECT updated_at FROM sync_changes WHERE entity = 'category' AND key = 'uuid-reading' AND field = 'name'",
            )
            .first['updated_at'],
        1500000000000,
      );
      expect(raw.select('SELECT suppress FROM sync_flags WHERE id = 1').first['suppress'], 0);
      expect(
        rows(
          raw,
          "SELECT f.finished_at FROM chapter_finishes f JOIN chapters c ON c._id = f.chapter_id WHERE c.url = '/c/1'",
        ),
        [
          {'finished_at': 1690000000000},
        ],
      );
      final chapter = raw
          .select(
            "SELECT c._id, c.novel_id FROM novel_chapter c JOIN novel n ON n._id = c.novel_id WHERE n.url = '/novel/1' AND c.url = '/n/1'",
          )
          .first;
      final copied = File(
        p.join(install.filesDir, 'novel-downloads', '${chapter['novel_id']}', '${chapter['_id']}.html'),
      );
      expect(copied.readAsStringSync(), '<p>saved</p>');
      expect(download.existsSync(), isTrue);
    }, skip: !hasAndroidSchema);
  });

  group('failures change nothing', () {
    test('a damaged database fails, keeps the old file and can be retried', () async {
      File(install.db('tachiyomi.db')).writeAsStringSync('not a database');
      install.writePrefs('app.yorin_preferences', mainPrefsXml);
      final before = install.fingerprint(install.db('tachiyomi.db'));

      final outcome = await importer().run();
      expect(outcome.status, ImportStatus.failed);
      expect(outcome.error, isNotNull);
      expect(outcome.canAcceptPartial, isFalse);
      expect(install.fingerprint(install.db('tachiyomi.db')), before);
      expect(File(paths().target).existsSync(), isFalse);
      expect(File(paths().staging).existsSync(), isFalse);
      expect(settings.get(AndroidImportKeys.completedAt), 0);
      expect(settings.get(AndroidImportKeys.attempts), 1);
      expect(settings.get(AndroidImportKeys.lastError), isNotEmpty);
      expect(settings.isSet(SettingKeys.nightMode), isFalse, reason: 'settings move only after the database');

      // Fixed (the user restored the file): the retry works.
      File(install.db('tachiyomi.db')).deleteSync();
      buildMangaDb(install.db('tachiyomi.db'));
      expect((await importer().run()).status, ImportStatus.imported);
    }, skip: !hasAndroidSchema);

    test('an older schema asks for the last native release or a backup', () async {
      final db = sqlite3.open(install.db('tachiyomi.db'));
      db.execute('CREATE TABLE mangas (_id INTEGER PRIMARY KEY, url TEXT)');
      db.execute('PRAGMA user_version = 16');
      db.close();
      final outcome = await importer().run();
      expect(outcome.status, ImportStatus.failed);
      expect(outcome.error, isA<LegacyDatabaseException>());
    });

    test('a failure keeps the database the app already had', () async {
      final existing = openTarget();
      existing.raw.execute("INSERT INTO categories (name, sort, flags, manga_order) VALUES ('Mine', 0, 0, '')");
      existing.close();
      File(install.db('tachiyomi.db')).writeAsStringSync('garbage');

      expect((await importer().run()).status, ImportStatus.failed);
      final db = openTarget();
      addTearDown(db.close);
      expect([for (final r in db.raw.select('SELECT name FROM categories')) r['name']], ['Mine']);
    });
  });

  test('androidSessionToFlutter reads the Android session JSON', () {
    final session = androidSessionToFlutter(_sessionJson)!;
    expect(session.accessToken, 'at');
    expect(session.refreshToken, 'rt');
    expect(session.expiresAt.millisecondsSinceEpoch, 1800000000000);
    expect(session.email, 'a@b.c');
    expect(androidSessionToFlutter('{"accessToken":1}'), isNull);
    expect(androidSessionToFlutter('nope'), isNull);
  });

  test('the decryptor is asked with the Keystore alias of the old cipher', () async {
    install.writePrefs('yorin_account', accountXml);
    final decryptor = _FakeDecryptor(_sessionJson);
    await importer(decryptor: decryptor).run();
    expect(decryptor.calls, [(LegacySecretsImporter.keystoreAlias, 'ENCRYPTED==')]);
  });
}
