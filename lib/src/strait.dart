import 'dart:convert';
import 'package:http/http.dart' as http;

import 'client.dart' show KeyValueStore;
import 'core.dart';

/// Coarse, privacy-clean device fields the server hashes into a match signature.
/// (The server adds the IP it observes; the client never sends one.)
class DeviceFields {
  final int screenWidth;
  final num pixelRatio;
  final String language;
  final String timezone;

  const DeviceFields({
    required this.screenWidth,
    required this.pixelRatio,
    required this.language,
    required this.timezone,
  });

  Map<String, dynamic> toJson() => {
        'screenWidth': screenWidth,
        'pixelRatio': pixelRatio,
        'language': language,
        'timezone': timezone,
      };
}

class MatchResult {
  final bool matched;
  final String? longUrl;
  final String? linkId;

  /// install_referrer | exact_ext | exact_core | none
  final String matchMethod;

  /// When matched and the tap carried a referral code (preview, contract B21).
  final String? referralCode;

  const MatchResult({
    required this.matched,
    required this.matchMethod,
    this.longUrl,
    this.linkId,
    this.referralCode,
  });

  static const none = MatchResult(matched: false, matchMethod: 'none');

  factory MatchResult.fromJson(Map<String, dynamic> j) => MatchResult(
        matched: j['matched'] == true,
        matchMethod: (j['matchMethod'] as String?) ?? 'none',
        longUrl: j['longUrl'] as String?,
        linkId: j['linkId'] as String?,
        referralCode: j['matched'] == true ? replyReferralCode(j['referralCode']) : null,
      );
}

/// Resolve the deferred deep link this device clicked before installing.
///   • Android with a `strait_link` install referrer → /v1/referrer (exact).
///   • otherwise → /v1/match (fingerprint).
/// [publishableKey] is your workspace publishable key (`st_pub_live_…` or
/// `st_pub_test_…`) from Dashboard → Setup → Your keys. It is safe to ship in apps;
/// never pass your secret key (`st_live_…`).
/// Never throws; returns [MatchResult.none] on any error.
/// [storage]: the one you give [StraitLinks], so its opt-out switch (`setEnabled(false)`, kept as
/// `strait.enabled`) is honoured here too: while off this sends nothing (no install) and returns
/// [MatchResult.none]. Left out, the switch can't be read and the check runs.
/// [appVersion]: your app's version (as for [StraitLinks]); sent with `sdkVersion` (td2-23).
/// [waitForConsent]: as for [StraitLinks]: no answer stored yet = nothing is sent (B31).
Future<MatchResult> resolveDeferredLink({
  required String publishableKey,
  required String endpoint,
  required String platform,
  required DeviceFields device,
  String? installReferrer,
  http.Client? client,
  KeyValueStore? storage,
  String? appVersion,
  bool waitForConsent = false,
}) async {
  // Opted out (ADR 0001): no referrer or match call. Unreadable storage = the default, as in StraitLinks:
  // on, or off until consent with waitForConsent (B31).
  String? enabled;
  try {
    enabled = await storage?.get('strait.enabled');
  } catch (_) {}
  if (enabled == '0' || (enabled == null && waitForConsent)) return MatchResult.none;
  final ownsClient = client == null;
  final c = client ?? http.Client();
  final base = endpoint.replaceAll(RegExp(r'/+$'), '');

  Future<MatchResult> post(String path, Map<String, dynamic> body) async {
    try {
      final res = await c.post(
        Uri.parse('$base$path'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );
      if (res.statusCode < 200 || res.statusCode >= 300) return MatchResult.none;
      return MatchResult.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
    } catch (_) {
      return MatchResult.none;
    }
  }

  // B26: the raw Play referrer rides on both calls (each records the install), so the install keeps its campaign.
  final raw = platform == 'android' ? installReferrerField(installReferrer) : null;
  try {
    if (platform == 'android') {
      final linkId = parseStraitLink(installReferrer);
      if (linkId != null) {
        final r = await post('/v1/referrer', {
          'publishableKey': publishableKey,
          'linkId': linkId,
          'platform': platform,
          ...versionFields(appVersion),
          if (raw != null) 'installReferrer': raw,
        });
        if (r.matched) return r;
      }
    }
    return await post('/v1/match', {
      'publishableKey': publishableKey,
      'platform': platform,
      ...device.toJson(),
      ...versionFields(appVersion),
      if (raw != null) 'installReferrer': raw,
    });
  } finally {
    if (ownsClient) c.close();
  }
}
