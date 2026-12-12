import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:strait_sdk/strait_sdk.dart';
import 'package:test/test.dart';

// GAP-9 (ADR 0001 amendment 12 Dec 2026): `waitForConsent: true` treats "no stored answer" as off until
// the app calls setEnabled. A stored answer always wins; the option off (default) is today's behaviour.

const onWeb = bool.fromEnvironment('dart.library.js_interop');
const device = DeviceFields(screenWidth: 411, pixelRatio: 2.625, language: 'en', timezone: 'Asia/Kolkata');

class Engine {
  final calls = <String>[];
  late final http.Client client = MockClient((req) async {
    calls.add(req.url.path);
    return http.Response(jsonEncode({'matched': false}), 202);
  });
}

class BrokenStore implements KeyValueStore {
  @override
  Future<String?> get(String key) async => throw StateError('unreadable');
  @override
  Future<void> set(String key, String value) async => throw StateError('unwritable');
}

/// [wait] null = the option left out (today's call site).
StraitLinks make(Engine e, KeyValueStore s, {bool? wait}) => wait == null
    ? StraitLinks(
        publishableKey: 'st_pub_test_x',
        endpoint: 'https://acme.strait.link',
        platform: 'android',
        deviceFields: () => device,
        storage: s,
        client: e.client,
        now: () => 1800000000000,
      )
    : StraitLinks(
        publishableKey: 'st_pub_test_x',
        endpoint: 'https://acme.strait.link',
        platform: 'android',
        deviceFields: () => device,
        storage: s,
        client: e.client,
        now: () => 1800000000000,
        waitForConsent: wait,
      );

Future<void> settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<void> exercise(StraitLinks links) async {
  final urls = StreamController<String>(sync: true);
  await links.start(urls: urls.stream);
  urls.add('acme://product/42');
  await links.trackEvent('purchase', value: 5);
  await links.flushOpenReports();
  await links.checkDeferred();
  await settle();
}

void main() {
  group('waitForConsent', () {
    test('no answer yet: sends nothing, keeps nothing, stores nothing', () async {
      final e = Engine();
      final s = MemoryStore();
      final links = make(e, s, wait: true);
      expect(await links.isEnabled(), isFalse);
      await exercise(links);
      expect(e.calls, isEmpty);
      expect(await links.pendingOpenReports(), 0);
      expect(s.data['strait.lastTap'] ?? '', '');
      expect(s.data['strait.deferredChecked'] ?? '', ''); // the first-launch check is still due
      expect(s.data.containsKey('strait.enabled'), isFalse);
    });

    test('setEnabled(true): stores 1, runs the skipped first-launch check, calls happen', () async {
      final e = Engine();
      final s = MemoryStore();
      final links = make(e, s, wait: true);
      await links.start();
      await settle();
      expect(e.calls, isEmpty);
      await links.setEnabled(true);
      await settle();
      expect(await links.isEnabled(), isTrue);
      expect(s.data['strait.enabled'], '1');
      if (!onWeb) {
        expect(e.calls, contains('/v1/match'));
        expect(s.data['strait.deferredChecked'], '1');
      }
      expect(await links.trackEvent('signup'), isTrue);
      expect(e.calls, contains('/v1/event'));
    });

    test('setEnabled(false): stores 0 and sends nothing', () async {
      final e = Engine();
      final s = MemoryStore();
      final links = make(e, s, wait: true);
      await links.setEnabled(false);
      expect(s.data['strait.enabled'], '0');
      await exercise(links);
      expect(e.calls, isEmpty);
    });

    test('a stored 1 wins over the option', () async {
      final e = Engine();
      final links = make(e, MemoryStore()..data['strait.enabled'] = '1', wait: true);
      expect(await links.isEnabled(), isTrue);
      expect(await links.trackEvent('signup'), isTrue);
      expect(e.calls, contains('/v1/event'));
    });

    test('a stored 0 wins, with and without the option', () async {
      for (final wait in [true, false]) {
        final e = Engine();
        final links = make(e, MemoryStore()..data['strait.enabled'] = '0', wait: wait);
        expect(await links.isEnabled(), isFalse);
        await exercise(links);
        expect(e.calls, isEmpty);
      }
    });

    test('unreadable store with the option = off', () async {
      final e = Engine();
      final links = make(e, BrokenStore(), wait: true);
      expect(await links.isEnabled(), isFalse);
      await exercise(links);
      expect(e.calls, isEmpty);
    });

    test('default unchanged: no answer and an unreadable store both mean on', () async {
      for (final wait in <bool?>[null, false]) {
        final e = Engine();
        final links = make(e, MemoryStore(), wait: wait);
        expect(await links.isEnabled(), isTrue);
        expect(await links.trackEvent('signup'), isTrue);
        expect(e.calls, contains('/v1/event'));
        expect(await make(Engine(), BrokenStore(), wait: wait).isEnabled(), isTrue);
      }
    });
  });
}
