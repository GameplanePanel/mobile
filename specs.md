# Gameplane app — how it works today

Living description of what the app does. The design of the change that creates it is spec 047 in Gameplane (`specs/047-mobile-app/`: `spec.md`, `plan.md`, `contracts/app.md`, `contracts/rest-api.md`).

## State

Scaffold only (2026-12): the Flutter project, its analysis rules and CI. The app shows a placeholder until the screens of `mobile.fig` are designed and approved.

## Platforms

- Android 8.0 (API 26) and later. Application id `io.gameplane.gameplane`.
- iOS: bundle id `io.gameplane.gameplane`. The minimum iOS version follows the spec's "two most recent major versions at release" and is set before the first release.

## Contracts the app relies on

- Panel API, device sign-in and the device route allow-list: Gameplane `specs/047-mobile-app/contracts/rest-api.md`. These routes are not on Gameplane `master` yet.
- Alert relay: Gameplane `specs/047-mobile-app/contracts/relay.md`.
