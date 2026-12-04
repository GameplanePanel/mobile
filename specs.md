# Gameplane app — how it works today

Living description of what the app does. The design of the change that creates it is spec 047 in Gameplane (`specs/047-mobile-app/`: `spec.md`, `plan.md`, `contracts/app.md`, `contracts/rest-api.md`).

## State

Core layer (2026-12): the Flutter project, its analysis rules and CI, plus `lib/core` (storage, panel client, error mapping, language packs).

First screens (2026-12, design `mobile.fig` approved 2026-12-04): Add panel, Sign in, Servers, Server and Panels, in `lib/features/`, built from the components in `lib/ui/components/` with the tokens of `lib/ui/theme/`.

## Screens

- **Toolkit:** `package:flutter/widgets.dart` only (no Material, no Cupertino). Icons are the Lucide paths of the design drawn with a `CustomPainter` (no icon font). Fonts: Geist (400, 500, 600, 700) and JetBrains Mono (400, the join address) are bundled in `assets/fonts/` with their SIL Open Font License texts; nothing is fetched at runtime. Colours are the "Gameplane colours" variables of `mobile.fig` (Dark and Light) and follow the system brightness. Every visible text is a message id of `l10n/en/app.json`, except the product name on the start screen.
- **Root:** while the language pack and the stored panels load, the product name is shown. No stored panel shows Add panel; a current panel without a session shows Sign in; else Servers. Screens pushed above the root close when the root changes (signed in, signed out, panel switched or removed).
- **Add panel:** an address with another scheme than `https` is a field error and Continue stays disabled; an address without a scheme gets `https://`. `probePanel` decides; the answers are the banners "Not a Gameplane panel", "Cannot reach the panel", "The panel's certificate is not trusted" (no trust-anyway) and "The panel is not answering". An address already on the phone switches to that panel.
- **Sign in:** `PanelClient.signIn`; the session is stored with `PanelStore.add` (new panel) or `update` (signing in again). The account name is the user's display name, else the username; the instance name is the panel's host. A `401` (or an `invalid_credentials` id) shows only "Invalid credentials". After a `401` on a stored panel the screen shows `mobile.signin.session_expired` with "Sessions last 12 hours."
- **Servers:** starts from the last known list, then `GET /fleet/servers`; pull down (or tap the hint) to refresh; search on name and game. Each cluster in `issues` gets a warning banner and its servers from the last known list stay as Unknown. Cannot reach the panel: info banner "You are offline" and the last known list with its age. The list is saved (`PanelConnection.servers`, with game and most players) after each answer.
- **Server:** polled every 10 seconds while shown (paused when the app is hidden). Start, Restart and Stop appear only for the actions in `availableActions` (`power.start`, `power.restart`, `power.stop`); no access answer (`serverAccessOrNull` gives null: an older panel, or `404`) shows the note "You can view this server but not control it". Stop and Restart ask in a bottom sheet first. A restart carries an `Idempotency-Key`, reused for a retry within 50 seconds after the panel could not be reached. Offline disables the buttons. A `Failed` server shows "Why it failed" with `failureReason`.
- **Panels:** list with the current panel marked; tap to switch; Add panel; remove asks first, then `PanelClient.signOut()` (best effort) and `PanelStore.remove`.
- **Not in the design yet:** the time line under the failure reason (the condition time is not in the model yet), a game display name (the template name is shown in title case), and an Update needed screen.

## Storage

- The panel session (`PanelSession`: session cookie value, CSRF token, sign-in time, as JSON) is kept only in the platform secure store, under the key `gameplane.panel.<panelId>.token`. On iOS the Keychain accessibility is first-unlock, this device only, so a backup never carries it to another phone. On first start (no `panels/` folder yet) every stored session is deleted, because iOS keeps Keychain items across an uninstall.
- The id of the panel shown at start is kept in app-private storage, `current_panel`.
- Everything else lives in app-private storage, `panels/<panelId>/`: `connection.json` (address, account name, instance name, cached server list, language, accent colours), `cache/` and `widgets/`. Android Auto Backup and device transfer are switched off (`allowBackup=false`, `data_extraction_rules.xml`) so none of it reaches Google. Excluding the folder from iCloud backup on iOS needs a small native call and is not done yet.
- A panel entry has a fixed address: a new address is a new panel. `update()` refuses an address change unless a new session is given. A `401` deletes only the session (`PanelStore.signOut`), the entry stays. `remove()` wipes session, connection file, cache and widget snapshots; callers run `signOut()` on the panel first, best effort. One unreadable `connection.json` is skipped by `list()`.

## Sign-in

Decision of the maintainer, 2026-12-04: the app works with the Gameplane panel unchanged. It signs in with the password session of the panel's existing `POST /auth/login` (JSON `{username, password}`); the answer carries the `gameplane_session` cookie (read from `Set-Cookie`) and `csrf` in the body. Every request sends the cookie, every mutation also the CSRF header. A session lasts 12 hours; after that the panel answers `401`, the app wipes the session and asks to sign in again (`mobile.signin.session_expired`). A failed sign-in shows only "invalid credentials" (`403` means the panel's local provider is disabled). Sign-out is `POST /auth/logout` (best effort), then the session is wiped locally. `GET /auth/providers` (no auth) remains the probe.

Not supported yet: single sign-on (needs panel changes, out of scope). The spec 047 device sign-in (`gpdev_` tokens, per-device list, revocation, alerts relay) and its routes (`/auth/device/*`, `/users/me/devices`, `/mobile/v1/meta`) are deferred; the app never calls them.

## Panel client and error mapping

- Only `https` addresses are accepted. Authenticated requests carry `Cookie: gameplane_session=<token>`, and every `POST`/`PUT`/`PATCH`/`DELETE` also `X-Gameplane-CSRF: <csrf>`; callers cannot set `Cookie`, `Authorization`, `Host` or `X-Gameplane-CSRF`. No redirect is followed. TLS uses the platform trust store only. Every request ends within 20 seconds (the request is aborted, not only abandoned).
- `401` on a request with a session: the session is wiped (`onSignedOut`) and `SignedOut` is thrown.
- A JSON error with a `messageId` becomes `ApiError` with that id. A JSON error without one (agent errors passed through the API, `{"error": ...}`) becomes `ApiError` with id `server.generic.<status>` and the text as detail. A `5xx` or redirect that is not JSON is `PanelNotAnswering`.
- Transport: a certificate failure (`CertificateException`, or a handshake error saying `CERTIFICATE_VERIFY_FAILED`) is `CertificateNotTrusted`; any other transport failure is `CannotReachPanel`.
- A manual backup needs a destination: the app reads it from `spec.repoRef.name` of the newest backup of that server, because the app does not read `/backup-destinations`. A server with no backup yet is sent to the dashboard.

## Spec 039 access

- These routes need a panel with spec 039 (v0.7.0-beta.1 or later). On an older panel `/servers/{name}/access` answers `404`: `PanelClient.serverAccessOrNull` returns null and the caller shows the server read-only, with no action allowed.

- `GET /servers/{name}/access` gives `availableActions`; every button and tab is decided by `ServerAccess.can(<action id>)` (ids in `ServerActions`). The legacy `can*` booleans of the answer are ignored, never a fallback.
- `previewActions` (`POST /servers/{name}/access/preview`, batches of at most 256) makes exact checks; a key is true only when the answer's `status` is `permitted`.
- Every request to `/servers/{name}`, `/servers/{name}/...` or `/servers/{name}:...` carries `X-Gameplane-Server-UID: <uid>` when the target has a uid.
- `404` on a per-server route means missing or hidden (`ApiError.isNotFoundOrHidden`, `mobile.error.server_not_found`); `403` means visible but not allowed (`ApiError.isForbidden`, `mobile.error.action_forbidden`).
- The panel closes live streams when access is revoked; the app shows `mobile.stream.access_changed` and does not reconnect in a loop.
- Roster entries may lack `steamId`; kick and ban send the entry's `targets['players.kick']` / `targets['players.ban']` as `target` when present, else the name.

## Languages

Language packs are `l10n/<tag>/app.json` (message id to `defaultMessage` and `description`), validated by Gameplane's `i18n-check`. The app shows the English text of an error when a pack lacks its id.

## Platforms

- Android 8.0 (API 26) and later. Application id `io.gameplane.gameplane`.
- iOS: bundle id `io.gameplane.gameplane`. The minimum iOS version follows the spec's "two most recent major versions at release" and is set before the first release.

## Contracts the app relies on

- Panel API: the routes of Gameplane `master` named above (`api/internal/auth/local.go`, `sessions.go`). The spec 047 device routes (`contracts/rest-api.md`) are deferred.
- Alert relay: Gameplane `specs/047-mobile-app/contracts/relay.md` (deferred with the device sign-in).
