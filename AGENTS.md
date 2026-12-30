# mobile — AI assistant guide

The Gameplane app for Android and iOS (spec 047 in [GameplanePanel/Gameplane](https://github.com/GameplanePanel/Gameplane): `specs/047-mobile-app/`, on its `feat/047-device-signin` branch, not on `master`). One Flutter (Dart) source for both platforms. Default branch: `master`. What the app does and its contracts: [`specs.md`](specs.md) and the spec folder in Gameplane.

## How it fits into Gameplane

- **It talks only to the Gameplane API** of the panel the user adds. It never loads, embeds or depends on the web dashboard.
- **No web technology:** the app draws its own screens (Flutter, GPU rendering). No web view, no embedded browser, no Electron-style shell. Single sign-on uses the operating system's sign-in sheet, which is not a web view inside the app.
- **One source:** every screen and every rule is written once in Dart. The only exception is the layout of home-screen widgets, which each platform draws itself (small Kotlin part under `android/`, small Swift part under `ios/`).
- **Distribution:** Android as a signed package on GitHub releases and on F-Droid; iOS as an unsigned build on GitHub releases only (no App Store, no TestFlight). F-Droid rules apply: no closed-source dependency and nothing from Google Play Services or Firebase.

## Rules

Gameplane's [`AGENTS.md`](https://github.com/GameplanePanel/Gameplane/blob/master/AGENTS.md) core rules apply here. The ones that matter most in this repository:

- **Design first:** every screen and widget is designed in `mobile.fig` (OpenPencil or Figma, never edited by hand) and exported with Gameplane's `hack/design/fig-export.ts` to `mobile-export/` before any Dart UI code is written for it.
- **CI verifies:** locally only compile checks (`flutter build`, `dart compile`); `flutter analyze`, `dart format --set-exit-if-changed` and `flutter test` run in CI.
- **Fix, don't silence:** no `// ignore:` comments and no loosened `analysis_options.yaml`.
- **Tests:** never delete or weaken a test without the maintainer's explicit sign-off; fix the code.
- **Dart:** every Future is awaited or passed to `unawaited(...)` on purpose; no `dynamic` without a comment saying why.
- **Privacy:** the app contacts only the user's own panel (and, for iOS closed-app alerts, Apple through the panel's relay). No analytics, crash reporting or advertising library.
- **Git:** signed commits (`git commit -s`), conventional prefixes (`feat:`, `fix:`, `chore:`, `docs:` …), one branch per unit of work, never amend pushed commits; delete the branch after merge.
- **Docs:** keep `specs.md` in step with behaviour changes in the same PR.
