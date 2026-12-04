# Gameplane app — how it works today

Living description of what the app does. The design of the change that creates it is spec 047 in Gameplane (`specs/047-mobile-app/`: `spec.md`, `plan.md`, `contracts/app.md`, `contracts/rest-api.md`).

## State

Core layer (2026-12): the Flutter project, its analysis rules and CI, plus `lib/core` (storage, panel client, error mapping, language packs). The app shows a placeholder until the screens of `mobile.fig` are designed and approved.

## Storage

- The panel session (`PanelSession`: session cookie value, CSRF token, sign-in time, as JSON) is kept only in the platform secure store, under the key `gameplane.panel.<panelId>.token`. On iOS the Keychain accessibility is first-unlock, this device only, so a backup never carries it to another phone. On first start (no `panels/` folder yet) every stored session is deleted, because iOS keeps Keychain items across an uninstall.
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
