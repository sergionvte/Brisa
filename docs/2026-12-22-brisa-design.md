# Brisa: design (approved on 2026-12-22)

**What it’s for:** giving some breathing room to a Mac with little memory and an almost full disk. For personal use, outside the App Store.

## What it does
- **Overview:** live meters for memory, processor and disk, and what can be recovered.
- **Memory:** apps by usage (with their helper processes added in); highlights the ones not used for 30 min. Normal quit; forcing is separate and asks for confirmation.
- **Cleaning:** block map with caches, logs, Xcode leftovers, simulators and the Trash.
- **Apps:** uninstall together with their leftovers.
- **Menu bar:** memory status.

## Extension (same day, on request)
- Four sections: Home, Clean (System and Development), Organize and Apps (Open and Installed).
- **Preview** before cleaning, organizing or removing folders: it runs the same checks with operations that don’t write.
- **From `mac_clean.sh`:** temporary files not used in 3 days, `~/.cache`, npm, Xcode archives (not selected), Safari and crash reports. Left out: DNS and `sleepimage` (they need an administrator and free no space) and `.DS_Store` (it deletes each folder’s view and takes up nothing).
- **From `organize.py`:** files by type and projects by technology (plus Swift), with undo. It never overwrites; it doesn’t move worktrees.
- **Development folders:** recognized by the file that goes with them. The ones stored in Git aren’t offered. A `.git` with worktrees is locked.
- **Part of “System Data”:** simulator systems and leftovers of apps when no app from the same maker is left. Not selected, with a warning, and checked again when cleaning.
- Themes, light or dark appearance and opening at login (only when installed in Applications).

## 1.1 redesign
- For anyone: a welcome screen, plain wording and the programming features in the background (`DeveloperTools`).
- Fixed mesh background per theme and section, translucent panels without live blur and custom two-tone icons.
- `Monitor` separate from `AppModel` and active only when something is showing.

## Safety rules
- Allowlist: only a direct child of known folders is removed. Everything else is rejected, also when it’s reached through a symbolic link.
- Files go to the Trash. Only the Trash and simulators are deleted for good, with another confirmation and never preselected.
- Caches from Apple or from open apps aren’t touched, nor are running simulators.
- Leftovers that may hold data (containers, folders that only match by name) appear unselected.
- System processes are locked.
- Moving to the Trash doesn’t free up space until it’s emptied: the app says so.

## What it doesn’t do
“Purge” RAM, touch system files, ask for an administrator password, connect to the internet.

## Approaches
1. **Native SwiftUI without a sandbox (chosen):** light and with access to what it needs.
2. App Store with a sandbox: it can’t see other apps’ caches or quit processes properly.
3. Electron/web: it would use up the memory it’s meant to recover.
