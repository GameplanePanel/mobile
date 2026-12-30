# Gameplane app

The Gameplane app for Android and iOS: see your game servers, start, stop and restart them and read the console, from your phone. It talks directly to your own Gameplane panel's API.

Status: early work, no stable release yet. It needs a panel on Gameplane v0.7.0-beta.1 or later.

- Design and requirements: spec 047 in [GameplanePanel/Gameplane](https://github.com/GameplanePanel/Gameplane) (`specs/047-mobile-app/`, on its `feat/047-device-signin` branch, not yet on `master`).
- How the app works today: [`specs.md`](specs.md).
- Contributing and AI assistants: [`AGENTS.md`](AGENTS.md).

## Building

Requires Flutter stable (see `.github/actions/flutter/action.yml` for the exact version).

```sh
flutter pub get
flutter build apk --release        # Android
flutter build ios --release --no-codesign   # iOS, on macOS
```

## Licence

GNU Affero General Public License v3.0, the same as Gameplane. See [`LICENSE`](LICENSE).

## Edge builds

Every merge to `master` publishes an Android package to the GitHub pre-release
[`edge`](https://github.com/GameplanePanel/mobile/releases/tag/edge)
(`.github/workflows/edge.yaml`). It is not a stable release. It is signed with
the project key once the `GAMEPLANE_ANDROID_*` secrets are set; until then it
uses a throwaway debug key, so uninstall the previous edge build before
installing a new one.

The edge build can reach a test panel with a self-signed certificate or a
private authority: when the phone refuses the certificate, the Add panel
screen shows the refused certificate (the panel's own certificate or the
authority that issued it) with its subject, issuer, validity and SHA-256
fingerprint, and offers "Trust this certificate (test build)". After you
confirm, that certificate is trusted for this panel's address only: the app
still checks the whole chain, the dates, and that the panel's certificate
names the address the app uses (for a LAN IP address, an IP entry in its
subject alternative names). A changed certificate has to be trusted again,
and removing the panel forgets it. Subject and issuer are set by whoever made
the certificate; compare only the fingerprint with the panel's before you
trust it (`openssl x509 -noout -fingerprint -sha256 -in <cert>`). Release
builds do not have this: they trust the platform certificate store only.
