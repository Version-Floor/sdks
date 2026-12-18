# Changelog

## 0.1.1

- The core artifact (`versionfloor`) now declares `compileSdk` 34 as its minimum in the AAR metadata (0.1.0 declared 36), so apps that compile against 34 or 35 can add it. `versionfloor-compose` still needs 36.
- Checks follow HTTP redirects under the platform's `HttpURLConnection` rules, as the iOS, Flutter and React Native SDKs follow theirs (0.1.0 treated a redirect as a failed check).

## 0.1.0

First public pre-release (0.x). The default decision host is `https://check.versionfloor.com`.

- Core: `VersionFloor.configure`, `check`, `decision` as a `StateFlow`, Java callbacks, `reset`, and the state machine from the shared scenarios. Depends on `kotlinx-coroutines` and `lifecycle-process` only.
- Default View UI through `VersionFloorPresenter.attach` with theming and custom view factories.
- `versionfloor-compose`: the `VersionFloor { }` gate, `rememberVersionFloorDecision()` and default Compose screens.
- Force update and maintenance default screens are dialog cards over the dimmed app (the Compose gate draws the same card), still non-dismissible.
- Consumers need Kotlin 2.1 or later.
- Publishing setup for Maven Central (not uploaded), Dokka documentation, a 150 KB AAR size check and an instrumented smoke test.
