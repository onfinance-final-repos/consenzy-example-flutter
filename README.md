# Consenzy example: Flutter

[![CI](https://github.com/never2average/consenzy-example-flutter/actions/workflows/ci.yml/badge.svg)](https://github.com/never2average/consenzy-example-flutter/actions/workflows/ci.yml)

A small "Demo Bank" app for Android and iOS that shows how to use the Consenzy Flutter SDK
(`onfinance_consenzy`) for India's DPDP Act, 2023: collecting consent from an itemised notice, checking consent
before using data, a preferences centre for withdrawal, Data Principal rights requests with status tracking, and
guardian consent for a minor.

It runs with **zero setup** (an in-app demo, the default), against the
[example session server](https://github.com/never2average/consenzy-example-session-server) in its demo mode, or
against a real Consenzy organisation through that server's live mode. Every customer and record is synthetic, and
the app contains no credentials.

## The journeys

| # | Journey | What it shows | Source |
|---|---|---|---|
| 1 | Consent collection | `currentNotice(language:)` with an English / Hindi switch, plus a language with no published notice to show the API's English fallback. The itemised notice: title, body, and each purpose with its description, data categories and retention. Purpose switches that all start off, then `giveConsent(noticeId, purposeIds)` for exactly the selected ones. A second tab opens the drop-in `ConsentSheet.show`. | [`lib/screens/consent_collection_screen.dart`](lib/screens/consent_collection_screen.dart) |
| 2 | Check consent before use | "Send me offers" asks **the backend** to check `marketing` consent (Consenzy `POST /v1/consents/check`). It proceeds only when `allowed`, shows `consent_id`, `ledger_event_id` and `ledger_hash` (the audit trail to store with the use of data), and fails closed on any error. | [`lib/screens/consent_check_screen.dart`](lib/screens/consent_check_screen.dart) |
| 3 | Preferences centre | `listConsents(activeOnly: true)`, then **Withdraw** with a confirmation dialog and optional reason (`withdrawConsent(id, reason:)`). A second tab shows the drop-in `ConsentManagerView`. | [`lib/screens/preferences_screen.dart`](lib/screens/preferences_screen.dart) |
| 4 | Rights requests | Access, correction, erasure and grievance requests built from the SDK's typed `DataRequest` subclasses and filed with `fileDataRequest` (validated on the device first). `listDataRequests()` tracks status, channel (including the seeded request that came in on **WhatsApp**) and the statutory due date, with refresh. A second tab shows the drop-in `RightsRequestForm(showPastRequests: true)`. | [`lib/screens/rights_requests_screen.dart`](lib/screens/rights_requests_screen.dart) |
| 5 | Guardian consent for a minor | For `CUST-DEMO-CHILD-7`: a session minted as the child is refused with 422 (`ConsentApiException.isGuardianRequired`, DPDP s.9); a session minted with `acting_as: "guardian"` records the consent; the guardian then files a nominee with `NominationRequest` (s.14). | [`lib/screens/guardian_consent_screen.dart`](lib/screens/guardian_consent_screen.dart) |
| - | Sign-in and home | Pick the mode and a demo customer; the home screen shows `acting_as`, capabilities and session expiry, and **Sign out** calls `ConsentSession.logout()` (revokes the session). | [`lib/screens/sign_in_screen.dart`](lib/screens/sign_in_screen.dart), [`lib/screens/home_screen.dart`](lib/screens/home_screen.dart) |

Where the SDK is wired up:

- [`lib/session/app_session.dart`](lib/session/app_session.dart): builds `ConsentSession` with a `sessionProvider`
  that asks your backend for a `cps_…` token, and the `ConsentController` shared by the SDK widgets.
- [`lib/session/backend.dart`](lib/session/backend.dart): the two backend calls the app needs (mint a session,
  check consent), as an interface.
- [`lib/session/session_server_backend.dart`](lib/session/session_server_backend.dart): that interface over HTTP to
  the example session server (`POST /session`, `POST /consent-check`, `GET /demo-customers`).
- [`lib/demo/`](lib/demo/): the in-app demo (demo only, see below).

## Run it

You need Flutter 3.22 or later (CI uses 3.47.8) and an Android emulator or iOS simulator.

### 1. In-app demo (default, zero setup)

```bash
flutter pub get
flutter run
```

Choose **In-app demo** on the sign-in screen (selected by default) and a customer. Nothing leaves the device.

### 2. Session server, demo mode

Run the [example session server](https://github.com/never2average/consenzy-example-session-server) (Node.js 20.10+):

```bash
git clone https://github.com/never2average/consenzy-example-session-server
cd consenzy-example-session-server && npm ci && npm start     # http://localhost:8787
```

Then choose **Session server** in the app. The default URL is `http://10.0.2.2:8787` on Android (the emulator's
address for your machine) and `http://localhost:8787` on iOS. Override it in the app or at build time:

```bash
flutter run --dart-define=SESSION_SERVER_URL=http://192.168.1.20:8787
```

The server mints `cps_demo_…` sessions and serves a mock `/v1/me` API, so the real token flow runs end to end.

Plain http is only for this local setup:

- The SDK accepts `http` base URLs only for loopback and emulator hosts (`localhost`, `127.0.0.1`, `::1`,
  `10.0.2.2`). For a server on your LAN, the app passes `allowInsecureHttp: true` **in debug builds only**
  ([`session_server_backend.dart`](lib/session/session_server_backend.dart)).
- Android allows cleartext to `10.0.2.2`, `localhost` and `127.0.0.1` in **debug builds only**
  ([`android/app/src/debug/res/xml/network_security_config.xml`](android/app/src/debug/res/xml/network_security_config.xml));
  add your LAN IP there if you use a physical device. Release builds stay https-only.
- iOS uses `NSAllowsLocalNetworking` in [`ios/Runner/Info.plist`](ios/Runner/Info.plist).

### 3. A real Consenzy organisation (session server, live mode)

1. In the Consenzy portal, register the app under **Configuration → Applications** and issue an API key for the
   session server under **Settings → API Keys** with the `sessions:mint` and `consents:check` scopes.
2. Create principals for the external references you want to test, and set `ALLOWED_EXTERNAL_REFS` on the server.
3. Start the server in live mode. The key stays in the server's git-ignored `.env`:

   ```bash
   CONSENZY_MODE=live
   CONSENZY_BASE_URL=https://consenzy.onfinance.ai     # or your own deployment
   CONSENZY_API_KEY=cdm_…                             # server-side only, never in the app
   ```

4. Run the app in session server mode. `/session` returns your deployment's https `base_url` and a real `cps_…`
   token; the app hands both to the SDK.

The app never sees the org key. The SDK also refuses any `cdm_…` token outright (`InvalidSessionTokenException`).

## Architecture

```
 Flutter app                                  your backend                        Consenzy
 ┌──────────────────────────────┐   POST /session          ┌─────────────────┐   POST /v1/principal-sessions
 │ AppSession                   │ ───────────────────────▶ │ session server  │ ──────────────────────────▶
 │  sessionProvider ────────────┼── cps_… token ◀───────── │ (holds cdm_ key)│   POST /v1/consents/check
 │  ConsentSession (SDK) ───────┼── /v1/me/* with cps_… ───┼─────────────────┼──────────────────────────▶
 │  ConsentController + widgets │   POST /consent-check    │                 │
 └──────────────────────────────┘ ───────────────────────▶ └─────────────────┘
```

- **Tokens come from your backend.** After your own login, your backend calls `POST /v1/principal-sessions` with its
  org key and returns only the short-lived `cps_…` token. `AppSession` hands the first token to the SDK and mints a
  new one whenever the SDK asks again (expiry or a 401).
- **The app calls `/v1/me/*` directly** through `ConsentSession`, which adds retries, `Idempotency-Key` on grants and
  rights requests, and typed errors.
- **Consent checks run on the backend**, because they need the org key and because the backend is where data is
  actually processed.

### In-app demo (demo only)

Everything under [`lib/demo/`](lib/demo/) exists only for the zero-setup demo; a real app does not need it.

- [`demo_transport.dart`](lib/demo/demo_transport.dart) is a fake at the HTTP layer: an `http.Client`
  (`MockClient` from `package:http/testing.dart`) passed as `ConsentSession(httpClient: …)`. The real SDK code runs
  unchanged; only the network is replaced. Its base URL is `https://consenzy.demo.invalid`, which never resolves.
- [`demo_store.dart`](lib/demo/demo_store.dart) is a port of the session server's
  [`src/mock.js`](https://github.com/never2average/consenzy-example-session-server/blob/main/src/mock.js): notice in
  English and Hindi with English fallback, grant with supersede and `Idempotency-Key` replay, withdraw, rights
  requests with validation and status progression (`received` → `in_progress` after 20 s → `completed` after 60 s),
  the s.9 guardian rule, capabilities, logout and consent check.
- [`demo_backend.dart`](lib/demo/demo_backend.dart) stands in for the backend (session mint, consent check).
- [`assets/demo-fixtures.json`](assets/demo-fixtures.json) is the same synthetic data as the session server's
  `src/fixtures.json`.

## Tests

```bash
flutter test
```

- [`test/journeys_test.dart`](test/journeys_test.dart): the journeys through the real SDK against the demo
  transport: language fallback; grant → list → supersede → withdraw; idempotent replay; consent check before and
  after granting; filing access, correction, erasure and grievance requests and tracking their status over time;
  on-device validation; guardian refusal then success and the nomination; logout.
- [`test/widgets_test.dart`](test/widgets_test.dart): the screens end to end (sign in, consent with the language
  switch, consent check, withdrawal, sign out; the SDK consent sheet; rights requests; guardian flow).
- [`test/session_server_backend_test.dart`](test/session_server_backend_test.dart): the session server contract.

CI ([`.github/workflows/ci.yml`](.github/workflows/ci.yml)) runs `flutter analyze`, `flutter test` and
`flutter build apk --debug` on every push and pull request, and uploads the debug APK.

## The SDK is vendored (for now)

The SDK is not on pub.dev yet, so [`vendor/consenzy-flutter/`](vendor/consenzy-flutter/) holds an unmodified copy
(version 0.1.0, Apache-2.0, Copyright 2026 OnFinance) used as a path dependency in [`pubspec.yaml`](pubspec.yaml):

```yaml
dependencies:
  onfinance_consenzy:
    path: vendor/consenzy-flutter
```

Once `onfinance_consenzy` is published, replace that with `onfinance_consenzy: ^0.1.0` and delete the directory.

## Licence

The example app is MIT licensed (see [LICENSE](LICENSE)). The vendored SDK in `vendor/consenzy-flutter/` is
Apache-2.0 (see its [LICENSE](vendor/consenzy-flutter/LICENSE) and [NOTICE](vendor/consenzy-flutter/NOTICE)). The
Consenzy server and API are proprietary OnFinance software and are not part of this repository.
