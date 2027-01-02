<p align="center">
  <img src="docs/imagenes/icono.png" width="128" alt="Brisa icon: two gusts of wind that curl at the end, green and lilac, on a dark teal background">
</p>

<h1 align="center">Brisa</h1>

<p align="center">The little things your Mac was missing.</p>

<p align="center"><a href="https://github.com/sergionvte/Brisa/releases/latest/download/Brisa.dmg"><b>Download</b></a> · <a href="https://sergionvte.github.io/Brisa/">Website</a> · English · <a href="README.es.md">Español</a></p>

<p align="center">
  <img src="docs/imagenes/home.png" width="760" alt="Home screen with the space you can free up, the disk, the folders to organize, the memory and processor and, on the right, what will happen">
</p>

Scrolling that feels right on both mouse and trackpad, shortcuts along the edges and notes within reach, all in one app. Turn on what you like and skip the rest: every tool has its own settings, and the ones you leave off use nothing at all. Brisa tidies up your Mac, too, and you always see what’s going to happen before it does.

Brisa began because there was one app to fix scrolling, another for middle click and another to keep the Mac awake, plus a few scripts to clean up and sort files. Now all of that is in one place. Every change has to meet the same three rules: it uses next to nothing, it stays out of the way and it makes sense right away.

It’s free for personal use, and you don’t need to know about computers; if you also write code, it has tools for that. It’s a native app for macOS 26 or later, written in SwiftUI with no dependencies. It doesn’t connect to the internet, except when you choose to look for a new version or install it (if you sync your notes, Apple’s Notes app does that). It has no accounts, ads or analytics, doesn’t ask for the administrator password and doesn’t delete anything without showing you the list.

## Contents

- [What it does](#what-it-does)
- [Installation](#installation)
- [Permissions](#permissions)
- [Usage](#usage)
- [Utilities](#utilities)
- [What exactly it cleans](#what-exactly-it-cleans)
- [Development folders](#development-folders)
- [Organize](#organize)
- [Safety](#safety)
- [Releases](#releases)
- [Resource usage](#resource-usage)
- [Development](#development)
- [How it grew](#how-it-grew)
- [FAQ](#faq)
- [License](#license)

## What it does

There are eleven utilities, and you can run them all from the window or the menu bar. [Utilities](#utilities) has the details of each one.

| Utility | What it’s for |
|---|---|
| **Trackpad edges** | Slide a finger along an edge, tap a corner twice or swipe in from an edge to do what you choose: volume, brightness, song, tabs, windows, pasting something you copied, a timer and more. It can be different in each app. |
| **Reverse scrolling** | Mouse one way, trackpad the other. macOS uses the same setting for both. |
| **Mouse gestures** | The trackpad’s three-finger gestures, with both mouse buttons. |
| **Edge notes** | Jot something down without leaving what you’re doing, with checkboxes, lists and headings, and on your iPhone too if you like. |
| **File pocket** | Park files at the edge of the screen while you switch folders or apps, then drop them where they belong. |
| **Clipboard history** | The last 30 things you copied. Choose one and it’s pasted where you’re typing. |
| **Switch windows** | See every window before you jump to it, like Alt + Tab, with any shortcut you choose. |
| **Middle click** | With three fingers on the trackpad or both mouse buttons. |
| **Hide menu bar icons** | Tuck away the ones you never look at and click the arrow to bring them back. |
| **Keep awake** | Your Mac stays up for as long as you say. |
| **Lock the keyboard** | Wipe it down without typing anything by accident. |

It cleans and tidies, too:

| Section | What it’s for |
|---|---|
| **Home** | How much you can free up, one click away from reviewing it; what would be cleaned and how much space you’d have, the disk, three folders to organize, and live memory and processor. |
| **Clean → Mac** | Caches, temporary files, logs, Xcode leftovers, simulators and Trash, in two groups: “Ready to clean” and “Review first”. |
| **Clean → Projects** (optional) | `.venv`, `node_modules`, `target`, `vendor`, `.git` and their equivalents in other languages. |
| **Organize** | Sorts files by type or projects by technology, and can be undone. |
| **Apps → Open** | First the ones you haven’t used for over 30 minutes, then the rest by memory use. |
| **Apps → Installed** | Uninstalls an app together with the leftovers it leaves behind. |

It also has a **menu bar** panel to organize a folder, quit apps and turn on utilities without opening the window; six color themes and a light, dark or automatic appearance. It’s available in English and Spanish and follows your Mac’s language; to change it for Brisa only, choose another in **Settings** and reopen it.

The developer features (Projects, simulators, Xcode leftovers and project sorting) appear only if Brisa sees that you use the Mac for that. Turn them on or off in **Settings → Developer options**.

## Installation

You need **macOS 26 or later**.

### From source

You need Xcode (tested with version 27.3) and [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
brew install xcodegen
```

Inside the project folder:

```bash
Tools/install.sh
```

The script builds the final version, closes Brisa if it’s open, copies it to `~/Applications` and opens it. To sign it with another account, change `DEVELOPMENT_TEAM` in `project.yml`.

### From a release

Download [`Brisa.dmg`](https://github.com/sergionvte/Brisa/releases/latest/download/Brisa.dmg), open it and drag Brisa to Applications. macOS may block it the first time: [Download and install](#download-and-install) explains why.

### Uninstall

1. Turn off “Open at login”.
2. Turn off “Hide menu bar icons” if you use it, so they all come back.
3. Quit from the ⋯ menu in the menu bar panel.
4. Move `~/Applications/Brisa.app`, `~/Library/Application Support/Brisa` and `~/Library/Preferences/com.sergionvte.brisa.plist` to the Trash.

## Permissions

| Permission | What for | Required? |
|---|---|---|
| Full Disk Access | Seeing the Trash and some protected caches, such as Safari’s | No; without it, Brisa shows what it can read |
| Downloads, Desktop and Documents | Organizing those folders; macOS asks the first time | Only if you organize them |
| Accessibility | Reverse scrolling, middle click, mouse gestures, trackpad edges, switching windows, clicks on paused videos, locking the keyboard, pasting from the clipboard history and checkboxes, lists, photos and tables in synced notes. Brisa only receives scrolling, clicks and trackpad touches; never what you type. From the trackpad edges and the history it can send shortcuts, such as undo or paste, to the app in front. While the keyboard is locked it does receive the keys, only to discard them: it doesn’t read or store them. If YouTube refuses a skip in Safari, it finds the video’s progress bar in Safari’s windows and moves it | Only for that |
| Screen Recording | The previews in “Switch windows”. Brisa only takes one picture of each window when the panel opens and keeps the latest in memory to show it right away next time; nothing is written to disk or sent | No; without it, the panel shows icons |
| Paste from Other Apps | “Clipboard history”. macOS may ask the first time. Brisa keeps what you copy only while it’s open | Only for that |
| Automation (Notes) | Syncing “Edge notes” with one folder of the Notes app. Brisa only reads and writes in that folder | Only if you turn on syncing |
| Automation (Music and Spotify) | Skipping forward or back from a trackpad edge. Brisa only asks whether they’re playing and the position, and changes it | Only if you choose that gesture |
| The Control Center settings folder | “Hide menu bar icons”. macOS keeps there which apps may show an icon. Brisa only changes that switch for the apps you choose, and you pick the folder yourself in a macOS window | Only for that |
| Open at login | Starting with the Mac | No |

Full Disk Access is granted in **System Settings → Privacy & Security → Full Disk Access**. You then need to reopen Brisa.

## Usage

1. Click **Review** in Home to see what’s safe to clean, already checked, or choose a task in the sidebar.
2. Select what you want. What’s safe is already selected in Clean → Mac; in Projects nothing is selected.
3. In Clean, **What will happen** is always next to the list: the space you’ll have, what goes to the Trash and what is lost forever. When you click the button, Brisa first does a dry run with the same checks as the real action; if something can’t be cleaned anymore, it deletes nothing and tells you why. Organize and uninstalling work the same way, with their own column.
4. Confirm. If something is irreversible or deletes a Git history, you have to accept a warning first.

**What’s safe is deleted right away**, without going through the Trash, so the space is free when it finishes. What goes to the Trash keeps taking up space until you empty it, from Finder or from Clean → Mac → Review first → Trash.

### Window, Dock and menu bar

<img src="docs/imagenes/menubar.png" width="300" alt="Menu bar panel with the memory status, three folders to organize, what can be cleaned, the utilities and the figures">

From the panel you can:

- **Organize Downloads, Desktop or Documents.** You see the proposal, confirm it and, if you don’t like the result, undo it. You can close the panel halfway: when you open it again, it’s where you left it.
- **Turn on your utilities.** Choose which ones are in the panel, up to eight, and drag them into the order you want at the top of **Utilities**.
- **See which apps are worth quitting**, in “See apps” or by clicking the memory figure. The list doesn’t move while the pointer is over it, and it tells you if an app is still open.
- **Turn utilities on and off.** The ones that are on are filled with color. Right-click one for its options, or “Awake” to choose for how long.

About the window:

- While the window is open, Brisa appears in the Dock.
- When you close it, Brisa leaves the Dock and stays in the menu bar.
- To open it again, use the menu bar panel, Spotlight or Finder.
- If it starts at login, it appears only in the menu bar, with no window or Dock icon.
- The menu bar icon changes to a warning when memory is tight. In Settings you can make it stay the same.
- “Open at login” is in Settings and only works with the app in `/Applications` or `~/Applications`.

### Shortcuts

| Shortcut | Action |
|---|---|
| <kbd>⌘1</kbd> to <kbd>⌘5</kbd> | Home, Clean, Organize, Apps and Utilities |
| <kbd>⌘,</kbd> | Settings |
| <kbd>⌘R</kbd> | Search again in Home, Clean or Organize |
| <kbd>⌘F</kbd> | Search for an app in Apps → Installed |
| The one you choose, such as <kbd>⌃⌥N</kbd> | Bring out the edge notes, and whatever else is on their side, from any app; then arrows, <kbd>Return</kbd> and <kbd>Esc</kbd> |
| Another one you choose | Open the clipboard history from any app; then arrows and <kbd>Return</kbd> to paste, <kbd>Delete</kbd> to remove and <kbd>Esc</kbd> to close |
| <kbd>⇧⌘U</kbd> | Check or uncheck the box in an edge note |
| <kbd>⌘V</kbd>, arrows and <kbd>Return</kbd> | In the pocket: add copied files, choose and open |
| <kbd>⌘W</kbd> | Close the window and leave Brisa in the menu bar |
| <kbd>⌘Q</kbd> | Quit completely |

## Utilities

Turn them on in the Utilities section or from the menu bar. Click one to see its options next to the list. Trackpad edges and Hide menu bar icons open their own screen; go back with <kbd>Esc</kbd>. Each one that’s used with a gesture has a short animation that shows how, including each edge and corner of the trackpad: it repeats while you’re looking at it, and stops when Brisa isn’t in front. With Reduce Motion it’s a still picture.

| Utility | What it does | How it saves resources |
|---|---|---|
| **Keep awake** | Stops the Mac from going to sleep on its own for 30 minutes, 1 hour, 2 hours or with no limit. It still sleeps when you close the lid | macOS handles it; Brisa checks nothing meanwhile |
| **Reverse scrolling** | Changes the direction of the mouse, the trackpad or both, separately. The Magic Mouse goes with the trackpad | Only runs while you scroll |
| **Middle click** | With three fingers on the trackpad, with the left and right mouse buttons at once, or both ways | Only runs when you click or touch the trackpad |
| **Mouse gestures** | With the left and right buttons held together, moving the mouse is like swiping with three fingers: sideways switches desktops, one per gesture, up opens Mission Control and down shows the app’s windows. Without moving, it’s a middle click only if that option is selected in “Middle click” | Only runs while the buttons are held |
| **Trackpad edges** | Slide a finger along an edge, or tap a corner twice, to do what you choose for each one. Edges: volume, brightness, keyboard light, skip forward or back in what’s playing, change track, switch tabs, windows or desktops, scroll the page, undo and redo, move the text cursor, paste something you copied or set a timer. Corners: pause, next or previous track, mute, previous window, Mission Control or lock the screen. Any of them can be off. You choose on a drawing of the trackpad, with the mouse or the keyboard. To start with, the right edge is volume and the left one brightness. Hold ⌥ to change volume and brightness in quarter steps, and choose how sensitive the edges are. Each app can have its own: add it and change only the edges or corners you want; the rest stay as in all apps. You feel a short vibration at each step, which can be turned off | Discards fingers that don’t start on an edge or corner in use at first contact |
| **Switch windows** | Hold ⌘ and press Tab to see a preview of every window, most recent first; release ⌘ to go to the chosen one. It includes windows on other desktops, in full screen and minimized. You can change the shortcut | macOS reports when the shortcut is pressed and, until you choose, when you press Esc or let go of ⌘; Brisa doesn’t read what you type |
| **Edge notes** | A thin bar at the edge of the screen, on the right or the left, with a colored dot for each note. Move the pointer there to see their names and click one to write, with checkboxes, lists and the same formatting as the Notes app. Notes, File pocket and Clipboard history share one card when they’re on the same side: switch between them from the top of it. Click the dot of the open note to change its color or use an emoji instead. Notes with the same title are numbered. Drag a dot up or down to change the order, or use the note’s ⋯ menu. If you want, they sync with a folder of the Notes app, so you have them on your iPhone. They can also hide when an app is in full screen. | macOS reports when the pointer arrives. Notes doesn’t need to be open: Brisa opens it hidden for a few seconds when you open a note or save changes |
| **File pocket** | Drag files toward the edge of the screen and it opens by itself as they get close, to keep them at hand; then select what you need, as in Finder, and drag them out, one by one or all together, wherever you need them. It goes on the side you choose, with your notes or without them | macOS reports when you drag files. Brisa only remembers where they are |
| **Clipboard history** | The last 30 things you copied, at the edge of the screen: text, links, images and files. Click one, or choose it with the arrows and <kbd>Return</kbd>, to copy it and paste it where you’re typing; without the Accessibility permission it’s only copied. Choose the side and, if you like, a shortcut | Brisa looks at a number that macOS changes with each copy, and only reads what you copied when it changes |
| **Hide menu bar icons** | Choose which icons to put away: those of your apps and some of Apple’s, such as Wi-Fi, the battery, sound or Bluetooth. An arrow in the menu bar brings them out with a click, and they hide again by themselves after 5, 10 or 30 seconds, or only when you click. Right-clicking the arrow opens its options | Nothing runs while they’re hidden, except a check every half a minute if you hide the privacy indicator. Brisa only looks at whether you’re using one of them while they’re out |
| **Lock the keyboard** | Turns off every key, including volume and brightness, so you can clean it. The mouse and trackpad keep working, and you unlock it from the same switch, in the window or in the menu bar panel | macOS hands the keys to Brisa, which discards them. If Brisa closes, the keyboard works again |

- Scrolling, middle click, gestures, switching windows and locking the keyboard need the **Accessibility** permission. macOS asks for it when you turn them on.
- The two-button click works like `Emulate3Buttons` on Linux: when the first button goes down it waits up to 50 ms for the other. If you release it or start dragging, it stops waiting. A normal click reaches the app as is, without being copied. It only affects the mouse: trackpad clicks pass through untouched. It’s off by default. Mouse gestures wait the same time.
- Paused videos in full-screen Safari respond to clicks without turning anything on. The Live Text layer covers them and keeps the clicks; Brisa shifts the release by a few points so they reach the page. This only happens while that layer is there, and the check is done while you press, without delaying the click.
- Trackpad edges only count a finger that rests on the last 4 mm and moves about 6 mm along it. They don’t respond if you’ve just been typing (Brisa looks at how long ago the last key was, not which one), if you press or if there’s another finger. Once you’re sliding, your finger can drift in a little. The pointer stays still during the gesture. It doesn’t work on the edge of the Magic Mouse. The vibration needs a Force Touch trackpad; on others, everything works the same without it.
- Changing track and switching desktops happen once per slide. With windows, you pick by sliding and go to the one you chose when you lift your finger. Pasting something you copied and the timer also happen when you lift it, and only then: slide all the way back, move your finger away from the edge or press <kbd>Esc</kbd> to do nothing. If a corner is in use, taps there don’t click what’s underneath, but pressing does, and a slide that starts there doesn’t count as an edge.
- Switching tabs, undoing and moving the cursor send the usual shortcuts (⌃ Tab, ⌘ Z, ⇧ ⌘ Z and the arrows) to the app in front, so they depend on it: some apps redo with a different one. Nothing is sent while the keyboard is locked. Scrolling moves whatever is under the pointer. On the side edges it goes the same way as with two fingers, following “Natural scrolling” in macOS and Brisa’s own reversing; on the top and bottom ones, sliding right moves the page on.
- With edges of its own, the app in front when you put your finger down decides, even if another one comes up mid-gesture. macOS tells Brisa which app that is when you switch; if you haven’t added any, Brisa doesn’t even listen. When you add a browser, the bottom edge starts as switching tabs, and in an app that opens plain text, as undo; you can change it.
- Pasting from an edge uses the clipboard history, so it needs to be on, and sends <kbd>⌘V</kbd> to the app in front. While the keyboard is locked it’s only copied. Hold <kbd>⌥</kbd> while you slide to fine-tune the timer, 5 seconds at a time, from the minutes you chose; hold it from the start and it counts up from 5 seconds. There’s one timer at a time; you can remove it from the menu bar panel or with a short slide along the same edge, it isn’t saved if you quit Brisa, and it needs no notification permission. It rings until you close the card, for up to a minute, with one of the tones of the Clock app, which Brisa plays from macOS. It raises them about 10 dB, because they’re recorded quieter than music, without touching your volume. While it rings it pauses whatever is in “Now Playing” and resumes it when you close the card; for that, it only checks which apps are using the sound. It isn’t a timer of the Clock app: on the Mac, Apple gives other apps no way to set one. Brisa wakes up once a minute to update the number. If your Mac is asleep when it ends, it sounds when it wakes up.
- Off by default: move one finger in from an edge towards the center, quickly and in a straight line, and lift it to show your notes or do any of the corner actions, in every app alike. It looks a lot like moving the pointer; Brisa tells them apart because your finger lifts while still moving, and when in doubt it does nothing. The pointer is hidden for that instant and comes back where it was; if it wasn’t the gesture, it shows where you moved it.
- In a bright room, macOS turns the keyboard light off and doesn’t let you change it.
- Skipping moves 5 seconds per step. It goes to whatever macOS has in “Now Playing”, through `MediaRemote`, a private Apple framework, and depends on whether the app accepts it. If Music or Spotify don’t, Brisa asks them directly, and macOS asks for the Automation permission the first time. If YouTube in Safari doesn’t, Brisa moves the video’s progress bar, and the video has to be in the visible tab of a window. Brisa can’t see what’s playing.
- When switching windows, a quick tap goes back to the previous one without showing the panel. With the panel open: Shift goes backward, the arrows move, Return or Space choose, Esc cancels and Delete closes the window. You can also choose or close with the mouse.
- The shortcut can be any key with ⌘, ⌥ or ⌃, except ⌘ alone with a letter, number or sign: ⌘C or ⌘Q would stop working in every app. With ⌘ Tab, Brisa replaces the macOS app switcher and gives it back when you turn off the utility or quit. If Brisa were to close unexpectedly, it comes back when you open Brisa again or next time you log in.
- To see the windows on every desktop and jump to them, Brisa uses macOS functions that Apple doesn’t document: a future version could change them.
- Edge notes are saved on this Mac, in `~/Library/Application Support/Brisa/notas.json`. With syncing on, Brisa asks the Notes app to read and save them, and it’s Notes that sends them to iCloud. You don’t need to keep Notes open: Brisa opens it hidden when you open a note, closes it after about 12 seconds, and does the same after you make changes, leaving it about half a minute so iCloud can send them. Its icon shows in the Dock during that time, because macOS doesn’t allow hiding it. With Notes closed, a change made on the iPhone arrives when you open the note, or when you come back to a pinned one after five minutes; if you have Notes open yourself, it arrives within a few seconds.
- The shortcuts for the edge notes and the clipboard are off until you choose them in the options of each. The one for the notes brings out the bar on their side. With a letter, a number or a sign it needs two of ⌘, ⌥ and ⌃, so it doesn’t take keys away from other apps. macOS only tells Brisa about those combinations, and they need no permission.
- Up to 8 notes are shown; the rest are under “More…”, up to the 30 most recent notes in the folder. Checkboxes are real ones in the Notes app too: check them in Brisa, on the Mac or on the iPhone. Apple gives no direct way to do this, so Brisa uses the Notes app’s own checklist button, as a screen reader would, without bringing Notes to the front; that needs the **Accessibility** permission. Without it, checkboxes are sent as the characters ☐ and ☑. Notes doesn’t report when a checkbox changes, so Brisa looks at them when you open the note and when you come back from Notes. If you’re looking at another note in the Notes app, changes to checkboxes wait until you leave it.
- Formatting goes both ways with the Notes app: bold, italic, underline, strikethrough, fixed width, large text, links, colors, and bulleted, dashed and numbered lists. Titles and headings set in Brisa arrive in Notes as large bold text, not as its “Title” and “Heading” styles.
- Apple gives no way to create photos, tables, quotes, highlights, alignment or Notes’ own title styles from another app. In notes that have any of them you can edit the text in Brisa, and it changes only those words inside the Notes app, so everything else stays as it was; the formatting itself is changed in Notes. Photos and tables appear as a label that opens the note in Notes. This needs the **Accessibility** permission: without it, notes with lists, photos or tables are read-only, and Brisa can’t tell whether a note has quotes or highlights, so editing it could remove them. Shared notes are always read-only.
- Mouse gestures imitate trackpad events, which Apple doesn’t document: a future version of macOS could change them. They respect the gestures you have enabled in System Settings. While they’re on, the two buttons can’t be used to drag with the middle button.
- The pocket doesn’t move or copy anything when you drop a file on it: it only remembers where it is, in `~/Library/Application Support/Brisa/estante.json`. When you drag a file out to a folder, Finder decides as usual: it moves on the same disk and copies to another one, or with <kbd>⌥</kbd>. The pocket follows a file that is moved or renamed on the same disk. If it’s deleted, or moved to another disk, the pocket shows it as missing. If you prefer it to forget what you take out, turn that on in the options of File pocket. Brisa looks for the files when you open the pocket, add something or drag something out, not all the time. To see files coming, it asks macOS to report drags and releases, only while the pocket is on; nothing is recorded, and dragging anything else, such as a window or text, doesn’t open it. A file you pick up right next to the edge doesn’t open it either until you move it away and back, or reach the tab.
- The clipboard history starts when you turn it on: while it’s off, Brisa doesn’t look at what you copy. It’s never saved: text stays in memory and images in a temporary folder on your Mac, and everything is deleted when you quit Brisa or turn the history off. Passwords that a manager marks as secret aren’t kept, nor is what you copy on your iPhone with Universal Clipboard. A password copied from anywhere else looks like any other text, so it is kept; you can remove it from the list. Very large copies are skipped, and the oldest ones go to make room.
- The three-finger gesture, the trackpad edges and their vibration use `MultitouchSupport`, a private Apple framework, because macOS offers no other way. A future version of macOS could change it.
- Hiding icons uses the same switches as **System Settings → Menu Bar**, through macOS functions that aren’t documented, so a future version could change them. It’s been tested on macOS 27.3. From Apple, you can hide Wi-Fi, the battery, sound, Bluetooth, AirDrop, Focus, Screen Mirroring, Display and Now Playing; the clock, Control Center and the camera and microphone indicators stay, and Siri, Spotlight, Time Machine, VPN and Weather can only be removed in System Settings. App icons you had already turned off in System Settings stay off. Apple’s can be chosen even if you had removed them: they only come out with the arrow, and go back to how they were when you turn the utility off. The indicator that an app controls others, added in macOS 27.3, can also be hidden, but it’s off by default: it’s a privacy signal, and without it you won’t notice an app you don’t expect. macOS puts it back at times, such as after unlocking, so while that option is on Brisa checks every half a minute, using the Accessibility permission; a macOS update could stop it from working. If Brisa were to close unexpectedly, the hidden ones come back when you turn the utility off or quit; you can also turn them on in System Settings.
- “Look up” and “Three-finger drag”, in the trackpad settings, use the same gesture.
- When you turn off a utility, it stops running at that moment. Quitting Brisa turns them all off; just closing the window doesn’t, because Brisa stays in the menu bar.
- “Keep awake” turns off when you quit Brisa and isn’t remembered when you open it again.
- “Lock the keyboard” unlocks by itself when the screen locks, the Mac goes to sleep or you quit Brisa, so you can always type your password. The power button and Touch ID can’t be locked, and Caps Lock may still switch its light. If an app protects what you type, as in a password field, macOS still sends it the keys: Brisa tells you when that happens.
- If another app that does the same is open, such as Scroll Reverser or MiddleClick, Brisa tells you: use only one, because reversing twice leaves it as it was.
- When you go to 1.12.0 from an earlier version, macOS asks for the permissions once more, because the signature changes. From then on it’s always the same.

## What exactly it cleans

> [!CAUTION]
> **Proceed with caution.** What this table calls **Permanent** is deleted right away and can’t be recovered. What goes to the Trash can be recovered until you empty it. Brisa says so in each group before you select anything; check it, and if you’re not sure about something, don’t select it. Keep a backup, for example with Time Machine.
>
> You choose what gets deleted. Brisa comes as is, without any warranty, and as far as the law allows its author isn’t liable for damages arising from its use: see the [license](LICENSE.md#no-liability).

| Category | Where | Selected? | Destination |
|---|---|---|---|
| Caches | `~/Library/Caches`, `~/.npm/_cacache` | Yes | **Permanent**; apps create them again |
| Tool caches | `~/.cache` | **No**, with a warning: some tools keep keys or downloaded models there | Trash |
| Temporary files | `/private/tmp`, `/private/var/tmp` and the user’s temporary folder; only yours, untouched for 3 days and over 100 KB | **No** | Trash |
| Logs | `~/Library/Logs`, crash reports | Yes | **Permanent** |
| Xcode leftovers | `DerivedData`, `iOS DeviceSupport` | Yes | **Permanent**; Xcode creates them again |
| Xcode archived versions | `Archives` | **No**: they’re needed to read crashes of what you’ve already released | Trash |
| Simulators | The ones that are shut down, with their apps and data | **No** | **Permanent** |
| Simulator systems | Versions of iOS, watchOS and others downloaded by Xcode; they usually count as “System Data” | **No**, with a warning | **Permanent**; download them again in Xcode |
| Leftovers from uninstalled apps | `~/Library` folders with the identifier of an app that’s no longer there | **No**, with a warning | Trash |
| Trash | `~/.Trash` | **No** | **Permanent** |

> [!WARNING]
> **Simulator systems:** when you remove one, its simulators stop working until you download it again.
> **App leftovers:** there may be data of yours, such as Docker databases or saved games. They’re only offered if no app from the same developer remains, but review each folder.

Left out on purpose:

- **Apple caches**, except Safari’s.
- **Caches of open apps.** This is checked again right before cleaning.
- **“Purging” memory.** macOS fills it again right away; what helps is closing apps.
- **The DNS cache and `sleepimage`.** They need administrator permission and don’t free useful space.
- **`.DS_Store` files.** They take almost no space and store how you view each folder.

## Development folders

A folder only counts if it sits next to the file that proves it can be recreated. A random `build` or `vendor` isn’t touched.

| Language | Folders | Recognized by |
|---|---|---|
| Python | `.venv`, `venv`, `env` | `pyvenv.cfg` inside |
| Python | `.tox`, `.nox` | `tox.ini`, `noxfile.py` or `pyproject.toml` |
| JavaScript and TypeScript | `node_modules`, `.next`, `.nuxt`, `.svelte-kit`, `.turbo`, `.parcel-cache`, `.angular` | `package.json` |
| Go | `vendor` | `go.mod`, and `modules.txt` inside |
| Rust | `target` | `Cargo.toml` |
| Java and Kotlin | `target`, `build`, `.gradle` | `pom.xml` or Gradle files |
| Swift | `.build`, `Pods` | `Package.swift` or `Podfile` |
| C and C++ | `build`, `cmake-build-*` | `CMakeCache.txt` inside |
| .NET | `bin`, `obj` | `*.csproj`, `*.fsproj` or `*.vbproj` |
| PHP | `vendor` | `composer.json`, and `autoload.php` inside |
| Dart and Flutter | `.dart_tool`, `build` | `pubspec.yaml` |
| Elixir | `_build`, `deps` | `mix.exs` |
| Zig | `.zig-cache`, `zig-out` | `build.zig` |
| Terraform | `.terraform` | `*.tf` |

It also includes each tool’s shared downloads, such as `~/go/pkg/mod`, `~/.cargo/registry` or `~/.gradle/caches`.

- If the folder is tracked by Git, it isn’t offered.
- The search goes up to eight levels deep and doesn’t enter hidden folders or `~/Library`.

### Git history

Removing a `.git` deletes **all the local commits** of that project; the files stay. That’s why:

- it’s never selected by default;
- it shows changed files, stashed changes, commits and tags you haven’t pushed, and whether there’s no remote; if Git can’t answer, it says so;
- it’s locked if any worktrees depend on it;
- it asks you to accept a warning before continuing.

## Organize

**Files by type** sorts loose files into Images, Videos, Audio, Documents, Code, Data, Archives, Executables, Fonts, Torrents and Other. The folders are named in the app’s language. It doesn’t enter subfolders or touch hidden files, links or unfinished downloads.

**Projects by technology** detects Django, FastAPI, Python, Next.js, React, Vue, Node, Rust, Go, C-Cpp, Swift, PHP, Java, .NET, Flutter and Fullstack. None is selected, because moving a project can break saved paths and virtual environments. Projects with Git worktrees aren’t moved.

- You can start from Home, Organize or the menu bar. All three share the same history and never organize two things at once.
- It never overwrites: if the name exists, it adds a number and tells you first.
- Files locked in Finder are skipped, and the proposal says so.
- **Undo** reverts the last organization of each folder. The 20 most recent are kept. It tells you which files aren’t there any more and which came back with another name.
- It doesn’t accept your whole home folder, `~/Library`, hidden folders, Git repositories or folders inside one, or folders that are a project. iCloud Drive is fine.

## Safety

- **Allowlist.** Only items directly inside known folders are removed; everything else is rejected.
- **No shortcuts.** Paths are resolved before acting, so a symbolic link can’t redirect a deletion.
- **Double check.** What was seen in the search is verified again when acting.
- **Trash first for anything that could be yours.** Only what apps create again, logs, simulators, their systems and emptying the Trash are permanent, and pressing Return never confirms it.
- **System processes locked.** Closing an app is a normal quit, which lets you save. Forcing it is separate and asks for confirmation.
- **Leftovers that may contain your data** appear unselected when uninstalling.
- **No telemetry.** Brisa only connects to GitHub, and only when you click: to ask for the number of the latest version and, if you choose to update, to download it. It sends no data about you or your Mac, though GitHub sees your IP address, as with any website.

## Releases

Published versions are in the repository’s **Releases** tab, and the changes in each one in [CHANGELOG.md](CHANGELOG.md).

### Check for updates

Click **Check for updates** in Settings, or choose it from the Brisa menu or the ⋯ menu in the menu bar panel. If there’s a new version, **Update Brisa** downloads it, replaces the app and opens it again. Brisa never checks or updates on its own.

Before replacing anything, it checks that the new app is signed with the same certificate as Brisa’s releases, hasn’t been changed, and is the version announced. If anything doesn’t match, your version stays as it was. It works with Brisa in `/Applications` or `~/Applications`, from version 1.12.0; to go from an earlier one, install it by hand once, as explained below.

### Download and install

1. Download [`Brisa.dmg`](https://github.com/sergionvte/Brisa/releases/latest/download/Brisa.dmg), always the latest version, and open it.
2. Drag Brisa to the Applications folder next to it.

If you want to check that the file arrived intact, download [`Brisa.dmg.sha256`](https://github.com/sergionvte/Brisa/releases/latest/download/Brisa.dmg.sha256) to the same folder and run this in it:

```bash
shasum -a 256 -c Brisa.dmg.sha256
```

The `Brisa-X.Y.Z.zip` in each release is the one Brisa downloads to update itself; you don’t need it.

> [!IMPORTANT]
> Releases are signed with Brisa’s own certificate, which isn’t from Apple, and **aren’t notarized by Apple**, so macOS may block them on other Macs. Distributing them without warnings requires a *Developer ID* certificate and notarization. Until then, on another computer it’s best to [build from source](#from-source).

### Version numbers

They follow [SemVer](https://semver.org), `MAJOR.MINOR.PATCH`:

- **MAJOR:** something you already used changes, or the minimum macOS version goes up.
- **MINOR:** new features.
- **PATCH:** fixes.

### Publishing a version

1. Change `MARKETING_VERSION` in `project.yml` and add 1 to `CURRENT_PROJECT_VERSION`.
2. Add the `## [X.Y.Z]` section to `CHANGELOG.md`; it becomes the release text.
3. Have the “Brisa” certificate in your keychain: releases must always be signed with the same one, set in `Core/UpdateInstaller.swift`, or installed versions will refuse to update.
4. Prepare the files in `dist/`, without publishing anything:

   ```bash
   Tools/release.sh
   ```

5. Commit, push to `main` and publish. This needs the [GitHub CLI](https://cli.github.com), signed in:

   ```bash
   Tools/release.sh --publicar
   ```

The script runs the tests, builds, verifies the signature and creates `Brisa.dmg` to install it, the `.zip` that installed copies update from, and their SHA-256 checksums. With `--publicar` it also creates the `vX.Y.Z` tag and the release. It stops if there are uncommitted changes, unpushed commits or a repeated version.

## Resource usage

| Situation | Processor | Memory |
|---|---|---|
| Started with the Mac, nothing opened yet | No noticeable activity | about 19 MB |
| Window closed after using it | No noticeable activity | between 45 and 66 MB, depending on what you opened |
| Window open in Home or in Apps → Open | between 0.5% and 1.1% of one core | between 45 and 57 MB |
| Window open in Utilities or Settings | up to 0.1% of one core; around 10% while a gesture animation is in view | between 45 and 77 MB |
| “Edge notes” on, without opening them | No noticeable activity | included in “Window closed” |
| “Clipboard history” on | less than 0.05% of one core | less than 1 MB more, plus what you copy: up to 3 MB of text |
| Opening the window and scanning the Mac | around 0.5 s of one core | included in the window rows |
| Preparing 1,000 files to organize them | about 0.03 s of one core | less than 10 MB while it does it |
| Writing in a note | less than 0.01 s of one core per letter, even in 400-line notes | 1 to 15 MB more while you write, depending on how long it is |
| Keyboard locked | No noticeable activity | less than 1 MB more |
| Syncing a note with your iPhone | about 0.01 s of one core each time; every 10 seconds only if you have Notes open yourself | the Notes app takes about 77 MB more for the seconds it’s open |
| Menu bar panel open, updating every second | less than 1% of one core | about 40 MB |
| “Switch windows” panel open, with 4 windows | about 0.15 s of one core each time it opens | about 9 MB more; when it closes, only the previews remain, under 1 MB per window |

Measured on a MacBook with an M2 and 8 GB, with the final build. What makes it possible:

- **Nothing in view, nothing running.** `Monitor` only has a timer while Home, Apps → Open or the panel are visible. The list of apps, the most expensive part, is only read while it’s shown. If memory runs low, macOS sends a notification.
- **No large images.** The background is a flat color, and there are no gradient borders, which took up to 20 MB each.
- **Closing the window releases the interface** within a few seconds.
- **Nothing moves by itself.** Animations respond to something you do and then end, except the ones that show a gesture, which repeat only while they’re in view with Brisa in front; the memory and processor curves are Core Animation layers.
- **Only what changes is redrawn.** Each meter is a separate view, and readings are rounded to what’s shown.
- **It remembers which app each process belongs to** instead of asking on every reading.
- **The window panel is created when it opens and released when it closes.** Only the previews of the 16 most recent windows stay in memory, at the size they’re shown, and they’re only renewed when the panel opens: between uses, nothing keeps watching.

## Development

### Structure

| Path | Contents |
|---|---|
| `Core/` | Logic without interface: safety, search, cleaning, organizer, processes and meters |
| `App/` | SwiftUI interface, menu bar, themes, icon and translations |
| `Tests/` | Tests for `Core`, using temporary folders |
| `Tools/` | `test.sh`, `install.sh`, `release.sh`, `pagina.py`, which writes the website in both languages, `capturas.sh`, which takes its screenshots in every theme with made-up figures, and `compartir.swift`, which draws the preview image shown when the site is shared |
| `docs/` | The [website](https://sergionvte.github.io/Brisa/), design, plan (in Spanish) and images |
| `project.yml` | Project definition for XcodeGen |

`Brisa.xcodeproj` isn’t in the repository because it’s generated. To work in Xcode:

```bash
xcodegen generate && open Brisa.xcodeproj
```

### Tests

```bash
Tools/test.sh
```

It builds once and runs the groups in parallel. They work in temporary folders and don’t touch your files.

### Adding things

- **A text:** write it in Spanish with `String(localized:)` and add its English version to `App/Localizable.xcstrings`.
- **A language:** a new `Rule` in `Core/DevFolders.swift` and its case in `Tests/DevFoldersTests.swift`.
- **A folder to clean:** `cleanupRoots` or `singleFolders` in `Core/SafetyPolicy.swift`, with its test.
- **A theme:** a case in `App/Theme.swift`.
- **An interface icon:** a case in `App/BrisaIcon.swift`, on a 24-point grid.
- **The app icon:** `App/AppIcon.icon` opens with Icon Composer, included in Xcode.

Any action that moves or deletes must go through `FileOperations`, so the dry run can try it first.

## How it grew

| Date | What arrived |
|---|---|
| December 22, 2026 | **A lighter Mac.** Cleaning thoroughly, freeing up memory and closing what isn’t in use, always seeing what would be deleted. |
| December 23 | **The small things.** Middle click with both buttons, as in Linux Mint, scrolling your way and a Mac that stays awake. |
| December 26 | **The edges of the trackpad.** Volume and brightness with one finger, right at the edge so they don’t go off while you work. |
| December 28 | **Everything within reach.** Previews of your windows, like Alt + Tab on Windows, and notes at the edge of the screen. |
| January 1, 2027 | **One gesture and done.** Pasting something you copied or setting a timer without lifting your hand from the trackpad. |

## FAQ

**“System Data” takes up a huge amount. Can it be cleaned?**
Partly. macOS mixes caches, simulator systems, containers and app data there; Brisa covers the ones that can be identified safely. What appears as “macOS” is the system itself and isn’t touched.

**I’ve cleaned and I still have the same space.**
Some of what you selected went to the Trash: empty it. macOS can also take a while to update the figure.

**Why is a cache locked?**
Its app is open. Click **Quit** next to it: once it closes, Brisa looks again and keeps what you had checked.

**Why does Safari seem to use so little memory?**
macOS runs tabs as separate processes and Brisa doesn’t add them up.

**I removed a `.venv` or a `node_modules`. How do I get it back?**
Put it back from the Trash or use the command Brisa shows next to each folder.

**I can’t uninstall an app.**
If it belongs to the administrator, Brisa doesn’t have permission. Drag it to the Trash from Finder.

**Where do I ask for help?**
Write to [brisa.support@icloud.com](mailto:brisa.support@icloud.com), or use **Email support** in Settings or the Help menu.

## License

[PolyForm Noncommercial 1.0.0](LICENSE.md): Brisa is **source available** and free for personal use. It isn’t “open source”, because commercial use isn’t allowed.

- **You can** use it for free for personal purposes, read the code, modify it and share your version for free, keeping the license and the [notice](NOTICE.md). Schools, charities and public institutions can use it too.
- **You can’t** sell it, include it in something you charge for or use it at a company without permission. If you need to, [open an issue](https://github.com/sergionvte/Brisa/issues).
- **The name and the icon aren’t included:** if you share a modified version, give it others.
- **Future versions** may have a different license. The ones already published under this one keep it.

This is a summary; what counts is the [`LICENSE.md`](LICENSE.md) file. Bug reports and ideas are welcome, but [code isn’t being accepted](CONTRIBUTING.md) for now.

---

One of [my tools](https://github.com/sergionvte/tools).
