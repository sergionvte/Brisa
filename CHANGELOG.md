# Changelog

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [SemVer](https://semver.org).

## [1.7.0]

### Added
- “Switch windows” utility, like Alt + Tab on Windows: hold ⌘ and press Tab to see a preview of every window, including those on other desktops, in full screen and minimized, and release to go to the chosen one. A quick tap goes back to the previous window.
- You can choose the shortcut. With ⌘ Tab, Brisa replaces the macOS app switcher while the utility is on.
- The previews need the Screen Recording permission; without it, the panel shows icons.

## [1.6.0]

### Added
- “Trackpad edges” can now use the top and bottom edges instead of the sides: slide right to turn up and left to turn down, with the volume at the top and the brightness at the bottom.

## [1.5.0]

### Added
- Brisa is now available in English. It follows your Mac’s language, Spanish or English.
- When organizing, the folders are named in the app’s language. Project folders already created in the other language are still recognized.

## [1.4.0]

### Added
- “Trackpad edges” utility: slide one finger along the right edge to change the volume and along the left edge for the brightness.

## [1.3.2]

### Fixed
- In full-screen Safari, a click resumes paused videos again even when Live Text is on. It works on its own, with nothing to turn on, if Brisa has the Accessibility permission.

## [1.3.1]

### Fixed
- When turning off or changing a mouse or trackpad utility, its thread was sometimes left asleep without closing. Now it always ends.
- When leaving Projects, Organize or Apps → Installed, whatever was being measured stops immediately instead of running to the end.

### Changed
- Apps → Installed remembers the size of each app and only measures it again if it has been updated.

## [1.3.0]

### Changed
- Much simpler interface: one headline and one action per screen, with no repeated data. No feature is removed.
- Home shows how much you can recover, opens the preview without changing screens and sums up the Mac in three rings.
- Clean is split into “Ready to clean” and “Review first”, with the warnings visible before you select.
- To uninstall, you choose an app and use the bar at the bottom. In Open, the list isn’t reordered while the pointer is over it.
- Each utility’s options appear when you turn it on. “Undo” in Organize asks for confirmation.
- What the preview marks as “will be skipped” is no longer attempted afterwards.
- New look: flat cards, large headlines, pill buttons and a color for each theme in dark mode too.
- Each mouse gesture switches one whole desktop and no more than one. You can still go back and forth halfway through.

## [1.2.1]

### Changed
- **Settings** is one more section of the window, with the same look, instead of a separate window.
- The meters only work in Home and in Apps → Open; in the other sections Brisa measures nothing.

### Fixed
- With mouse gestures on, pressing both buttons without moving did a middle click even if that option was unselected.
- The window opened at login. Now Brisa stays in the menu bar, without appearing in the Dock.
- A utility can no longer be left on with no option selected, and its options are disabled when you turn it off.

## [1.2.0]

### Added
- **Utilities** section, with quick buttons in the menu bar:
  - **Keep awake** for 30 minutes, 1 or 2 hours, or with no limit, with the option to let the display turn off.
  - **Reverse scrolling** for the mouse and the trackpad separately.
  - **Middle click** with three fingers on the trackpad or, as on Linux, with the left and right mouse buttons at once.
  - **Mouse gestures**: with those two buttons held, moving the mouse switches desktops, opens Mission Control or shows the app’s windows. Without moving, it’s a middle click.

### Changed
- It uses less: the background no longer reserves graphics memory for the whole window, and when you close it the interface is released within a few seconds.
- The cleanup scan is lighter and doesn’t query Xcode if you don’t write code.
- Free space matches System Settings: it also counts what macOS can delete by itself when needed.

## [1.1.0]

Complete redesign, also meant for people opening Brisa for the first time.

### Added
- Welcome screen the first time you open it; you can see it again from Settings.
- Custom icons for sections and categories.
- Memory and processor curves in Home and in the menu bar.
- **Developer options** in Settings: simulators, dependencies and projects only appear if the Mac is used for that.

### Changed
- New look throughout the app, with a different background color in each section.
- Texts without jargon, and app names instead of identifiers.
- The menu bar panel updates every second while it’s open.
- Much lower resource usage: the system animates the meters and everything stops when nothing is in view.
- “Open at login” is only in Settings.
- When removing a `.git`, the warning names the projects that would lose unpushed work.

### Fixed
- Releases no longer include data about whoever builds them.

## [1.0.0]

First version.

### Added
- **Home** with memory, processor and disk meters, and shortcuts to everything.
- **Clean, System:** caches, temporary files, logs, Xcode leftovers, simulators and Trash, with a block map by size.
- Downloaded simulator systems and leftovers from uninstalled apps, unselected and with a warning.
- **Clean, Development:** dependencies and builds from 13 groups of languages and tools, and `.git` folders with a warning about unpushed work.
- **Organize:** files by type and projects by technology, with undo.
- **Apps:** close the open ones and uninstall with their leftovers.
- **Preview** that simulates the action before cleaning, organizing or removing folders.
- Menu bar panel. When you close the window, Brisa leaves the Dock and stays in the menu bar.
- Open at login, six themes and a light, dark or automatic appearance.
