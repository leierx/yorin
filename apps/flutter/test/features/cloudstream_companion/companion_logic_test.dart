// The CloudStream add-on's pure rules, as native's `CloudStreamLinks` and `CloudStreamAddonSync` (unit tests there).
import 'package:flutter_test/flutter_test.dart';
import 'package:yorin/features/cloudstream_companion/companion_logic.dart';
import 'package:yorin/sources/runtime/yorin_server/yorin_server_client.dart';

CompanionAddon addon(String name) => CompanionAddon(internalName: name, name: name, manifestUrl: 'http://127.0.0.1:1/t/x/$name/manifest.json');

YorinServerRepo repo(String url, List<(String, bool)> extensions) => YorinServerRepo(
      url: url,
      name: url,
      extensions: [
        for (final (name, installed) in extensions)
          YorinServerExtension(internalName: name, name: name, installedVersion: installed ? '1' : null),
      ],
    );

void main() {
  group('links', () {
    test('a cloudstreamrepo link is the https address of the file; an http(s) link stays', () {
      expect(CloudStreamLinks.isCloudStreamLink('  cloudstreamrepo://example.com/repo.json '), isTrue);
      expect(CloudStreamLinks.httpUrl('cloudstreamrepo://example.com/repo.json'), 'https://example.com/repo.json');
      expect(CloudStreamLinks.httpUrl('cloudstreamrepo:///example.com/r.json'), 'https://example.com/r.json');
      expect(CloudStreamLinks.httpUrl('http://example.com/r.json'), 'http://example.com/r.json');
      expect(CloudStreamLinks.httpUrl('ftp://example.com/r.json'), isNull);
      expect(CloudStreamLinks.httpUrl('cloudstreamrepo://'), isNull);
      expect(CloudStreamLinks.httpUrl('not a link'), isNull);
    });

    test('an entry is for CloudStream when it is a .cs3 file or has CloudStream keys', () {
      expect(CloudStreamLinks.isCloudStreamEntry({'url': 'https://x.test/A.cs3?raw=1'}), isTrue);
      expect(CloudStreamLinks.isCloudStreamEntry({'internalName': 'A'}), isTrue);
      expect(CloudStreamLinks.isCloudStreamEntry({'url': 'https://x.test/A.sky'}), isFalse);
      expect(CloudStreamLinks.isCloudStreamList('[{"url":"a.cs3"}]'), isTrue);
      expect(CloudStreamLinks.isCloudStreamList('[{"url":"a.sky"}]'), isFalse);
      expect(CloudStreamLinks.isCloudStreamList('not json'), isFalse);
    });

    test('plugin lists are resolved against the repository address and capped', () {
      final lists = [for (var i = 0; i < 14; i++) '"p$i.json"'].join(',');
      final found = CloudStreamLinks.pluginLists('https://x.test/dir/repo.json', '{"pluginLists":[$lists]}');
      expect(found.length, 10);
      expect(found.first, 'https://x.test/dir/p0.json');
      expect(CloudStreamLinks.pluginLists('https://x.test/repo.json', '{"pluginLists":["https://y.test/a.json"]}'), ['https://y.test/a.json']);
      expect(CloudStreamLinks.pluginLists('https://x.test/repo.json', '[]'), isEmpty);
    });

    test('a repository is read from its plugin lists; a SkyStream one is not CloudStream', () async {
      final files = {
        'https://x.test/repo.json': '{"name":"My repo","pluginLists":["plugins.json"]}',
        'https://x.test/plugins.json': '[{"internalName":"A","url":"A.cs3"},{"internalName":"B","url":"B.cs3"}]',
        'https://s.test/repo.json': '{"pluginLists":["plugins.json"]}',
        'https://s.test/plugins.json': '[{"packageName":"a","url":"a.sky"}]',
        'https://y.test/plugins.json': '[{"internalName":"C","url":"C.cs3"}]',
      };
      Future<String?> fetch(String url) async => files[url];
      final info = await CloudStreamLinks.read('cloudstreamrepo://x.test/repo.json', fetch);
      expect(info!.name, 'My repo');
      expect(info.extensions, 2);
      expect(info.url, 'https://x.test/repo.json');
      expect(await CloudStreamLinks.read('https://s.test/repo.json', fetch), isNull);
      // A plugin list on its own is a repository named for its host.
      final list = await CloudStreamLinks.read('https://y.test/plugins.json', fetch);
      expect((list!.name, list.extensions), ('y.test', 1));
      expect(await CloudStreamLinks.read('https://missing.test/x.json', fetch), isNull);
    });
  });

  group('add-on sync', () {
    test('keys are stable and tell managed rows apart', () {
      expect(CloudStreamAddonSync.key('Example'), 'cloudstream-addon://Example');
      expect(CloudStreamAddonSync.internalName('cloudstream-addon://Example'), 'Example');
      expect(CloudStreamAddonSync.isManaged('cloudstream-addon://x'), isTrue);
      expect(CloudStreamAddonSync.isManaged('https://example.com/manifest.json'), isFalse);
    });

    test('the plan adds new add-ons, keeps present ones and removes the gone, never touching others', () {
      final plan = CloudStreamAddonSync.plan(
        [addon('A'), addon('B'), addon('A')],
        ['cloudstream-addon://B', 'cloudstream-addon://C', 'https://example.com/manifest.json', 'stremio-secret://h/1'],
      );
      expect(plan.add.map((a) => a.internalName), ['A']);
      expect(plan.keep.map((a) => a.internalName), ['B']);
      expect(plan.remove, ['cloudstream-addon://C']);
    });

    test('extensions the add-on lost are installed again from the saved list', () {
      final saved = [
        repo('r1', [('A', true), ('B', false), ('C', true)]),
        repo('r2', [('D', true)]),
      ];
      final remote = [
        repo('r1', [('A', true), ('B', false), ('C', false)]),
      ];
      expect(CloudStreamAddonSync.toReinstall(saved, remote), [('r1', 'C')]);
    });

    test('paused extensions count the installed ones while the add-on is away', () {
      final repos = [repo('r', [('A', true), ('B', false), ('C', true)])];
      expect(pausedExtensions(installed: true, connected: true, repos: repos), 0);
      expect(pausedExtensions(installed: true, connected: false, repos: repos), 2);
      expect(pausedExtensions(installed: false, connected: false, repos: repos), 2);
    });

    test('the URL registry answers the current address of a key', () {
      final urls = CloudStreamUrls()..set({'cloudstream-addon://A': 'http://127.0.0.1:9/t/x/A/manifest.json'});
      expect(urls.get('cloudstream-addon://A'), 'http://127.0.0.1:9/t/x/A/manifest.json');
      urls.set(const {});
      expect(urls.get('cloudstream-addon://A'), isNull);
    });
  });
}
