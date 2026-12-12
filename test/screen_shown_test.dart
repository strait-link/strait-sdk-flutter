@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:strait_sdk/src/core.dart' show screenNote, screenWindowMs;
import 'package:strait_sdk/strait_sdk.dart';
import 'package:test/test.dart';

// B29 (shared-spec ADR 0013): the app confirms the screen it opened for the last link open, once, within 30 s.
// Port of sdk-react-native/test/screen-shown.test.ts. Web: not applicable (B23), so these run on the VM.

const t0 = 1800000000000;
const click = '3f2a9c1e-7b4d-4e8a-9c0f-1a2b3c4d5e6f';
const direct = 'straitlink://shop.example/p/1';
const device = DeviceFields(screenWidth: 411, pixelRatio: 2.625, language: 'en', timezone: 'Asia/Kolkata');
const noteKeys = {'publishableKey', 'openId', 'kind', 'screen', 'platform', 'at', 'appVersion', 'sdkVersion'};

/// A reply per path, or null = no answer (offline).
typedef Reply = http.Response? Function(String path);

http.Response? ok(String path) => switch (path) {
      '/v1/match' => http.Response(jsonEncode({'matched': false}), 200),
      '/v1/resolve' => http.Response(
          jsonEncode({'matched': true, 'recorded': true, 'longUrl': 'https://shop.example/p/1', 'clickId': click}), 200),
      _ => http.Response(jsonEncode({'ok': true}), 202),
    };

class Engine {
  Reply reply;
  final sent = <({String path, Map<String, dynamic> body})>[];
  /// While set, the answer to an open (/v1/resolve, or /v1/open that is not a note) waits for it.
  Completer<void>? hold;
  Engine([this.reply = ok]);
  late final http.Client client = MockClient((req) async {
    final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
    sent.add((path: req.url.path, body: body));
    if (hold != null && (req.url.path == '/v1/resolve' || req.url.path == '/v1/open') && body['kind'] != 'screen') {
      await hold!.future;
    }
    final r = reply(req.url.path);
    if (r == null) throw http.ClientException('Network request failed');
    return r;
  });
  List<Map<String, dynamic>> get screens => [for (final s in sent) if (s.body['kind'] == 'screen') s.body];
}

class H {
  final Engine engine;
  final MemoryStore store;
  int t = t0;
  late final StraitLinks links;
  H({Engine? engine, MemoryStore? store, bool wait = false, Future<String?> Function()? referrer})
      : engine = engine ?? Engine(),
        store = store ?? MemoryStore() {
    links = StraitLinks(
      publishableKey: 'st_pub_test_x',
      endpoint: 'https://acme.strait.link',
      platform: 'android',
      deviceFields: () => device,
      storage: this.store,
      client: this.engine.client,
      now: () => t,
      deviceClass: () => 'phone',
      appVersion: '2.1.0',
      waitForConsent: wait,
      installReferrer: referrer,
    );
  }
  List<Map<String, dynamic>> get queue =>
      (jsonDecode(store.data['strait.pendingOpens'] ?? '[]') as List).cast<Map<String, dynamic>>();
}

Future<void> settle() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('screenNote (pure): a valid name inside the window gives the note, anything else null', () {
    expect(screenWindowMs, 30000);
    expect(screenNote('ProductScreen', 'o-1', t0, t0 + 1200), (openId: 'o-1', screen: 'ProductScreen'));
    expect(screenNote('S' * 64, 'o-1', t0, t0 + screenWindowMs), (openId: 'o-1', screen: 'S' * 64));
    expect(screenNote('ProductScreen', 'o-1', t0, t0 + screenWindowMs + 1), isNull);
    expect(screenNote('ProductScreen', 'o-1', t0, t0 - 1), isNull);
    for (final bad in ['', 'S' * 65, 'Product Screen', ' ProductScreen', 'a@b.co', 'दुकान', 'Shop👟', 'A\n']) {
      expect(screenNote(bad, 'o-1', t0, t0 + 1), isNull, reason: bad);
    }
    expect(screenNote('ProductScreen', null, t0, t0 + 1), isNull);
    expect(screenNote('ProductScreen', '', t0, t0 + 1), isNull);
    expect(screenNote('ProductScreen', 42, t0, t0 + 1), isNull);
    expect(screenNote('ProductScreen', 'o-1', null, t0 + 1), isNull);
    expect(screenNote('ProductScreen', 'o-1', double.nan, t0 + 1), isNull);
    expect(screenNote('ProductScreen', 'o-1', '$t0', t0 + 1), isNull);
  });

  group('screenShown (client)', () {
    test('sends one note for the last link open, with the screen and the open id', () async {
      final h = H();
      await h.links.start(initialUrl: direct);
      await settle();
      h.t = t0 + 1500;
      await h.links.screenShown('ProductScreen');
      expect(h.engine.screens, hasLength(1));
      final n = h.engine.screens.single;
      expect(n.keys.toSet(), noteKeys, reason: 'no url, route, device fields or device class');
      expect(n['publishableKey'], 'st_pub_test_x');
      expect(n['openId'], h.links.events.first.id);
      expect(n['screen'], 'ProductScreen');
      expect(n['platform'], 'android');
      expect(n['at'], t0 + 1500);
      expect(n['appVersion'], '2.1.0');
      expect(n['sdkVersion'], startsWith('flutter/'));
      await h.links.screenShown('ProductScreen'); // second call for the same open: nothing
      await h.links.screenShown('Other');
      expect(h.engine.screens, hasLength(1));
    });

    test('a short link (the resolve is the open report) counts too, and a bad name keeps the open', () async {
      final h = H();
      await h.links.start(initialUrl: 'https://acme.strait.link/sale');
      await settle();
      await h.links.screenShown('Product Screen');
      expect(h.engine.screens, isEmpty);
      await h.links.screenShown('Sale');
      expect(h.engine.screens.map((x) => [x['openId'], x['screen']]), [
        [h.links.events.first.id, 'Sale']
      ]);
    });

    test('a matched deferred open (the install) counts; an unmatched or debug check does not', () async {
      final a = H(engine: Engine((p) => p == '/v1/match'
          ? http.Response(jsonEncode({'matched': true, 'clickId': click, 'longUrl': 'https://shop.example/p/1'}), 200)
          : ok(p)));
      await a.links.start();
      await settle();
      await a.links.screenShown('ProductScreen');
      expect(a.links.events.first.kind, LinkKind.deferred);
      expect(a.engine.screens.map((x) => x['openId']), [a.links.events.first.id]);
      await a.links.checkDeferred(); // the debug re-check records nothing: never a link open
      await a.links.screenShown('ProductScreen');
      expect(a.engine.screens, hasLength(1));

      final b = H();
      await b.links.start();
      await settle();
      await b.links.screenShown('Home');
      expect(b.engine.screens, isEmpty);
    });

    test('a matched Play install referrer counts', () async {
      final h = H(
        engine: Engine((p) => p == '/v1/referrer'
            ? http.Response(jsonEncode({'matched': true, 'clickId': click, 'longUrl': 'https://shop.example/p/1'}), 200)
            : ok(p)),
        referrer: () async => 'strait_link=lnk_1&strait_click=$click',
      );
      await h.links.start();
      await settle();
      h.t += 2000;
      await h.links.screenShown('ProductScreen');
      expect(h.links.events.first.route, LinkRoute.installReferrer);
      expect(h.engine.screens.map((x) => x['openId']), [h.links.events.first.id]);
    });

    test('nothing after the 30 s window, nothing with no link open', () async {
      final a = H();
      await a.links.start();
      await settle();
      await a.links.screenShown('Home');
      final b = H();
      await b.links.start(initialUrl: direct);
      await settle();
      b.t = t0 + screenWindowMs + 1;
      await b.links.screenShown('ProductScreen');
      expect([...a.engine.screens, ...b.engine.screens], isEmpty);
    });

    test('a new link open replaces the old one', () async {
      final h = H();
      await h.links.start(initialUrl: direct);
      await settle();
      h.t = t0 + 5000;
      await h.links.handleUrl('straitlink://shop.example/p/2');
      await settle();
      await h.links.screenShown('ProductScreen');
      expect(h.links.events, hasLength(2));
      expect(h.engine.screens.map((x) => x['openId']), [h.links.events[1].id]);
    });

    test('no answer: queued as its own entry (the open stays), flushed later; 400 ends it', () async {
      var offline = true;
      final h = H(engine: Engine((p) => offline && p == '/v1/open' ? null : ok(p)));
      await h.links.start(initialUrl: direct);
      await settle();
      await h.links.screenShown('ProductScreen');
      await settle();
      final id = h.links.events.first.id;
      expect(h.queue.map((q) => [q['openId'], q['kind']]), [
        [id, 'direct'],
        [id, 'screen']
      ]);
      expect(h.queue[1].keys.toSet(), {'type', ...noteKeys.difference({'publishableKey'})});
      expect(h.queue[1]['type'], 'screen');
      expect(h.queue[1]['at'], t0);
      offline = false;
      await h.links.flushOpenReports();
      expect(h.queue, isEmpty);
      final sent = h.engine.screens.last;
      expect(sent.keys.toSet(), noteKeys);
      expect(sent['openId'], id);

      // An engine without ADR 0129 answers 400: done, nothing queued.
      final old = H(engine: Engine((p) => p == '/v1/open' ? http.Response(jsonEncode({'error': 'invalid_kind'}), 400) : ok(p)));
      await old.links.start(initialUrl: direct);
      await settle();
      await old.links.screenShown('ProductScreen');
      await settle();
      expect(old.engine.screens, hasLength(1));
      expect(old.queue.where((q) => q['kind'] == 'screen'), isEmpty);
    });

    group('never ahead of its open (R1, ADR 0013)', () {
      test('open queued offline: the note is not sent, it waits in the queue behind the open', () async {
        final h = H(engine: Engine((p) => p == '/v1/open' ? null : ok(p)));
        await h.links.start(initialUrl: direct);
        await settle();
        final opens = h.engine.sent.where((s) => s.path == '/v1/open').length;
        await h.links.screenShown('ProductScreen');
        await settle();
        expect(h.engine.screens, isEmpty, reason: 'no kind:screen request while its open is queued');
        expect(h.engine.sent.where((s) => s.path == '/v1/open').length, opens);
        final id = h.links.events.first.id;
        expect(h.queue.map((q) => [q['openId'], q['kind']]), [
          [id, 'direct'],
          [id, 'screen']
        ]);
      });

      test('flush with the engine back: the open goes first, then the note; both leave the queue', () async {
        var offline = true;
        final h = H(engine: Engine((p) => offline && p == '/v1/open' ? null : ok(p)));
        await h.links.start(initialUrl: direct);
        await settle();
        await h.links.screenShown('ProductScreen');
        await settle();
        offline = false;
        final from = h.engine.sent.length;
        await h.links.flushOpenReports();
        final id = h.links.events.first.id;
        expect(h.engine.sent.skip(from).map((s) => [s.body['openId'], s.body['kind']]), [
          [id, 'direct'],
          [id, 'screen']
        ]);
        expect(h.queue, isEmpty);
      });

      test('flush where the open fails again (5xx): the note is not sent and stays', () async {
        var openReply = (Map<String, dynamic> b) => null as http.Response?;
        late final Engine engine;
        engine = Engine((p) => p == '/v1/open' ? openReply(engine.sent.last.body) : ok(p));
        final h = H(engine: engine);
        await h.links.start(initialUrl: direct);
        await settle();
        await h.links.screenShown('ProductScreen');
        await settle();
        openReply = (b) => b['kind'] == 'screen' ? http.Response('{}', 202) : http.Response('{}', 503);
        await h.links.flushOpenReports();
        expect(h.engine.screens, isEmpty);
        expect(h.queue.map((q) => q['kind']), ['direct', 'screen']);
      });

      test('a note whose open is queued after it is still held back on flush', () async {
        final h = H();
        final id = 'o-1';
        h.store.data['strait.pendingOpens'] = jsonEncode([
          {'type': 'screen', 'openId': id, 'kind': 'screen', 'screen': 'S', 'platform': 'android', 'at': t0},
          {'openId': id, 'kind': 'direct', 'route': 'app_link', 'appState': 'cold', 'platform': 'android', 'matched': true, 'firstLaunch': false, 'at': t0},
        ]);
        h.engine.reply = (p) => p == '/v1/open' ? http.Response('{}', 503) : ok(p);
        await h.links.flushOpenReports();
        expect(h.engine.screens, isEmpty);
      });

      test('open sent fine: the note is sent at once', () async {
        final h = H();
        await h.links.start(initialUrl: direct);
        await settle();
        await h.links.screenShown('ProductScreen');
        expect(h.engine.screens, hasLength(1));
        expect(h.queue, isEmpty);
      });

      // R1 second pass: the open is pending until the engine answers it, so also while its send is in flight.
      Future<H> inFlight() async {
        final h = H();
        h.engine.hold = Completer<void>();
        await h.links.start(initialUrl: direct);
        await settle();
        unawaited(h.links.screenShown('ProductScreen'));
        await settle();
        expect(h.engine.screens, isEmpty, reason: 'no kind:screen request while its open is in flight');
        return h;
      }

      test('open in flight, then answered 2xx: the note goes right after it', () async {
        final h = await inFlight();
        h.engine.hold!.complete();
        await settle();
        final id = h.links.events.first.id;
        expect(h.engine.sent.where((s) => s.path == '/v1/open').map((s) => [s.body['openId'], s.body['kind']]), [
          [id, 'direct'],
          [id, 'screen']
        ]);
        expect(h.queue, isEmpty);
      });

      test('open in flight, then 5xx: the note is not sent, the queue holds the open then the note', () async {
        final h = await inFlight();
        h.engine.reply = (p) => p == '/v1/open' ? http.Response('{}', 503) : ok(p);
        h.engine.hold!.complete();
        await settle();
        expect(h.engine.screens, isEmpty);
        expect(h.queue.map((q) => q['kind']), ['direct', 'screen']);
      });

      test('open in flight, then 4xx (done): the note may go', () async {
        final h = await inFlight();
        h.engine.reply = (p) => p == '/v1/open' ? http.Response('{}', 400) : ok(p);
        h.engine.hold!.complete();
        await settle();
        expect(h.engine.screens, hasLength(1));
      });

      test('short link: a note made while the resolve (the open report) is out waits for its answer', () async {
        final h = H();
        await h.links.start();
        await settle();
        h.engine.hold = Completer<void>();
        unawaited(h.links.handleUrl('https://acme.strait.link/sale'));
        await settle();
        unawaited(h.links.screenShown('Sale'));
        await settle();
        expect(h.engine.screens, isEmpty);
        h.engine.hold!.complete();
        await settle();
        expect(h.engine.screens, hasLength(1));
        expect(h.engine.sent.indexWhere((s) => s.path == '/v1/resolve'),
            lessThan(h.engine.sent.indexWhere((s) => s.body['kind'] == 'screen')));
      });
    });

    test('off or waiting for consent: nothing sent or kept, even after switching on', () async {
      final a = H(wait: true);
      await a.links.start(initialUrl: direct);
      await settle();
      await a.links.screenShown('ProductScreen');
      await a.links.setEnabled(true);
      await a.links.screenShown('ProductScreen'); // the open came while pending: no link open was reported
      await settle();
      expect(a.engine.screens, isEmpty);

      final b = H();
      await b.links.start(initialUrl: direct);
      await settle();
      await b.links.setEnabled(false);
      await b.links.screenShown('ProductScreen');
      await b.links.setEnabled(true);
      await b.links.screenShown('ProductScreen'); // opting out forgot the open
      await settle();
      expect(b.engine.screens, isEmpty);
      expect(b.store.data['strait.pendingOpens'] ?? '[]', isNot(contains('screen')));
    });

    test('never throws', () async {
      final h = H(engine: Engine((_) => throw StateError('boom')));
      await h.links.start(initialUrl: direct);
      await settle();
      await h.links.screenShown('ProductScreen');
    });
  });
}
