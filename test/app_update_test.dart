@TestOn('vm')
library;

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:strait_sdk/src/core.dart' show pendingUpdateLinkDue, replyAppUpdate, updateLinkTtlMs, updateRequired;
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

const now0 = 1800000000000;

class Launch {
  final events = <LinkEvent>[];
  final prompts = <UpdateRequired>[];
  final calls = <(String, Map<String, dynamic>?)>[];
  late final StraitLinks links;
  final MemoryStore storage;
  Launch({
    String platform = 'android',
    String? appVersion,
    required Map<String, dynamic> Function(String path) reply,
    bool hook = true,
    bool firstLaunchDone = true,
    String? referrer,
    MemoryStore? storage,
    int now = now0,
    bool waitForConsent = false,
  }) : storage = storage ?? (MemoryStore()..data.addAll(firstLaunchDone ? {'strait.deferredChecked': '1'} : {})) {
    links = StraitLinks(
      publishableKey: 'st_pub_test_x',
      endpoint: 'https://acme.strait.link',
      platform: platform,
      deviceFields: () => device,
      storage: this.storage,
      client: MockClient((req) async {
        calls.add((req.url.path, req.body.isEmpty ? null : jsonDecode(req.body) as Map<String, dynamic>?));
        return http.Response(jsonEncode(reply(req.url.path)), 200);
      }),
      now: () => now,
      appVersion: appVersion,
      installReferrer: () async => referrer,
      onUpdateRequired: hook ? prompts.add : null,
      waitForConsent: waitForConsent,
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
    test('too old: the link is not on onLink; the hook runs for every withheld link (L43-2)', () async {
      final l = Launch(appVersion: '3.9', reply: (_) => resolved({'appUpdate': update}));
      await l.run([link, link]);
      expect(l.events, isEmpty);
      expect(l.prompts, hasLength(2));
      final i = l.prompts.first;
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
      expect(l.storage.data[keptKey] ?? '', ''); // off: the link is not kept (F43-1)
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

  // ── F43-1: "Strait keeps the link for a day" (book frame J15, contract B30) ──
  group('pendingUpdateLinkDue (pure)', () {
    final s = kept('https://shop.example/p/1', now0, '3.10');
    test('due when new enough inside 24 h', () {
      expect(updateLinkTtlMs, 86400000);
      expect(pendingUpdateLinkDue(s, '3.10', now0), 'https://shop.example/p/1');
      expect(pendingUpdateLinkDue(s, '3.10.0', now0 + updateLinkTtlMs - 1), 'https://shop.example/p/1');
      expect(pendingUpdateLinkDue(s, '4', now0 + 1), 'https://shop.example/p/1');
    });
    test('null when still too old, expired, clock moved back or invalid', () {
      expect(pendingUpdateLinkDue(s, '3.9.9', now0 + 1), isNull);
      expect(pendingUpdateLinkDue(s, null, now0 + 1), isNull);
      expect(pendingUpdateLinkDue(s, '3.10', now0 + updateLinkTtlMs), isNull);
      expect(pendingUpdateLinkDue(s, '3.10', now0 - 1), isNull);
      for (final bad in [null, '', '{', 'null', '[]', kept('', now0, '3.10'),
        jsonEncode({'url': 'u', 'at': '$now0', 'minVersion': '3'}), jsonEncode({'url': 'u', 'minVersion': '3'}),
        jsonEncode({'url': 'u', 'at': now0})]) {
        expect(pendingUpdateLinkDue(bad, '9', now0 + 1), isNull, reason: '$bad');
      }
    });
  });

  group('the update gate keeps the link for a day (F43-1)', () {
    Map<String, dynamic> tooOld(String _) => resolved({'appUpdate': update});
    Map<String, dynamic> keptValue(MemoryStore s) => jsonDecode(s.data[keptKey]!) as Map<String, dynamic>;

    test('keeps the withheld link; a later withheld link replaces it (the newest tap wins)', () async {
      var dest = 'https://shop.example/p/1';
      final l = Launch(appVersion: '3.9', reply: (_) => resolved({'longUrl': dest, 'appUpdate': update}));
      await l.run([]);
      await l.links.handleUrl(link);
      await settle();
      expect(keptValue(l.storage), {'url': 'https://shop.example/p/1', 'at': now0, 'minVersion': '3.10'});
      dest = 'https://shop.example/p/9';
      await l.links.handleUrl(link);
      await settle();
      expect(keptValue(l.storage), {'url': 'https://shop.example/p/9', 'at': now0, 'minVersion': '3.10'});
    });

    test('no hook set (debug line only): the link is kept too', () async {
      final l = Launch(appVersion: '3.9', hook: false, reply: tooOld);
      await l.run([link]);
      expect(keptValue(l.storage)['url'], 'https://shop.example/p/1');
    });

    test('after the update, the next start delivers it once, as a direct open, before any other link', () async {
      final store = MemoryStore()..data['strait.deferredChecked'] = '1';
      await Launch(appVersion: '3.9', reply: tooOld, storage: store).run([link]);
      final next = Launch(appVersion: '3.10', reply: tooOld, storage: store, now: now0 + 60000);
      await next.run([]);
      expect(next.events.map((e) => [e.kind, e.matched, e.url]), [
        [LinkKind.direct, true, 'https://shop.example/p/1']
      ]);
      expect(store.data[keptKey], '');
      final opens = next.calls.where((c) => c.$1 == '/v1/open').map((c) => [c.$2?['kind'], c.$2?['url']]);
      expect(opens, [
        ['direct', 'https://shop.example/p/1']
      ]);
      final again = Launch(appVersion: '3.10', reply: tooOld, storage: store, now: now0 + 120000);
      await again.run([]);
      expect(again.events, isEmpty);
    });

    test('a failed clear delivers nothing', () async {
      final store = FailingSetStore()..data['strait.deferredChecked'] = '1';
      store.data[keptKey] = kept('https://shop.example/p/1', now0, '3.10');
      final next = Launch(appVersion: '3.10', reply: tooOld, storage: store, now: now0 + 1000);
      await next.run([]);
      expect(next.events, isEmpty);
    });

    test('still too old on the next start: nothing delivered, the link stays (inside 24 h)', () async {
      final store = MemoryStore()..data['strait.deferredChecked'] = '1';
      store.data[keptKey] = kept('https://shop.example/p/1', now0, '3.10');
      final next = Launch(appVersion: '3.9.5', reply: tooOld, storage: store, now: now0 + 1000);
      await next.run([]);
      expect(next.events, isEmpty);
      expect(store.data[keptKey], kept('https://shop.example/p/1', now0, '3.10'));
    });

    test('expired (24 h) or invalid: cleared, nothing delivered', () async {
      for (final value in [kept('https://shop.example/p/1', now0 - updateLinkTtlMs, '3.10'), '{oops', kept('', now0, '3.10')]) {
        final store = MemoryStore()..data['strait.deferredChecked'] = '1';
        store.data[keptKey] = value;
        final next = Launch(appVersion: '4', reply: tooOld, storage: store);
        await next.run([]);
        expect(next.events, isEmpty);
        expect(store.data[keptKey], '', reason: value);
      }
    });

    test('L43-2: a later gated link calls the hook again and replaces the kept link; a link that needs no update is delivered', () async {
      Map<String, dynamic> answer = resolved({'appUpdate': update});
      final l = Launch(appVersion: '3.9', reply: (_) => answer);
      await l.run([]);
      await l.links.handleUrl(link);
      answer = resolved({'longUrl': 'https://shop.example/p/2', 'appUpdate': update});
      await l.links.handleUrl(link);
      await settle();
      expect(l.prompts.map((p) => p.url), ['https://shop.example/p/1', 'https://shop.example/p/2']);
      expect(keptValue(l.storage)['url'], 'https://shop.example/p/2');
      answer = resolved({'longUrl': 'https://shop.example/p/3'});
      await l.links.handleUrl(link);
      await settle();
      expect(l.events.map((e) => e.url), ['https://shop.example/p/3']);
    });

    test('off: setEnabled(false) clears it; waitForConsent pending keeps and delivers nothing', () async {
      final a = Launch(appVersion: '3.9', reply: tooOld);
      await a.run([link]);
      expect(a.storage.data[keptKey], isNotEmpty);
      await a.links.setEnabled(false);
      expect(a.storage.data[keptKey], '');

      final s2 = MemoryStore()..data['strait.deferredChecked'] = '1';
      s2.data[keptKey] = kept('https://shop.example/p/1', now0, '3.10');
      final b = Launch(appVersion: '3.10', reply: tooOld, storage: s2, waitForConsent: true);
      await b.run([]);
      expect(b.events, isEmpty);
      expect(s2.data[keptKey], kept('https://shop.example/p/1', now0, '3.10'));

      final c = Launch(appVersion: '3.9', reply: tooOld, waitForConsent: true);
      await c.run([link]);
      expect(c.prompts, hasLength(1));
      expect(c.storage.data.containsKey(keptKey), isFalse);
    });
  });
}

const keptKey = 'strait.pendingUpdateLink';
String kept(String url, int at, String minVersion) => jsonEncode({'url': url, 'at': at, 'minVersion': minVersion});

/// Reads work; writing the kept link fails (the clear before delivery).
class FailingSetStore extends MemoryStore {
  @override
  Future<void> set(String key, String value) async {
    if (key == keptKey) throw StateError('disk full');
    data[key] = value;
  }
}
