<!-- Header: the same in every Strait SDK README (design system v5). -->
<p align="center">
  <a href="https://straitlink.in">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset=".github/assets/strait-lockup-dark.svg">
      <img src=".github/assets/strait-lockup.svg" alt="Strait" width="160" height="53">
    </picture>
  </a>
</p>

<h1 align="center">Strait SDK for Flutter</h1>

<p align="center"><strong>Straight to the screen. On the record.</strong><br>
A tap opens the exact screen, and every link open and install is recorded in your Strait dashboard.</p>

<p align="center">
  <a href="https://github.com/strait-link/strait-sdk-flutter/tags"><img alt="Latest version" src="https://img.shields.io/github/v/tag/strait-link/strait-sdk-flutter?sort=semver&label=version&style=flat-square&labelColor=0F0D0A&color=423B33"></a>
  <a href="https://straitlink.in/platform-status/"><img alt="SDK: Beta" src="https://img.shields.io/badge/SDK-beta-423B33?style=flat-square&labelColor=0F0D0A"></a>
  <a href="https://straitlink.in/iphone-status/"><img alt="iPhone links: live · install matching: live, off by default" src="https://img.shields.io/badge/iPhone%20links-live%20%C2%B7%20install%20matching%3A%20live%2C%20off%20by%20default-423B33?style=flat-square&labelColor=0F0D0A"></a>
  <a href="https://github.com/strait-link/strait-sdk-flutter/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/strait-link/strait-sdk-flutter/ci.yml?branch=main&label=CI&style=flat-square&labelColor=0F0D0A"></a>
  <a href="LICENSE"><img alt="Licence: MIT" src="https://img.shields.io/badge/licence-MIT-423B33?style=flat-square&labelColor=0F0D0A"></a>
</p>

<p align="center">
  <a href="https://straitlink.in/docs/sdks/flutter/">Docs</a> ·
  <a href="https://straitlink.in/platform-status/">Platform status</a> ·
  <a href="CHANGELOG.md">Changelog</a> ·
  <a href="#docs-and-support">Talk to the Strait team</a>
</p>

`strait_sdk` (Flutter / Dart)

Deep linking for Flutter: verified links and custom schemes open the right
screen, and deferred links survive the install (the user taps your link,
installs the app, and lands on the right screen). On iPhone the method is
your choice in your developer page → Health (device matching, paste
handoff, both, or neither), read from Strait at runtime; device matching is off
by default for new workspaces, and iPhone install matching is live once the owner switches it on (see below).
iPhone links (Universal Links) are live.

Part of [Strait](https://straitlink.in). The match signature is a Dart port of
the shared Strait signature recipe and is checked against the **same golden vectors**
as the server, web, and React Native SDKs (run by `dart test` in CI), so a
signature that drifts from the other languages fails the build.

## Set it up with one command

The 5-minute path. In your app's folder (Flutter; Node 18.17 or newer, nothing to install first), with the publishable key from **your developer page → Keys**:

```sh
npx @straitlink/cli init --key st_pub_live_… --host <your-handle>.strait.link --dry-run   # show what it will write
npx @straitlink/cli init --key st_pub_live_… --host <your-handle>.strait.link             # write it
```

It finds your app from its files, writes `lib/links.dart` with your key, link address and an `onLink` handler, and prints what's left for you: the install command, the Android intent filters, the iPhone Associated Domains entry and what to fill in under **step 2 of your developer page**. It never edits your existing files. Then check that your link domain lists your app:

```sh
npx @straitlink/cli doctor --host <your-handle>.strait.link --android <your.package> --ios <your.bundle.id>
```

Rather do it by hand? Follow the quick start below.

## Quick start (60 seconds)

**1. Install** the SDK and the five packages the setup in [Use](#use-recommended-straitlinks) imports:

```sh
flutter pub add strait_sdk app_links shared_preferences play_install_referrer package_info_plus "flutter_timezone:^5.0.0"
```

**2. Check your key and a link.** In **Dashboard → Links**, make a link with the path `summer` and the destination `https://shop.example.com/product/42`. Then ask Strait about it the way this SDK will:

```sh
curl -s https://<your-handle>.strait.link/v1/resolve -H 'Content-Type: application/json' \
  -d '{"publishableKey":"st_pub_live_…","url":"https://<your-handle>.strait.link/summer","platform":"android"}'
```

**You should see:** `{"matched":true,"longUrl":"https://shop.example.com/product/42",…}`. The key comes from **your developer page → Keys** and is safe in apps. `"reason":"not_found"` means the key is from another workspace or the path is wrong. The check counts as one tap in **Dashboard → Analytics**.

**3. Wire it.** Paste `startStrait()` from [Use](#use-recommended-straitlinks) with your key and link address, and call it in `main()` before `runApp`. For Android release builds, add the [internet permission](#install) to `android/app/src/main/AndroidManifest.xml`. The [Flutter guide](https://straitlink.in/docs/sdks/flutter/) shows the phone setup and an `adb` command that should print the link's path.

## Platform features

| Feature | Status | Notes |
|---|---|---|
| Android: direct links and deferred links | ● Live | App Links, custom schemes, Play Install Referrer. |
| iPhone links (Universal Links) | ● Live | The links themselves (Apple's Universal Links plus our association file) were proven on a real iPhone with the Swift reference app on 21 Oct 2026. This SDK's iOS glue is covered by unit tests and hasn't run on a real iPhone. |
| iPhone: install matching (deferred links) | ● Live, off by default | The match itself was proven on a real iPhone (iPhone 13, iOS 26.1) with the Swift reference app on 22 Dec 2026, and on iPhone simulators; this SDK's iOS glue is covered by unit tests. Off until the workspace owner switches it on in your developer page → Health: device matching, paste handoff, both or neither, read from Strait at runtime. iPhone matches are labelled Estimated. Where it stands: [iPhone status](https://straitlink.in/iphone-status/). |
| Flutter web | New | Same code. There is no install on the web, so no deferred check runs and no visit counts as an install; a link in the page URL (`AppLinks().getInitialLink()`) opens and reaches `onLink`. Web opens are counted only for landings from a Strait tap (the URL carries `strait_click`), one per tap, and those attribute events; a short link handed to `handleUrl` on the web is looked up through `/v1/lookup` and counts nothing; needs engine with web tap ids. The test suite runs in Chrome (dart2js and dart2wasm) in CI. |
| Store sheet: the store inside your app | New | Keeps the deep link through the install. On iPhone it needs your app's App Store ID. |
| Published on pub.dev | ● Live | `dart pub add strait_sdk` (Flutter: `flutter pub add strait_sdk`). |

● Live · ◐ Beta · ○ Planned · – Not yet · New: released, still young. The same words as the [platform status](https://straitlink.in/platform-status/) page.

## Install

<!-- brand:install -->
```sh
dart pub add strait_sdk      # Flutter apps: flutter pub add strait_sdk
```
<!-- /brand:install -->

Or pin it in `pubspec.yaml`:

```yaml
dependencies:
  strait_sdk: ^0.10.11
```

Pure Dart (no Flutter dependency), so it works in Flutter apps and Dart servers alike.

A Flutter app using the setup in [Use](#use-recommended-straitlinks) also needs the packages it imports
(without them `flutter run` fails on the imports):

```sh
flutter pub add app_links shared_preferences play_install_referrer package_info_plus "flutter_timezone:^5.0.0"
```

**Android release builds need the internet permission.** `flutter create` puts it only in the debug and
profile manifests, so without it a release build (and the Play Store app) can't reach Strait: no links
resolve, no deferred link, nothing recorded. Add it to `android/app/src/main/AndroidManifest.xml`, above
`<application>`:

```xml
<uses-permission android:name="android.permission.INTERNET"/>
```

**Keep one copy of the app open.** The main activity needs `android:launchMode="singleTask"`. `flutter create`
writes `singleTop` (checked with Flutter 3.50, 10 Dec 2026), so change it in `android/app/src/main/AndroidManifest.xml`. With `standard` or `singleTop`, a link tapped from another
app while yours is open starts a second copy of the app instead of reaching `uriLinkStream`:

```xml
<activity
    android:name=".MainActivity"
    android:exported="true"
    android:launchMode="singleTask"
    …>
```

## Use (recommended): `StraitLinks`

`StraitLinks` is pure Dart. Your app hands it the launch URL, a stream of
later URLs and a stream of lifecycle states; it resolves short links, labels
the app state, runs the deferred check once per install, and emits one
`LinkEvent` for every case. Typical wiring with
[`app_links`](https://pub.dev/packages/app_links),
[`shared_preferences`](https://pub.dev/packages/shared_preferences),
[`play_install_referrer`](https://pub.dev/packages/play_install_referrer),
[`package_info_plus`](https://pub.dev/packages/package_info_plus) and
[`flutter_timezone`](https://pub.dev/packages/flutter_timezone):

```dart
import 'dart:async';
import 'dart:ui';

import 'package:app_links/app_links.dart';
import 'package:strait_sdk/strait_sdk.dart';
import 'package:flutter/foundation.dart'; // kIsWeb, defaultTargetPlatform (dart:io's Platform throws on the web)
import 'package:flutter/widgets.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:play_install_referrer/play_install_referrer.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists the once-per-install flag and unsent open reports.
class PrefsStore implements KeyValueStore {
  PrefsStore(this.prefs);
  final SharedPreferences prefs;
  @override
  Future<String?> get(String key) async => prefs.getString(key);
  @override
  Future<void> set(String key, String value) => prefs.setString(key, value);
}

/// Feeds Flutter lifecycle changes to the SDK.
class LifecycleFeed with WidgetsBindingObserver {
  final _ctl = StreamController<AppLifecycle>.broadcast(sync: true);
  Stream<AppLifecycle> get stream => _ctl.stream;
  LifecycleFeed() { WidgetsBinding.instance.addObserver(this); }
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) => _ctl.add(switch (s) {
        AppLifecycleState.resumed => AppLifecycle.active,
        AppLifecycleState.inactive => AppLifecycle.inactive,
        _ => AppLifecycle.background, // hidden, paused, detached
      });
}

/// Hand this to MaterialApp(navigatorKey: navigatorKey).
final navigatorKey = GlobalKey<NavigatorState>();

Future<StraitLinks> startStrait() async {
  WidgetsFlutterBinding.ensureInitialized();
  final timezone = (await FlutterTimezone.getLocalTimezone()).identifier; // IANA, e.g. Asia/Kolkata
  final strait = StraitLinks(
    publishableKey: 'st_pub_live_…', // your developer page → Keys
    endpoint: 'https://<your-handle>.strait.link',
    linkHosts: const ['links.yourbrand.com'], // extra custom domains (coming soon), if any
    platform: kIsWeb
        ? 'other'
        : switch (defaultTargetPlatform) { TargetPlatform.iOS => 'ios', TargetPlatform.android => 'android', _ => 'other' },
    storage: PrefsStore(await SharedPreferences.getInstance()),
    installReferrer: () async => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? (await PlayInstallReferrer.installReferrer).installReferrer
        : null,
    // Reinstalls from a link (see "Reinstalls and backups"): the app's install time, epoch ms.
    installTime: () async => (await PackageInfo.fromPlatform()).installTime?.millisecondsSinceEpoch,
    deviceFields: () {
      final view = PlatformDispatcher.instance.views.first;
      return DeviceFields(
        // Portrait (shorter-side) logical width, rounded like the browser (contract B2, B17).
        screenWidth: portraitScreenWidth(view.physicalSize.width / view.devicePixelRatio,
            view.physicalSize.height / view.devicePixelRatio),
        pixelRatio: view.devicePixelRatio,
        language: PlatformDispatcher.instance.locale.toLanguageTag(),
        timezone: timezone,
      );
    },
    // Phone or tablet, sent with open reports and the store sheet (contract B14).
    // Shorter side >= 600 logical px = tablet. iPad Safari sends a Mac user agent,
    // so this is how Strait counts iPad opens. Leave it out to send nothing.
    deviceClass: () {
      final view = PlatformDispatcher.instance.views.first;
      return deviceClassForSize(view.physicalSize.shortestSide / view.devicePixelRatio);
    },
    // Your app's version, sent with each open and install report (with the SDK's own
    // version) so support can answer "which app version?". Leave it out to send none.
    appVersion: (await PackageInfo.fromPlatform()).version,
  );

  // Subscribe before start() so nothing is missed (past events replay anyway).
  strait.onLinkStart.listen((s) { /* show "Opening link…" until event s.id */ });
  strait.onLink.listen((e) {
    if (e.matched && e.path != null) {
      // The link that opened a closed app arrives before runApp, when no Navigator exists yet:
      // push it after the next frame (e.appState is closed/background/foreground).
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => navigatorKey.currentState?.pushNamed(e.path!, arguments: e.params));
      WidgetsBinding.instance.scheduleFrame();
    }
  });

  final appLinks = AppLinks();
  final initial = await appLinks.getInitialLink();
  await strait.start(
    initialUrl: initial?.toString(),
    urls: appLinks.uriLinkStream.map((u) => u.toString()),
    lifecycle: LifecycleFeed().stream,
  );
  return strait;
}
```

Notes:

- `app_links` 6+ also emits the launch link on `uriLinkStream`; `start()`
  ignores that first echo, so the launch link is handled once.
- `startStrait()` runs before `runApp`, so the link that opened a closed app (the WhatsApp case) arrives
  while there is no Navigator: `navigatorKey.currentState` is null and a direct `pushNamed` does nothing.
  The post-frame push above waits for the first frame. Give `MaterialApp` the same key
  (`MaterialApp(navigatorKey: navigatorKey, onGenerateRoute: …)`) so `pushNamed` finds your screens.
- Analytics: `strait.trackEvent('purchase', value: 49.99, currency: 'USD', eventId: order.id)`.
  `eventId` is your id for the conversion (your order id; 1-64 of `A-Z a-z 0-9 _ . : -`): Strait
  stores each one once, so a retry or a second report of the same order never counts twice. Left
  out, the SDK makes one. An event that can't be sent (offline, server busy: no answer, 429 or 5xx)
  is kept with the saved open reports and sent later, for up to 7 days; `trackEvent` then returns
  `false`, and `pendingOpenReports()` counts it (contract B13a). Refunds are not supported yet.
  Revenue you must trust (billing, payouts) belongs on your server with the secret key: the app's publishable key is public, so anyone who can guess an order id could send it first.
  The event carries the tap id of the last attributed link open for 7 days, so
  the dashboard can place revenue on that tap's channel and A/B variant
  (B15/B16). Every attributed open supplies one: a browser hand-off, a Play
  install, or the engine's reply to a verified short link or a deferred match.
  A newer open replaces the older tap. Pass `clickId:` to set it yourself.
- Fingerprint debug: `strait.reportFingerprint()` then `strait.compareFingerprint()`.
- `strait.checkDeferred()` re-runs the deferred check (debugging); it doesn't
  touch the once-per-install flag and never records an install.
- `PackageInfo.installTime` needs `package_info_plus` 8.1 or later; it is null where the
  platform can't tell, and the SDK then keeps the once-per-install flag alone.
- `flutter_timezone` 5.0 and later returns a `TimezoneInfo` (hence `.identifier`);
  4.x and earlier return the `String` itself, so drop `.identifier` there.

### When the app is too old for a link

Some links open pages your older app versions don't have. On the Dashboard **Apps** page, your developer sets the
lowest app version that can open your links, for iPhone and Android apart. When a link opens an app older than
that, the SDK does not put the link on `onLink` (the old app would land on the wrong page). It calls
`onUpdateRequired` instead, for every such link, with `appVersion`, `minVersion`, `storeUrl` (when the
Apps page knows your App Store ID or package) and `url` (where the link goes). Pass `appVersion` to `StraitLinks`:
without it the app is never "too old".

`StraitLinks` is pure Dart and has no Navigator, so your app draws the sheet. Set the hook before `start()` (in
the constructor, or right after it). This one slides up over your app with the standard words, a button to the
App Store or Google Play, and "Not now" (it opens the store with
[`url_launcher`](https://pub.dev/packages/url_launcher)):

```dart
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

strait.onUpdateRequired = (info) {
  final store = info.storeUrl;
  if (store == null) return; // no App Store ID / package on the Apps page yet
  final w = updateSheetWords(strait.platform, appName: 'Hilltop Shoes');
  // A closed app gets the link before runApp: wait for the first frame, like the onLink push above.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final context = navigatorKey.currentContext;
    if (context == null) return;
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(w.title, style: Theme.of(sheet).textTheme.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(w.message, textAlign: TextAlign.center),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  Navigator.pop(sheet);
                  launchUrl(Uri.parse(store), mode: LaunchMode.externalApplication);
                },
                child: Text(w.update),
              ),
            ),
            TextButton(onPressed: () => Navigator.pop(sheet), child: Text(w.notNow)),
          ]),
        ),
      ),
    );
  });
  WidgetsBinding.instance.scheduleFrame();
};
```

Without the hook the SDK prints one debug line and shows nothing. Versions are compared by their leading numbers,
part by part (3.9 is older than 3.10, 4 equals 4.0.0); a version that doesn't start with a number is never "too old".

**Strait keeps the link for a day.** The SDK saves the link it held back on the device (the newest one wins). When
the person updates and opens the app within 24 hours, `start()` puts that link on `onLink` once, like any link
open, so the app opens right on the page they tapped. A link older than 24 hours is dropped; if the app is still too
old, the link waits. Nothing is saved while Strait is switched off or waiting for consent, and `setEnabled(false)`
deletes it (contract B30).

### Your user on events (`setUserId`)

```dart
strait.setUserId(user.id);   // after your sign-in, and when the app starts with a user already signed in
strait.setUserId(null);      // on sign-out
```

Later `trackEvent` calls carry this id to your `app.event` webhook (`userId`, `userIdHashed`), so you can
join Strait's tap, link and campaign to your own users and see which campaigns bring paying ones
(contract B27). It is kept in memory only, never logged, ignored while `setEnabled(false)` (which also
clears it), and not sent with app opens or installs. The id is read when you call `trackEvent`; an event saved
offline keeps that id on the device until it is sent (up to 7 days; deleted on opt-out).

Emails and phone numbers never leave the phone: an id with `@` is sent as the SHA-256 hex of its
lower-cased form (letter by letter: `İ` → `i̇`, `Σ` → `σ`; ADR 0011), a phone number (8-15 digits with any spaces, dashes, dots, brackets
or slashes, an optional `+`, `00` or `tel:`; Indian, Arabic and full-width digits too) as the SHA-256 hex of `+` and
its digits when written with `+` or `00`, else of its digits, with `userIdHashed: true` (shared-spec ADR 0010). To
join, hash your own value the same way (`sha256("priya@example.com")`, `sha256("+919876543210")` for a number
stored in E.164). A plain numeric id of 8-15 digits is hashed
too; prefix it (`u_12345678`) to keep it readable. Ids longer than 128 characters or holding control
characters are not sent (and clear the previous one). Anyone with your publishable key can send any
`userId`, so treat it as a claim, like revenue sent from the app.

### Confirm the screen a link opened

Strait can see that your app received a link, but not which screen your router then showed. Tell it, on the
screen you opened for the link, within 30 seconds of the open:

```dart
strait.onLink.listen((e) {
  if (e.path?.startsWith('/p/') ?? false) navigator.pushNamed('/product', arguments: e.path!.substring(3));
});

// in the product screen's State
@override
void initState() {
  super.initState();
  strait.screenShown('ProductScreen');
}
```

The SDK attaches the name to the last link open it reported (a direct link or a matched install) and sends it
once (contract B29): a second call for the same open, a call more than 30 s later, or a call with no link open
sends nothing. A name is 1 to 64 characters of letters, digits and `_ . : / -` (no spaces, nothing else, not
trimmed); any other name sends nothing. Offline or busy, it is saved and retried like an open report, and it
waits behind its open when that open is still queued offline or still being sent (never sent ahead of it). Nothing
while Strait is switched off or waiting for consent, and nothing on the web. Never throws. The dashboard then
shows the open reached that screen, not only the app.

### Reinstalls and backups (`installTime`, contract B6a)

Android backs up app storage (Auto Backup, on by default) and puts it back when the app is installed
again, on the same phone or a new one; restored iPhones bring it back too. Without `installTime` the
restored "deferred check done" flag (`strait.deferredChecked`) makes a reinstall from a link skip its
deferred link and go uncounted. With it, the SDK stores the install time next to the flag
(`strait.installTime`) and runs the check again when the install time changed. An app update keeps
its install time, so it never counts as a new install, and an app updated from an older SDK adopts
the time without a new check. Optional extra on Android: exclude the `shared_preferences` file
(`FlutterSharedPreferences.xml`) from backup in your `dataExtractionRules` / `fullBackupContent`.

### Old Firebase page.link links (contract B22)

Moving off Firebase Dynamic Links? Google shuts Firebase Dynamic Links down on 11 January 2027
([Google's FAQ](https://firebase.google.com/support/dynamic-links-faq)), so export your links with Google Takeout
before then. People who already have your app may keep opening it from old `<x>.page.link` links for as long as
Google serves page.link's app-link files (nobody but Google controls page.link, and it promises nothing after
that date):

1. Keep `applinks:<x>.page.link` (iOS) and the page.link intent filter (Android) in your next app build.
2. Add the host: `StraitLinks(…, linkHosts: const ['<x>.page.link'])`.
3. Import your old links in the dashboard (Import → Firebase); each keeps its old host and code.

A page.link short link (`https://<x>.page.link/aBcD`) is then looked up like any Strait short link; a long link
(`https://<x>.page.link/?link=https://…`) opens its `link=` destination on the device, with no network call.
People without your app still land on whatever Google serves. Tested in unit tests only, not yet on a real
iPhone.

### What Strait records automatically (no extra code)

Every time a link opens the app, the SDK reports it once (contract B14):

| How the app opened | Reported via | Joined to |
|---|---|---|
| Verified link tapped in WhatsApp, Gmail, Messages… | `/v1/resolve` (the lookup is the report) | the link; also counted as a tap |
| Browser handed off to the app (`yourapp://…`) | `/v1/open` | the exact tap (`strait_click`, removed before your app sees the URL) |
| First open after a Play install | `/v1/referrer` | the exact tap that sent the user to the store |
| First open after an App Store install | `/v1/match` | the matched tap |
| Your own https links | `/v1/open` | host + path (plus `utm_source`, if any); the query and fragment never leave the device (B18) |

Reports that can't be sent (offline, server busy) are saved in `storage`
(key `strait.pendingOpens`, so pass a persistent `KeyValueStore`) and retried
on the next `start()`, whenever the `lifecycle` stream reports `active`, and
after any report that gets through, for up to 7 days (max 100). When the
server is busy (429 or 5xx) the SDK waits before sending the saved ones again:
15–30 s, doubling each time in a row up to 1 hour, and at least as long as the
server's `Retry-After`. The engine
de-duplicates by open id (`LinkEvent.id`), so nothing is counted twice.
Navigation never waits for a report. The first launch of an install is marked
as such, so dashboards can tell **new users** (installed and opened) from
**existing users** (already had the app). The deferred check is only marked
done once the server answered, so an offline first launch is retried on the
next launch. Debugging: `await strait.pendingOpenReports()` (count waiting)
and `await strait.flushOpenReports()` (send now).

### `LinkEvent`

| Field | Meaning |
|---|---|
| `kind` | `direct` (app opened by a link) / `deferred` (tapped before install) |
| `route` | `app_link`, `custom_scheme`, `install_referrer`, `fingerprint`, `clipboard` (`route.value`) |
| `appState` | `closed`, `background`, `foreground` |
| `matched`, `reason` | `reason`: `not_found`, `expired`, `password_protected`, `no_match`, `network`, `invalid_url` |
| `rawUrl` | the URL the OS handed the app |
| `url`, `path`, `params` | the destination to navigate to |
| `linkId`, `ms`, `at`, `id` | link id, resolve time (ms), arrival time (epoch ms), id shared with `LinkStart` |
| `referralCode` | deferred links only: the referral code the tap carried (link `referralCode` or `?strait_ref=`), else null. Preview, not switched on yet (contract B21); grant rewards from your server via the `referral.converted` webhook |

## Store sheet (new)

When a user taps **Install** for one of your other apps (a sibling, partner or
"lite" app), show the app store *inside your app* and keep the deep link for the
app being installed.

```dart
final result = await strait.openStoreSheet(
  'https://<handle>.strait.link/promo',
  ChannelStoreSheetOpener(),                         // yours, below
  const StoreSheetOptions(callerId: 'com.yourcompany.app'), // Android inline sheet
);
// result.method: inline_install | market | web | product_page | overlay | none
```

Pure Dart can't start an Intent or show StoreKit, so pass a `StoreSheetOpener`.
A MethodChannel version:

```dart
class ChannelStoreSheetOpener extends StoreSheetOpener {
  static const _ch = MethodChannel('strait/store_sheet');
  @override
  Future<bool> androidIntent(StoreIntent i) async =>
      await _ch.invokeMethod<bool>('openIntent', i.toMap()) ?? false;
  @override
  Future<bool> iosProduct(StoreProduct p, StoreSheetStyle style) async =>
      await _ch.invokeMethod<bool>('presentProduct', {...p.toMap(), 'style': style.wire}) ?? false;
}
```

On the native side, `openIntent` builds `Intent(action, Uri.parse(data))`, sets
the package when given, puts the extras, starts it and returns false on
`ActivityNotFoundException` (sdk-android README section 5). `presentProduct`
shows `SKStoreProductViewController` or `SKOverlay` (sdk-swift's
`SystemStoreSheetPresenter`).

- **Android:** Google Play inline install (a half-sheet over your app; Google
  labels it a test feature), then the Play app, then the Play web page, each
  with `referrer=strait_link=<id>&strait_click=<tap>`. The installed app's Play
  Install Referrer match reads it exactly.
- **iPhone:** saves this device's match fields for the tap (unless the workspace
  turned iPhone install matching off), copies the paste-handoff link
  with `copyHandoffLink: true` (when the workspace's paste handoff is on) (override `writeClipboard`), then shows the App
  Store with the link's campaign as the `ct` token.

The tap is recorded with `sent_to = store_sheet` and is not billed while
the store sheet is new. It works only where your app is the host: a link tapped inside another
company's app can't open a store sheet there.

## Opens from push notifications (`handlePushOpen`, contract B32)

Put a Strait link in your push (for example `https://<your-handle>.strait.link/cart?utm_source=push`) and, when the
person taps the notification, hand that link to Strait instead of opening it yourself:

```dart
// firebase_messaging shown; any push package works the same way.
FirebaseMessaging.onMessageOpenedApp.listen((m) {
  final link = m.data['link'];
  if (link is String) links.handlePushOpen(link);
});
final first = await FirebaseMessaging.instance.getInitialMessage();
if (first?.data['link'] is String) links.handlePushOpen(first!.data['link'] as String, launched: true);
```

It routes like any link (your `onLink` listener gets it, with `route == LinkRoute.push`), and Strait records the app
open as a push open joined to the link's tap, so push campaigns show up in your dashboard next to every other link,
and later `trackEvent` revenue joins that tap. `launched: true` says the tap launched the app (it was closed). Call
it for the notification's link only, not `launchUrl` as well, or the open counts twice. Nothing is sent while
switched off (the link still routes). `LinkRoute` gains `push`: an exhaustive `switch` on it needs that case.

## User consent / opt-out

If your app asks for consent first (for example under India's DPDP Act or a GDPR consent flow in the EU), create the client with `waitForConsent: true` and call `await links.setEnabled(true)` when the person agrees (contract B31):

```dart
final links = StraitLinks(/* … */ storage: myStore, waitForConsent: true);
await links.start();                                          // nothing about the device is sent yet
onConsentAnswer((agreed) => links.setEnabled(agreed));        // your consent screen; kept across launches
```

Until the answer, the SDK behaves exactly as switched off (below), and the first-launch install check waits: `setEnabled(true)` runs it then, so a person who agrees on the first screen still gets the deferred link. The answer is stored, so later launches start with it, and `setEnabled(false)` records a refusal or a withdrawal. Without `waitForConsent` the SDK starts on, and you can call `await links.setEnabled(false)` yourself; while off Strait sends no open reports or events, does no install matching, and deletes reports waiting on the device (and the install tap behind the day 1 / 7 / 30 "came back" notes, which then never resume). The choice is kept across launches in your `storage`; `setEnabled(true)` turns it back on (default: on) and `isEnabled()` reads it.
Links that carry their own destination still reach `onLink`. A Strait short link is looked up through the engine's `/v1/lookup`, which records nothing (no tap, no open, no tap id), so it still opens the right screen; only if that lookup fails (offline) does it come back `matched: false, reason: 'disabled'`. Whether you need consent, and for what, is a question for your own legal advice.
The legacy `resolveDeferredLink` honours the same switch when you pass it the same `storage`: while off it sends nothing (no install) and returns `MatchResult.none`.

## Uninstall tracking (off by default)

Strait can tell you which installs were removed, per link and campaign, through the `app.uninstalled` webhook. It is off until a workspace owner or admin turns it on with your own push keys (`PUT /v1/uninstall-tracking`: the Firebase service account for Android, the APNs `.p8` key for iPhone). Then pass the app's push token every launch and whenever it changes:

```dart
import 'package:firebase_messaging/firebase_messaging.dart';

final fm = FirebaseMessaging.instance;
final token = Platform.isIOS ? await fm.getAPNSToken() : await fm.getToken(); // iPhone: the APNs token in hex
if (token != null) await links.setPushToken(token);
fm.onTokenRefresh.listen((t) { if (!Platform.isIOS) links.setPushToken(t); });
FirebaseMessaging.onMessage.listen((m) { if (isUninstallCheck(m.data)) return; /* your own messages */ });
```

The SDK sends the token at most once a day (or when it changes) with the install's tap, never while switched off; `setEnabled(false)` asks Strait to forget it. Strait then sends one silent push a day (data key `strait_uninstall_check`, nothing shown); when Google or Apple answer that the app is gone, the webhook goes out. Expect a delay of one to several days: a phone that stays offline is only found when it comes back.

## Check your setup (doctor)

Most "the link opens the browser, not the app" reports are setup: the app isn't listed for your link
domain, or a secret key is in the app. `doctor()` checks the key, the endpoint and your link domain's
`assetlinks.json` (Android) / `apple-app-site-association` (iOS) in one request (contract B23). Call it
in debug builds; it never throws. The SDK is pure Dart and can't read your package or bundle ID, so
pass it (left out, doctor lists what your domain has instead). One way is
[`package_info_plus`](https://pub.dev/packages/package_info_plus) (`packageName` is the Android package
and the iOS bundle ID):

```dart
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:package_info_plus/package_info_plus.dart';

if (kDebugMode) {
  final info = await PackageInfo.fromPlatform();
  await links.doctor(appId: info.packageName);
}
```

**You should see** (debug console, Android):

```
[Strait doctor] ok key.ok: Publishable key is set
[Strait doctor] ok app.listed: hilltop.strait.link lists com.example.app
```

An `error` line ends with what to do, e.g. `error app.missing: hilltop.strait.link doesn't list
com.example.app. Fix: Add com.example.app in step 2 of your developer page or Settings › Your app and website (listed now: …)`. It returns a
`DoctorReport` (`ok`, `findings`: each `id`, `severity`, `title`, `fix`); `ok` is false when any finding
is an `error`. Lines print only when asserts are on (debug builds). On Android, pass
`certSha256: ['AB:CD:…']` (from `./gradlew signingReport`) to also check this build's signing
certificate. The free web checker and the docs cover what the app can't see (intent filters,
Associated Domains). The checks themselves are the pure `doctorFindings(...)`.

## Use (legacy): `resolveDeferredLink`

Still supported for apps that only want the deferred match:

```dart
final result = await resolveDeferredLink(
  publishableKey: 'st_pub_live_…',
  endpoint: 'https://<your-handle>.strait.link',
  platform: Platform.isIOS ? 'ios' : 'android',
  device: device, // DeviceFields as above
  installReferrer: referrer, // Android only; null otherwise
);
if (result.matched && result.longUrl != null) { /* route */ }
```

> **Publishable key:** Your developer page → Keys → Your app key (`st_pub_live_…`).
> It's safe to include in your app. Never put your secret key (`st_live_…`) in an app.

> **Timezone:** the signature needs the IANA name (e.g. `Asia/Kolkata`). Get it
> from a plugin like `flutter_timezone`; `DateTime.timeZoneName` is an
> abbreviation on some platforms and won't match. Pass the IANA string.

## SDK contract

Implements every behaviour in
the Strait SDK contract:
B1 (publishableKey on every call) · B2 (`browserScreenWidth`) · B3 (short links
→ `/v1/resolve`, engine reason reported) · B4 (`classifyUrl`, tap id removed via
`takeClickId`) · B5 (`AppStateTracker`) · B6 (once per install,
skipped-but-marked on a link launch, marked only once the engine answered) · B6a (reinstall-safe
first open: `installTime`, `strait.installTime`, `firstLaunchState`) ·
B7 (Install Referrer → `/v1/referrer` with `parseStraitClick`, else
`/v1/match`) · B8 (iOS `/v1/match`) · B9 (one `LinkEvent` type, replay,
`onLinkStart`) · B10 (never throws) · B11 (`jsonEncode`) · B12 (`splitUrl`, no
`Uri` parsing) · B13 (`trackEvent`, `reportFingerprint`, `compareFingerprint`) · B13a (`trackEvent` `eventId`,
`newEventId`, events kept in the open-report queue)
· B14 (every open reported once, `strait.pendingOpens` retry queue,
`pendingOpenReports`, `flushOpenReports`, `deviceClass` / `deviceClassForSize`; C1 backoff on 429/5xx, `retryDelayMs`) · B15 (events carry the remembered
tap id, `strait.lastTap`, `eventClickId`) · B16 (the tap id from the
`/v1/resolve`, `/v1/match` and `/v1/referrer` replies, `replyClickId`) · B17
(portrait screen width, `portraitScreenWidth`) · B18 (reported and queued URLs
carry no query or fragment except `utm_source`, `reportUrl`; expired remembered
taps are deleted, `staleTap`) · B19 (iPhone paste handoff, chosen in the dashboard at runtime,
`parseHandoffUrl`, `/v1/handoff/claim`, `claimHandoff`) · B22 (old Firebase
page.link links: short → `/v1/resolve`, long → `link=` read on the device) · B23
(`doctor()` setup check, `doctorFindings`) · B27 (`setUserId`, `userIdField`) · B28 (day 1 / 7 / 30
"came back" notes, `strait.installTap`, `returnNote`; from 0.10.10) · B29 (`screenShown`, `screenNote`) · B30
(`strait.pendingUpdateLink`, `pendingUpdateLinkDue`; from 0.10.11). Both shared vector files (conformance v19) are
asserted in `dart test`.

## iPhone deferred links (off by default): you choose the method (B19)

How iPhone install matching works, what it uses and how long it is kept:
https://straitlink.in/docs/iphone-install-matching/

On iPhone, **you (the workspace owner) choose** how a link tapped before the
install reaches the app, in your developer page → **Health**. There
are two switches, and any combination works:

| Device matching | Paste handoff | What happens on the first launch |
|---|---|---|
| off | off | No deferred link on iPhone. The install is still counted. The app opens on its home screen. |
| on | off | The engine matches the install to the tap from a few signals the server sees (a keyed hash of the IP, screen, language, time zone, iOS version), kept for 1 hour. The clipboard is never touched. |
| off | on | The link page's "Get the app" button copies a one-time link; the SDK reads it (iOS shows "Allow Paste") and claims it for an exact match. No device signals are stored. |
| on | on | Device matching runs first. Only if it finds nothing does the SDK try the paste handoff, so a device match never shows the paste prompt. |

**The choice applies at runtime, with no app release.** The SDK never bakes it
into your build and never stores it: on every first-launch check the engine's
`POST /v1/match` reply carries the workspace's current choice
(`ios: {deviceMatching, pasteHandoff}`), and the SDK acts on that reply. A
change in the dashboard applies to the next install that opens the app.

**New workspaces start with both switches off** (device matching is off by
default). Existing workspaces keep what they had.

**Apple policy note.** Apple's App Store rules do not allow fingerprinting,
whether or not the person allowed tracking. Device matching uses device and
network signals to route one tap to one install for an hour, which Apple could
treat as fingerprinting. Read the page linked above, then decide; paste handoff
uses no device signals.

`clipboardBoost` is **deprecated and ignored** (it still compiles). Remove it
when convenient; the dashboard switch decides.

**Paste handoff, step by step.** The link page's "Get the app" button copies a
short-lived, single-use Strait link (`https://<your link host>/h/<token>`,
24 hours). On the first launch the SDK:

0. calls `POST /v1/match` (this also counts the install). If device matching is
   on and finds the install it stops there: the clipboard is never touched and
   no prompt shows. It goes on, with the same `openId`, only when the reply has
   no match **and** says `pasteHandoff: true`. If the engine does not answer,
   the clipboard is left alone and the check runs again on the next launch;
1. asks iOS, **without a prompt**, whether the clipboard probably holds a web
   URL (`UIPasteboard.detectPatterns(for: [.probableWebURL])`, iOS 15+);
2. only if it does, reads the text. **On iOS 16 and later, iOS shows its "Allow
   Paste" prompt here** (iOS 15 reads without asking and shows a "pasted from"
   notice). If the person taps Don't Allow, nothing is read;
3. keeps it only if it is a Strait handoff link for your link hosts
   (`parseHandoffUrl`); anything else never leaves the device;
4. claims it (`POST /v1/handoff/claim`) for an exact match, else keeps the
   device match result.

This package is pure Dart, so your app supplies the clipboard. iOS side
(`ios/Runner/AppDelegate.swift`), as `flutter create` writes it since the UIScene template (Flutter 3.38+):
register the channel when the engine starts, through the plugin registry. Never reach for
`window?.rootViewController` (it is not set yet in a UIScene app, and a force-cast crashes add-to-app hosts).

```swift
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let messenger = engineBridge.pluginRegistry.registrar(forPlugin: "StraitClipboard")?.messenger() else { return }
    FlutterMethodChannel(name: "strait/clipboard", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        switch call.method {
        case "hasProbableWebUrl": // no prompt
          guard #available(iOS 15.0, *) else { return result(false) }
          UIPasteboard.general.detectPatterns(for: [.probableWebURL]) { r in
            DispatchQueue.main.async { result((try? r.get())?.contains(.probableWebURL) ?? false) }
          }
        case "readText": // shows the iOS paste prompt
          result(UIPasteboard.general.string)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
  }
}
```

An older app whose `AppDelegate` has no `FlutterImplicitEngineDelegate`: put the same channel code in
`application(_:didFinishLaunchingWithOptions:)`, with `self.registrar(forPlugin: "StraitClipboard")?.messenger()`
as the messenger, before `GeneratedPluginRegistrant.register(with: self)`.

Dart side:

```dart
import 'package:flutter/services.dart';
import 'package:strait_sdk/strait_sdk.dart';

class ChannelClipboard implements StraitClipboard {
  static const _ch = MethodChannel('strait/clipboard');
  @override
  Future<bool> hasProbableWebUrl() async =>
      await _ch.invokeMethod<bool>('hasProbableWebUrl') ?? false;
  @override
  Future<String?> readText() => _ch.invokeMethod<String>('readText');
}

final strait = StraitLinks(
  // …as above…
  clipboard: ChannelClipboard(), // used only when the dashboard turns Paste handoff on
);
```

**Paste button instead of the prompt.** Apple's paste control
(`UIPasteControl`, iOS 16+) pastes without a prompt because the tap is the
consent. Show one (for example in a `UiKitView` platform view, or your own
paste UI) on a "Continue where you left off" screen and pass the text to
`strait.claimHandoff(text)`. It returns a `LinkEvent` (`route: clipboard`), or
`reason: 'not_handoff'` without any network call when the text is not a
Strait handoff link.

The SDK only calls the adapter when the engine's reply says Paste handoff is
on and device matching found nothing, on iOS, on the once-per-install check
(never `checkDeferred()`). Supplying the adapter costs nothing while the
switch is off, and lets you turn it on later without a release.

## How it matches

| Platform | Method | Precision |
|----------|--------|-----------|
| Android  | Play Install Referrer (`strait_link`) | deterministic (`install_referrer`) |
| iOS, Paste handoff on and paste allowed | handoff link copied by the tap page (`/v1/handoff/claim`) | exact (`clipboard`) |
| Android (no referrer) / iOS with Device matching on | server-side signal match | probabilistic |

`resolveDeferredLink` never throws — returns `MatchResult.none` on any error.
The client sends only coarse device fields; the **server** adds the observed IP
and computes the signature.

On Android's first launch the SDK also sends the Play install referrer string as read (`installReferrer`, contract B26) with the call that records the install, so the install keeps its campaign. Strait keeps only `utm_source`, `utm_medium`, `utm_campaign`, `utm_term` and `utm_content`; `gclid` and any other parameter in it are dropped on arrival, never stored or logged. Not sent on the debug re-check, on iPhone, or while switched off.

**"Came back" notes (contract B28).** So the dashboard can show whether the people a campaign brought came back
(D1 / D7 / D30), the SDK sends at most three tiny notes per install, ever: the first time the app starts or comes to
the front on day 1, day 7 and day 30 after the install. Each note carries only the install's tap id (Strait's own
random id for the tap that brought the install, which the SDK already keeps), the day number, the platform and the
app / SDK version. No device id, no user id, no URL. Installs that no Strait link brought send nothing. Nothing is
sent while switched off, and `setEnabled(false)` deletes the stored install tap, so that install never sends a note again.
Never on the web.

## Test

```sh
dart pub get && dart test
```

`test/signature_test.dart` (signature) and `test/conformance_test.dart`
(URL / referrer / app-state logic) enforce byte-for-byte parity with the other
SDKs; `test/client_test.dart` covers the client scenarios with a fake engine and
fake lifecycle; `test/opens_test.dart` covers open reporting (B14);
`test/doctor_test.dart` covers every `doctor()` finding (B23).

## Size and speed

Measured 25 Oct 2026 on 0.9.5.

| What | Size or time | How it was measured |
|---|---|---|
| pub.dev package | 43 KB archive | `dart pub publish --dry-run` |
| In your app | 15 KB of AOT code for the SDK, plus 68 KB for `http` and its dependencies (most apps already have `http`) | `dart compile aot-snapshot --print-instructions-sizes-to` |
| Start-up on the UI isolate | 0.03 ms for `StraitLinks(...)` + 0.03 ms for the synchronous part of `start()`. 0.9.4 took 0.41 ms in `StraitLinks(...)`, nearly all of it the isolate's first `RegExp` | `dart compile exe` (AOT, like a release app), macOS arm64, a fresh process each run, median of 15 |

## Example app

[`example/example.dart`](example/example.dart) asks for the deferred link on first launch with
`resolveDeferredLink`. CI analyzes and compiles it against this repo's source on every pull request.
Put your publishable key and link host in it, then:

```sh
dart pub get
dart run example/example.dart   # prints "route to …" when a link matched
```

For a Flutter app, wire `StraitLinks` as shown in [Use](#use-recommended-straitlinks).

## Docs and support

- **Docs:** [straitlink.in/docs/sdks/flutter/](https://straitlink.in/docs/sdks/flutter/) · [platform status](https://straitlink.in/platform-status/) · [troubleshooting](https://straitlink.in/docs/troubleshooting/)
- **Talk to the Strait team:** [support@straitlink.in](mailto:support@straitlink.in) (replies within 1 working day, IST) or call +91 81218 61890.
- **Bugs and feature requests:** [open an issue](https://github.com/strait-link/strait-sdk-flutter/issues) on this repo.
- **Security:** never in a public issue. Write to security@straitlink.in (see [SECURITY.md](SECURITY.md)).
