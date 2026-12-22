import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:strait_sdk/strait_sdk.dart';
import 'package:strait_sdk/src/core.dart' show installTapValue, pushTokenDue, pushTokenValue;
import 'package:test/test.dart';

// Contract B33 (shared-spec ADR 0017, engine ADR 0271): setPushToken for uninstall tracking.
// Port of sdk-react-native/test/push-token.test.ts.

const day = 86400000;
const t0 = 1800000000000;
const tap = '7b0c6a7e-3d1f-4b7a-9c2e-1f0a2b3c4d5e';
const token = 'fcm_token_aaaaaaaaaaaaaaaaaaaa:APA91b';
const device = DeviceFields(screenWidth: 411, pixelRatio: 2.625, language: 'en', timezone: 'Asia/Kolkata');

class Rig {
  Rig({this.platform = 'android', this.status = 202}) {
    links = StraitLinks(
      publishableKey: 'st_pub_test_x',
      endpoint: 'https://acme.strait.link',
      platform: platform,
      deviceFields: () => device,
      storage: store,
      client: MockClient((req) async {
        if (req.url.path == '/v1/push-token') pushes.add(jsonDecode(req.body) as Map<String, dynamic>);
        return http.Response(jsonEncode({'ok': true, 'recorded': true}), req.url.path == '/v1/push-token' ? status : 202);
      }),
      now: () => now,
      appVersion: '2.1.0',
    );
  }
  final String platform;
  final int status;
  int now = t0;
  final store = MemoryStore();
  final pushes = <Map<String, dynamic>>[];
  late final StraitLinks links;
}

void main() {
  group('setPushToken (B33)', () {
    test('sends the token with the install tap and versions, once; again after 24 h; a new token carries the old one', () async {
      final r = Rig();
      r.store.data['strait.installTap'] = installTapValue(tap, t0 - day);
      await r.links.setPushToken(token);
      await r.links.setPushToken(token);
      expect(r.pushes, hasLength(1));
      expect(r.pushes[0], containsPair('token', token));
      expect(r.pushes[0], containsPair('platform', 'android'));
      expect(r.pushes[0], containsPair('clickId', tap));
      expect(r.pushes[0], containsPair('appVersion', '2.1.0'));
      expect(r.pushes[0].containsKey('previousToken'), isFalse);
      expect(jsonDecode(r.store.data['strait.pushToken']!), {'token': token, 'at': t0});
      r.now += day - 1;
      await r.links.setPushToken(token);
      expect(r.pushes, hasLength(1));
      r.now += 1;
      await r.links.setPushToken(token);
      expect(r.pushes, hasLength(2));
      await r.links.setPushToken('fcm_token_bbbbbbbbbbbbbbbbbbbb:APA91b');
      expect(r.pushes[2], containsPair('previousToken', token));
    });

    test('a failed send is not remembered (the next call retries); no install tap = no clickId', () async {
      final r = Rig(status: 503);
      await r.links.setPushToken(token);
      await r.links.setPushToken(token);
      expect(r.pushes, hasLength(2));
      expect(r.pushes[0].containsKey('clickId'), isFalse);
      expect(r.store.data['strait.pushToken'], isNull);
    });

    test('switched off: nothing is sent; switching off forgets a sent token once (engine and storage)', () async {
      final r = Rig(platform: 'ios');
      final apns = 'a' * 64;
      await r.links.setPushToken(apns);
      await r.links.setEnabled(false);
      expect(r.pushes[1], {'publishableKey': 'st_pub_test_x', 'platform': 'ios', 'token': apns, 'forget': true});
      expect(r.store.data['strait.pushToken'], '');
      await r.links.setPushToken(apns);
      await r.links.setEnabled(false);
      expect(r.pushes, hasLength(2));
    });

    test('blank tokens and other platforms send nothing', () async {
      final other = Rig(platform: 'other');
      await other.links.setPushToken(token);
      final blank = Rig();
      await blank.links.setPushToken('  ');
      expect([...other.pushes, ...blank.pushes], isEmpty);
    });

    test('pushTokenDue and isUninstallCheck', () {
      expect(pushTokenDue(null, token, t0), (send: true, previousToken: null));
      expect(pushTokenDue('not json', token, t0), (send: true, previousToken: null));
      expect(pushTokenDue(pushTokenValue(token, t0), token, t0 + 1).send, isFalse);
      expect(pushTokenDue(pushTokenValue(token, t0), token, t0 - 1).send, isTrue);
      expect(pushTokenDue(pushTokenValue('old_token_000000000000', t0), token, t0), (send: true, previousToken: 'old_token_000000000000'));
      expect(isUninstallCheck({'strait_uninstall_check': '1'}), isTrue);
      expect(isUninstallCheck({'title': 'Sale'}), isFalse);
      expect(isUninstallCheck(null), isFalse);
      expect(uninstallCheckKey, 'strait_uninstall_check');
    });
  });
}
