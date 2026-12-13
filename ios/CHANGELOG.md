# Changelog

## [0.1.0] - unreleased

- Default decision host `https://check.versionfloor.com`; the first tag is `0.1.0`.
- Core: decision client, cache, state machine and soft update dismissals, with no third-party dependency.
- SwiftUI `VersionFloorView` and `.versionFloor()`, UIKit `VersionFloorPresenter`, default force update, soft update and maintenance dialogs over the app, theming and custom screen builders.
- Headless use with `VersionFloor.shared.decision` and the `decisions` stream.
- Privacy manifest declaring no tracking, no required-reason API use and two collected data types (Other Diagnostic Data and Product Interaction, not linked, purposes App Functionality and Analytics). See PRIVACY.md.
- `Decision`, `UpdateInfo`, `MaintenanceInfo` and `MaintenanceLink` have public initializers for previews and tests; `VersionFloorTheme` is `Sendable`.
- iOS 15 and later.
