# Brisa: plan

**Design:** `docs/2026-12-22-brisa-design.md`. Carried out in the same session, with tests first in `Core`.

**Technology:** SwiftUI, Swift 6, macOS 26+, XcodeGen, no dependencies. `Core/` is logic without interface, also compiled in `BrisaTests`, which doesn’t open the app.

## Tasks
- [x] 1. `SafetyPolicy`, `Cleaner`: allowlist and deletion with injectable operations
- [x] 2. `CleanupScanner`, `Simulators`: what is offered and what is preselected
- [x] 3. `SystemStats`, `AppProcesses`: memory, processor, disk and grouped apps
- [x] 4. `Uninstaller`: leftovers by exact identifier
- [x] 5. `Treemap`: layout by size
- [x] 6. `App/`: interface and menu bar
- [x] 7. Icon, build, review with the app open

## Cases to test
- An allowed folder that is a link to Documents: rejected.
- An app opened between the scan and the cleaning: its cache is skipped.
- Two copies of an app with the same identifier: no leftovers are offered.
- A failure halfway through cleaning: it goes on with the rest and reports it.
- A file that no longer exists: ignored without an error.
