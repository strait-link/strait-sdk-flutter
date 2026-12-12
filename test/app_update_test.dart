@TestOn('vm')
library;

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:strait_sdk/src/core.dart' show replyAppUpdate, updateRequired;
import 'package:strait_sdk/strait_sdk.dart';
import 'package:test/test.dart';

// J15 (engine ADR 0240): a link answer carries `appUpdate.<ios|android> = {minVersion, storeUrl?}` when the
// workspace set a minimum app version. An app older than that gets the update prompt instead of the link.
// Port of sdk-react-native/test/app-update.test.ts.

const link = 'https://acme.strait.link/sale';
const play = 'https://play.google.com/store/apps/details?id=in.hilltopshoes.app';
const update = {
  'android': {'minVersion': '3.10', 'storeUrl': play},
};
const device = DeviceFields(screenWidth: 411, pixelRatio: 2.625, language: 'en', timezone: 'Asia/Kolkata');

Map<String, dynamic> resolved([Map<String, dynamic> extra = const {}]) =>
    {'matched': true, 'recorded': true, 'longUrl': 'https://shop.example/p/1', 'linkId': 'lnk_1', ...extra};

Future<void> settle() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class Launch {
  final events = <LinkEvent>[];
  final prompts = <UpdateRequired>[];
  late final StraitLinks links;
  Launch({
    String platform = 'android',
    String? appVersion,
    required Map<String, dynamic> Function(String path) reply,
    bool hook = true,
    bool firstLaunchDone = true,
    String? referrer,
  }) {
    links = StraitLinks(
      publishableKey: 'st_pub_test_x',
      endpoint: 'https://acme.strait.link',
      platform: platform,
      deviceFields: () => device,
      storage: MemoryStore()..data.addAll(firstLaunchDone ? {'strait.deferredChecked': '1'} : {}),
      client: MockClient((req) async => http.Response(jsonEncode(reply(req.url.path)), 200)),
      now: () => 1800000000000,
      appVersion: appVersion,
      installReferrer: () async => referrer,
      onUpdateRequired: hook ? prompts.add : null,
    );
    links.onLink.listen(events.add);
  }
  Future<void> run(List<String> urls) async {
    await links.start(urls: Stream.fromIterable(urls));
    await settle();
  }
}

void main() {
  group('compareAppVersions (pure)', () {
    test('leading numeric part, segment by segment, missing = 0', () {
      expect(compareAppVersions('3.9', '3.10')! < 0, isTrue);
      expect(compareAppVersions('3.10', '3.9')! > 0, isTrue);
      expect(compareAppVersions('4', '4.0.0'), 0);
      expect(compareAppVersions('4.0.0', '4'), 0);
      expect(compareAppVersions('3.10.1-beta', '3.10.1'), 0);
      expect(compareAppVersions('3.10.1-beta', '3.10.2')! < 0, isTrue);
      expect(compareAppVersions('10.0', '9.99.99')! > 0, isTrue);
      expect(compareAppVersions(' 2.1 ', '2.1'), 0);
      expect(compareAppVersions('2.1 (45)', '2.1.0'), 0);
    });
    test('garbage or a missing version gives null (never "too old")', () {
      for (final bad in ['', 'beta', 'v3.1', '.3', null]) {
        expect(compareAppVersions(bad, '3.0'), isNull);
        expect(compareAppVersions('3.0', bad), isNull);
      }
    });
  });

  group('replyAppUpdate / updateRequired (pure)', () {
    test("picks this OS's entry; malformed = null; a non-https store URL is dropped", () {
      final r = {
        'ios': {'minVersion': '3.10', 'storeUrl': 'https://apps.apple.com/app/id1234567890'},
        'android': {'minVersion': '3.9'},
      };
      expect(replyAppUpdate(r, 'ios'), (minVersion: '3.10', storeUrl: 'https://apps.apple.com/app/id1234567890'));
      expect(replyAppUpdate(r, 'android'), (minVersion: '3.9', storeUrl: null));
      expect(replyAppUpdate(r, 'other'), isNull);
      expect(replyAppUpdate(null, 'ios'), isNull);
      expect(replyAppUpdate('x', 'ios'), isNull);
      expect(replyAppUpdate({'ios': {'minVersion': 3}}, 'ios'), isNull);
      expect(replyAppUpdate({'ios': {'minVersion': 'abc'}}, 'ios'), isNull);
      expect(replyAppUpdate({'android': {'minVersion': '2', 'storeUrl': 'javascript:alert(1)'}}, 'android'),
          (minVersion: '2', storeUrl: null));
    });
    test('too old gives the info; new enough, unknown version or no minimum = null', () {
      final i = updateRequired(update, 'android', '3.9.2', 'https://shop.example/p/1')!;
      expect([i.appVersion, i.minVersion, i.storeUrl, i.url], ['3.9.2', '3.10', play, 'https://shop.example/p/1']);
      expect(updateRequired(update, 'android', '3.10', 'u'), isNull);
      expect(updateRequired(update, 'android', null, 'u'), isNull);
      expect(updateRequired(update, 'android', 'nightly', 'u'), isNull);
      expect(updateRequired(update, 'ios', '1.0', 'u'), isNull);
      expect(updateRequired(null, 'android', '1.0', 'u'), isNull);
    });
  });

  test('updateSheetWords: the book words, per OS, with and without the app name', () {
    final w = updateSheetWords('ios', appName: 'Hilltop Shoes');
    expect(w.title, 'Update the app to see this');
    expect(w.message, 'This page needs a newer Hilltop Shoes app. It takes about a minute.');
    expect(w.update, 'Update in the App Store');
    expect(w.notNow, 'Not now');
    expect(updateSheetWords('android').update, 'Update on Google Play');
    expect(updateSheetWords('android', appName: '  ').message,
        'This page needs a newer version of this app. It takes about a minute.');
  });

  group('the update gate (StraitLinks)', () {
    test('too old: the link is not on onLink; the hook runs once per launch', () async {
      final l = Launch(appVersion: '3.9', reply: (_) => resolved({'appUpdate': update}));
      await l.run([link, link]);
      expect(l.events, isEmpty);
      expect(l.prompts, hasLength(1));
      final i = l.prompts.single;
      expect([i.appVersion, i.minVersion, i.storeUrl, i.url], ['3.9', '3.10', play, 'https://shop.example/p/1']);
    });

    test('no hook: nothing delivered, no throw (the SDK has no navigator: a debug line only)', () async {
      final l = Launch(appVersion: '3.9', hook: false, reply: (_) => resolved({'appUpdate': update}));
      await l.run([link]);
      expect(l.events, isEmpty);
    });

    test('the hook can be set after construction', () async {
      final l = Launch(appVersion: '3.9', hook: false, reply: (_) => resolved({'appUpdate': update}));
      final got = <UpdateRequired>[];
      l.links.onUpdateRequired = got.add;
      await l.run([link]);
      expect(got, hasLength(1));
    });

    test('new enough, no appUpdate, the other OS only, or an unknown app version: onLink as before', () async {
      for (final (v, r) in <(String?, Map<String, dynamic>)>[
        ('3.10', resolved({'appUpdate': update})),
        ('1.0', resolved()),
        ('1.0', resolved({'appUpdate': {'ios': {'minVersion': '9'}}})),
        (null, resolved({'appUpdate': update})),
      ]) {
        final l = Launch(appVersion: v, reply: (_) => r);
        await l.run([link]);
        expect(l.events.map((e) => e.url), ['https://shop.example/p/1']);
        expect(l.prompts, isEmpty);
      }
    });

    test('an unmatched answer is delivered as before', () async {
      final l = Launch(
          appVersion: '1.0',
          reply: (_) => {'matched': false, 'reason': 'not_found', 'recorded': true, 'appUpdate': update});
      await l.run([link]);
      expect(l.events.map((e) => e.reason), ['not_found']);
      expect(l.prompts, isEmpty);
    });

    test('opted out: the /v1/lookup answer is gated too', () async {
      final l = Launch(
          appVersion: '1.0',
          reply: (p) => p == '/v1/lookup'
              ? {'matched': true, 'longUrl': 'https://shop.example/p/1', 'appUpdate': update}
              : resolved());
      await l.links.setEnabled(false);
      await l.run([link]);
      expect(l.events, isEmpty);
      expect(l.prompts, hasLength(1));
    });

    test('deferred: a /v1/referrer (Android) or /v1/match (iPhone) match is gated', () async {
      final a = Launch(
          appVersion: '3.9',
          firstLaunchDone: false,
          referrer: 'strait_link=lnk_1',
          reply: (p) => p == '/v1/referrer'
              ? {'matched': true, 'longUrl': 'https://shop.example/p/2', 'linkId': 'lnk_1', 'appUpdate': update}
              : {'ok': true});
      await a.run([]);
      expect(a.events, isEmpty);
      expect(a.prompts.single.url, 'https://shop.example/p/2');

      final i = Launch(
          platform: 'ios',
          appVersion: '2',
          firstLaunchDone: false,
          reply: (p) => p == '/v1/match'
              ? {'matched': true, 'longUrl': 'https://shop.example/p/3', 'appUpdate': {'ios': {'minVersion': '3'}}}
              : {'ok': true});
      await i.run([]);
      expect(i.events, isEmpty);
      expect([i.prompts.single.minVersion, i.prompts.single.storeUrl], ['3', null]);
    });
  });
}
