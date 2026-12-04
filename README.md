# Gameplane app

The Gameplane app for Android and iOS: see your game servers, start, stop and restart them, read the console, and get alerts, from your phone. It talks directly to your own Gameplane panel's API.

Status: early work, not usable yet.

- Design and requirements: spec 047 in [GameplanePanel/Gameplane](https://github.com/GameplanePanel/Gameplane) (`specs/047-mobile-app/`).
- How the app works today: [`specs.md`](specs.md).
- Contributing and AI assistants: [`AGENTS.md`](AGENTS.md).

## Building

Requires Flutter stable (see `.github/workflows/ci.yaml` for the exact version).

```sh
flutter pub get
flutter build apk --release        # Android
flutter build ios --release --no-codesign   # iOS, on macOS
```

## Licence

GNU Affero General Public License v3.0, the same as Gameplane. See [`LICENSE`](LICENSE).
