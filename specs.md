# Gameplane app — how it works today

Living description of what the app does. The design of the change that creates it is spec 047 in Gameplane (`specs/047-mobile-app/`: `spec.md`, `plan.md`, `contracts/app.md`, `contracts/rest-api.md`).

## State

Core layer (2026-12): the Flutter project, its analysis rules and CI, plus `lib/core` (storage, panel client, error mapping, language packs). The app shows a placeholder until the screens of `mobile.fig` are designed and approved.

## Storage

- The device token (`gpdev_...`) is kept only in the platform secure store, under the key `gameplane.panel.<panelId>.token`. On iOS the Keychain accessibility is first-unlock, this device only, so a backup never carries it to another phone. On first start (no `panels/` folder yet) every stored token is deleted, because iOS keeps Keychain items across an uninstall.
- Everything else lives in app-private storage, `panels/<panelId>/`: `connection.json` (address, account name, instance name, device id, cached server list, language, accent colours), `cache/` and `widgets/`. Android Auto Backup and device transfer are switched off (`allowBackup=false`, `data_extraction_rules.xml`) so none of it reaches Google. Excluding the folder from iCloud backup on iOS needs a small native call and is not done yet.
- A panel entry has a fixed address: a new address is a new panel. `update()` refuses an address change unless a new token is given. A `401` deletes only the token (`PanelStore.signOut`), the entry stays. `remove()` wipes token, connection file, cache and widget snapshots; callers revoke the device on the panel first, best effort. One unreadable `connection.json` is skipped by `list()`.

## Panel client and error mapping

- Only `https` addresses are accepted. Requests carry `Authorization: Bearer <token>` and never a cookie; callers cannot set `Cookie`, `Authorization` or `Host`. No redirect is followed. TLS uses the platform trust store only. Every request ends within 20 seconds (the request is aborted, not only abandoned).
- `401` on a request with a token: the token is wiped (`onSignedOut`) and `SignedOut` is thrown.
- A JSON error with a `messageId` becomes `ApiError` with that id. A JSON error without one (agent errors passed through the API, `{"error": ...}`) becomes `ApiError` with id `server.generic.<status>` and the text as detail. A `5xx` or redirect that is not JSON is `PanelNotAnswering`.
- Transport: a certificate failure (`CertificateException`, or a handshake error saying `CERTIFICATE_VERIFY_FAILED`) is `CertificateNotTrusted`; any other transport failure is `CannotReachPanel`.
- A manual backup needs a destination: the app reads it from `spec.repoRef.name` of the newest backup of that server, because `/backup-destinations` is not on the device allow-list. A server with no backup yet is sent to the dashboard.

## Spec 039 access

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

- Panel API, device sign-in and the device route allow-list: Gameplane `specs/047-mobile-app/contracts/rest-api.md`. These routes are not on Gameplane `master` yet.
- Alert relay: Gameplane `specs/047-mobile-app/contracts/relay.md`.
