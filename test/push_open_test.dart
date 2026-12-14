import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:strait_sdk/strait_sdk.dart';
import 'package:test/test.dart';

// B32 (shared-spec ADR 0016, engine ADR 0270): handlePushOpen(url) routes like any link and reports the
// open with route 'push' through the same endpoints. Port of sdk-react-native/test/push-open.test.ts.

const onWeb = bool.fromEnvironment('dart.library.js_interop');
const device = DeviceFields(screenWidth: 411, pixelRatio: 2.625, language: 'en', timezone: 'Asia/Kolkata');
const click = '0f8fad5b-d9cb-469f-a165-70867728950e';

class Engine {
  Engine(this.reply);
  final http.Response Function(String path) reply;
  final calls = <({String path, Map<String, dynamic> body})>[];
  late final http.Client client = MockClient((req) async {
    calls.add((path: req.url.path, body: req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>));
    return reply(req.url.path);
  });
}

StraitLinks make(Engine e, MemoryStore s) => StraitLinks(
      publishableKey: 'st_pub_test_x',
      endpoint: 'https://acme.strait.link',
      platform: 'android',
      deviceFields: () => device,
      storage: s,
      client: e.client,
      now: () => 1800000000000,
    );

MemoryStore notFirstLaunch() => MemoryStore()..data['strait.deferredChecked'] = '1';

Future<void> settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('handlePushOpen (B32)', () {
    test('a short link: /v1/resolve carries route push; the event says push and routes', () async {
      final e = Engine((_) => http.Response(
          jsonEncode({'matched': true, 'longUrl': 'https://shop.example/p/42', 'linkId': 'lnk_42', 'recorded': true, 'clickId': click}), 200));
      final links = make(e, notFirstLaunch());
      await links.start();
      final ev = await links.handlePushOpen('https://acme.strait.link/sale?utm_source=push', launched: true);
      expect(ev.route, LinkRoute.push);
      expect(ev.appState, AppStateAtLink.closed);
      if (onWeb) return; // web: a short link is only looked up (F2)
      expect(ev.matched, isTrue);
      expect(ev.path, '/p/42');
      final resolve = e.calls.firstWhere((c) => c.path == '/v1/resolve');
      expect(resolve.body['route'], 'push');
      expect(resolve.body['appState'], 'closed');
    });

    test('a link with its own destination: /v1/open with route push and the tap id', () async {
      final e = Engine((_) => http.Response(jsonEncode({'ok': true}), 202));
      final links = make(e, notFirstLaunch());
      await links.start();
      final ev = await links.handlePushOpen('acme://product/42?strait_click=$click');
      expect(ev.route, LinkRoute.push);
      expect(ev.matched, isTrue);
      await settle();
      final open = e.calls.firstWhere((c) => c.path == '/v1/open');
      expect(open.body['route'], 'push');
      expect(open.body['clickId'], click);
    });

    test('a failed short-link report is queued and retried as push', () async {
      var up = false;
      final e = Engine((_) => up ? http.Response(jsonEncode({'ok': true}), 202) : http.Response('{}', 503));
      final links = make(e, notFirstLaunch());
      await links.start();
      await links.handlePushOpen('https://acme.strait.link/sale');
      await settle();
      if (onWeb) return;
      expect(await links.pendingOpenReports(), 1);
      up = true;
      await links.flushOpenReports();
      expect(e.calls.lastWhere((c) => c.path == '/v1/open').body['route'], 'push');
    });

    test('switched off: nothing recorded, the short link routes through /v1/lookup', () async {
      final e = Engine((p) => p == '/v1/lookup'
          ? http.Response(jsonEncode({'matched': true, 'longUrl': 'https://shop.example/p/42', 'linkId': 'lnk_42'}), 200)
          : http.Response('{}', 202));
      final links = make(e, notFirstLaunch());
      await links.setEnabled(false);
      await links.start();
      final ev = await links.handlePushOpen('https://acme.strait.link/sale');
      expect(ev.route, LinkRoute.push);
      expect(ev.matched, isTrue);
      expect(e.calls.map((c) => c.path), ['/v1/lookup']);
    });

    test('handleUrl is unchanged: app_link, no route field on /v1/resolve', () async {
      final e = Engine((_) => http.Response(jsonEncode({'matched': true, 'longUrl': 'https://shop.example/p/42', 'recorded': true}), 200));
      final links = make(e, notFirstLaunch());
      await links.start();
      final ev = await links.handleUrl('https://acme.strait.link/sale');
      expect(ev.route, LinkRoute.appLink);
      if (onWeb) return;
      expect(e.calls.firstWhere((c) => c.path == '/v1/resolve').body.containsKey('route'), isFalse);
    });
  });
}
