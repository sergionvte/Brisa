# Changelog

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [SemVer](https://semver.org).

## [2.10.0]

Cleaning now says plainly what you can get back and what you can’t.

### Added
- **Clean** opens with a reminder to proceed with caution, and each group says whether it can be recovered from the Trash or can’t be recovered, before you select it.

### Changed
- The summary next to the button only has two destinations, “Can’t be recovered” and “Goes to the Trash”. Caches and logs used to be listed as “Comes back by itself”: apps do create them again, but what’s deleted can’t be recovered.
- The button for caches and logs says “Delete” instead of “Free up”.
- The welcome window also mentions it.

## [2.9.0]

A direct way to ask for help.

### Added
- **Support**, in Settings and in the Help menu: it opens a new email to brisa.support@icloud.com with your Brisa and macOS versions in the subject. Nothing is sent until you send it.

## [2.8.1]

Copying text from your notes works again.

### Fixed
- Copying, cutting or dragging text out of an edge note no longer leaves the clipboard empty. With nothing selected, what you had copied stays there.

## [2.8.0]

A timer you can hear over your music, easier to remove, and edges that keep what you chose.

### Added
- With a timer running, the menu bar panel shows when it ends and a button to remove it. While memory is tight, that notice comes first and the option stays in the ⋯ menu.

### Changed
- Choosing something in the clipboard history, with a click or Return, now pastes it where you’re typing as well as copying it. It needs the Accessibility permission; without it, or with the keyboard locked, it’s only copied.
- The timer’s alarm is louder: the macOS tones are recorded about 10 dB below today’s music, and Brisa raises them without distortion and without touching your volume. While it rings, it pauses what’s playing and resumes it when you close the card.
- With a timer running, sliding along its edge starts at removing it, and shows how long is left. Keep sliding to set a new one.
- The trackpad in Settings now looks like a trackpad: each edge and corner is marked in color, or left hollow if it does nothing, with its name beside it.
- The animation above the trackpad drawing starts about three times sooner when you point at an edge or corner.
- Lifting your finger no longer changes what you chose by accident: a last step as you lift doesn’t count if your finger was still. It applies to the timer, to pasting and to switching windows.

### Fixed
- On the right edge, the notes bar no longer crosses from the middle of the screen when you open it with its shortcut. It comes out of the edge.
- Holding Option from the start of the gesture now counts from 5 seconds up. Before, the first step always jumped to 1 minute, and there was rarely enough edge left behind your finger to go below it.
- With Option, sliding all the way back also leaves the timer unset, as it does with minutes. It used to stop at 5 seconds.

## [2.7.0]

Paste something you copied and set a timer from a trackpad edge, and gestures that understand you better.

### Added
- **Paste something you copied**, from a trackpad edge: slide to go through your clipboard history and lift your finger to paste the one you chose where you’re typing. It needs Clipboard history on.
- **Set a timer**, from a trackpad edge: the minutes pass along a ruler as you slide, from 1 to an hour and a half, and you see when it will end. Hold Option while you slide to fine-tune the seconds, 5 at a time, from the minutes you chose. Lift your finger to start. The time left shows in the menu bar. When it ends, a card stays on screen until you close it or add 5 minutes, and it rings for up to a minute. Choose from eleven tones of the macOS Clock, or no sound.
- To change your mind in either, slide all the way back, move your finger away from the edge or press Esc.
- Mark an edge note with an emoji instead of a color: click its dot at the top of the card.
- Notes with the same title are numbered (#2, #3…), so you can tell them apart. The number only shows in Brisa: the note doesn’t change.

### Changed
- Edge notes, the file pocket and the clipboard history share one card when they’re on the same side. Switch between them from the top of it, without going back to the edge; if you pinned it, it stays in place.
- At the edge of the screen there’s now a single bar, with a colored dot for each note. Names show as you move over them.
- Moving a finger in from an edge towards the center is no longer experimental. It tells the gesture from moving the pointer by how your finger lifts: still moving, or after slowing down. It accepts a less straight line, lets your finger rest on the edge for a moment first, and the pointer no longer travels with your finger: it’s hidden for that instant and comes back where it was.
- Sliding along an edge no longer stops halfway if your finger drifts in a little.
- While you slide, Brisa only puts the pointer back when it’s needed instead of at every movement, which was the most expensive part of the gesture.
- In Spanish, the app and its website now use Mexican Spanish.
- Looking for what can be cleaned takes about a third of the processor and battery it did, and preparing a folder to organize it, about half.

### Fixed
- The durations of Keep awake, in the menu bar panel, appeared without their names.
- Pressing Esc to cancel switching windows could bring out the edge notes, if they had a keyboard shortcut. It came with 2.6.2.

## [2.6.3]

Gesture drawings that use about half the processor and battery, and quicker edge tabs.

### Changed
- The drawings that show each gesture use about half the processor and battery: what doesn’t change is painted only once, and they move at 30 frames a second instead of 60.
- Edge tabs and the file pocket come out 40 ms sooner when you reach the edge.

## [2.6.2]

The clipboard history starts from zero, and Esc always cancels.

### Fixed
- When you turned on the clipboard history, it also kept the last thing you’d copied while it was off. Now it only keeps what you copy from then on.
- Esc cancels switching windows from the first moment, even before the previews appear. You stay in the window you were in.

## [2.6.1]

Switching windows, without the wait.

### Added
- The welcome says that everything happens on your Mac: Brisa only connects to the internet when you check for or download a new version. It also says that, if you choose to see your notes on your iPhone, they go through the Notes app. Open it again from Help › Welcome to Brisa.

### Changed
- The window switcher appears in about half the time, and the first time is as quick as the rest.
- It jumps as soon as you let go of the key: macOS tells Brisa, instead of Brisa checking 60 times a second.

### Fixed
- An app that isn’t responding no longer holds up the window switcher. If it answers late, its windows are added at the end.

## [2.6.0]

The last things you copied, at the edge of the screen, and a menu with the utilities you choose.

### Added
- **Clipboard history.** The last 30 things you copied, in a tab at the edge of the screen: text, links, images and files. Click one to copy it again. It has its own side and, if you like, its own shortcut. It’s deleted when you quit Brisa, and it skips the passwords that a manager marks as secret. It’s off until you turn it on.
- At the top of Utilities, choose which ones are in the menu bar panel, up to eight, and drag them into the order you want. The panel gets shorter when you choose fewer.

### Changed
- The file pocket is now a utility of its own: you can use it without the edge notes, and put it on the other side of the screen.
- The pocket’s tab has stitching, like the pocket of a pair of trousers, so you don’t mistake it for a note. At rest, what shows at the edge is striped. Before, it used the theme’s color, which could be almost the same as a note’s.

## [2.5.0]

Every gesture shows you how it’s done.

### Added
- Animations that show how to use each thing. A trackpad with the finger making the gesture and, next to it, a small Mac where you see what it does, in the style of System Settings. In Trackpad edges, point at an edge or a corner to see its own, or at an option of its menu to see it before you choose it. Also in reverse scrolling, middle click, mouse gestures, window switching, edge notes, the pocket and hiding menu bar icons. They repeat while you’re looking at them, and stop when Brisa isn’t in front. With Reduce Motion, you see a still picture.
- In Settings, choose whether the menu bar icon changes to a warning when memory is tight or always stays the same.

### Changed
- Clean → Projects finds your projects several times faster, with half the processor use: in a folder with 19, from 8 seconds to a little over 1.

### Fixed
- The contents of the window adapt when you make it narrower. Before, they kept their width and were cut off on both sides.

## [2.4.0]

The pocket opens as soon as you bring files close to it, and smoothly.

### Added
- A license: [PolyForm Noncommercial 1.0.0](LICENSE.md). Brisa is free for personal use, and its code can be read, modified and shared, but not used commercially. The name and the icon aren’t included.

### Changed
- The pocket opens as you bring files close to it, without having to aim for its tab. Dragging anything else, or a file picked up right next to the edge, doesn’t open it.
- Notes and the pocket open and close faster.

### Fixed
- The pocket no longer stutters as it opens for files being dragged.
- Notes and the pocket no longer open in slow motion when the Mac is busy.

## [2.3.0]

The file shelf is now called Pocket. It opens by itself, and you select several files in it as in Finder. This version also protects your data better and fixes what a full review of the app found.

### Added
- In the pocket, choose files with the arrows, open them with Return and add the ones you’ve copied in Finder with ⌘V.
- A keyboard shortcut, off until you choose one, that brings out the edge notes and the pocket from any app. Choose with the arrows, open with Return and close with Esc.
- Check or uncheck a box in an edge note with ⇧⌘U, also with VoiceOver.
- Organize also recognizes PHP, Java, .NET and Flutter projects.
- Select several files in the pocket as in Finder: draw a box from any gap, or click with ⌘ or ⇧. Drag one of them to take them all, or use the “Take out” button. ⌘A selects all, Esc clears the selection and Delete removes them from the pocket, never from your Mac.
- Undo what you remove from the pocket, step by step, with ⌘Z or the “Undo” button, while it’s open.
- Copy files from the pocket with ⌘C to paste them in a folder, an email or a chat, without dragging. Also with VoiceOver.
- Hold the pointer over a file to read its full name and folder.

### Changed
- The shelf is now called Pocket. Your files are still in it.
- Drag files to the edge where your notes are and the pocket opens by itself: drop them anywhere on it, without aiming for its tab. It doesn’t take the keyboard from the app you’re dragging from.
- The pocket closes as soon as the pointer leaves it. Pin it to keep it open.
- “Take out” takes only what you’ve selected, even if it’s a single file, and says how many when one is missing.
- A file you drop again moves to the front, and the pocket tells you it was already there.
- Files deleted while the pocket is open are marked when you come back to it.
- If you have a pinned note, the note stays, and you can drop files on the “Pocket” tab.
- `~/.cache` is no longer selected and goes to the Trash instead of being deleted: some tools keep keys and downloaded models there.
- The switch windows shortcut no longer accepts ⌘ alone with a letter, a number or a sign, because it took ⌘C or ⌘Q away from every app.
- The menu bar panel offers the same as Home when there’s little to clean but a lot to review.
- Leftovers from uninstalled apps show the app’s name, and Xcode’s archived versions have their own name.
- Utilities, Settings and the longest titles fit in the smallest window, also in English.

### Fixed
- A damaged or unreadable notes, pocket or history file is set aside instead of being overwritten, and one damaged note no longer takes the rest with it. If a note can’t be saved, Brisa says so and tries again.
- A note could appear several times in the Notes app when Notes created it without answering.
- Git history: stashed changes, tags and commits outside any branch count as work you’d lose, and if Git can’t answer Brisa no longer says that everything is pushed.
- Files that have just been copied with an old date are no longer offered as temporary.
- Organize no longer accepts a folder inside a project. Undo works for each folder, says what couldn’t come back or came back with another name, and also removes folders where Finder has left its hidden file.
- Deleting at the start of a list line removes the whole mark, pasted lists don’t repeat it, line breaks from other systems no longer break the note, and numbers from 100 on are no longer cut off.
- Emptying a synced note says that it’s still the same in Notes, and offers to delete it there.
- Changing whether the display can turn off no longer restarts the time left in “Keep awake”.
- Removing an app from the trackpad edges no longer turns the utility on.
- Locking the keyboard explains which permission is missing.
- Switching windows could quit Brisa if macOS listed the same window twice.
- When an app doesn’t quit from Clean, Brisa tells you.
- With “Reduce motion”, rows no longer fly away, and searching for an app or scanning again no longer animates them.
- Updating waits for project folders to finish being removed.

## [2.2.0]

Edge notes now show and keep the formatting of the Notes app, and have a shelf next to them to keep files at hand while you move them around.

### Added
- Formatting in edge notes: bold, italic, underline, strikethrough, fixed width, titles, headings, links and colors look as they do in the Notes app. Add them from the new “Aa” menu, or with ⌘B, ⌘I and ⌘U.
- Bulleted, dashed and numbered lists, with items inside others: press Tab to move one in and ⇧Tab to move it out.
- Notes with photos, tables, lists, quotes or highlights can now be edited in Brisa: it changes only the words you touch in the Notes app, and leaves the rest as it was. Photos and tables show as a label; click it to open them in Notes. In these notes, formatting is changed in Notes. This needs the Accessibility permission.
- File shelf: drag files or folders to the edge of the screen and drop them on “Shelf”. They stay where they are; Brisa only remembers them.
- Drag them out of the shelf, one by one or all together, to a folder, an email or a chat. They stay on the shelf, which follows them to their new place, even if they’re renamed.
- Double-click to open one, or right-click to show it in Finder or remove it from the shelf. Removing it never deletes the file.
- If you prefer, files can leave the shelf when you take them out. It’s off by default, in Utilities → Edge notes, where you can also turn off the shelf.

### Changed
- Edge notes open much taller (560 points instead of 350), with room for more lines.
- Typing in a long edge note uses less than half the processor and about 17 times less energy: only the line you change is reviewed, not the whole note.

## [2.1.0]

Checkboxes in edge notes are now real checkboxes in the Notes app.

### Added
- Checkboxes in edge notes are now real checkboxes in the Notes app, and can be checked in Brisa, on the Mac or on the iPhone. Marks made on both sides are combined. Checklists created in the Notes app can be edited in Brisa. This needs the Accessibility permission; without it, they’re still sent as ☐ and ☑.
- Notes already synced with ☐ and ☑ are converted the next time Brisa syncs.
- “Move up” and “Move down” in the menu of an edge note, besides dragging its tab.

### Changed
- Syncing with the Notes app is about three times faster and uses much less processor, and checking a box is sent almost at once if Notes is open.

### Fixed
- In long edge notes, the text no longer jumps up while you type, for example when you press Space after a word macOS suggested, or when a change arrives from the Notes app.
- Holding ⌥ while you change the volume from a trackpad edge now shows the macOS indicator, and it stays open while you slide.

## [2.0.0]

Brisa has a new look and simpler screens: you always see what will happen next to what you choose.

### Changed
- In Utilities → Edges, the drawing of the trackpad is now the only control: each edge, corner and inward gesture shows what it does and is changed right there. The lists that repeated it below are gone, and nothing you had chosen changes.
- The drawing works with the keyboard (Tab to enter, arrows to move, Space to open the menu) and with VoiceOver.
- The explanation of the inward gestures only appears when one is on.
- In Clean, “What will happen” is always next to the list, in Mac and in Projects, instead of a preview sheet: how much space you’ll have, what comes back by itself, what goes to the Trash and, by name, what is lost forever. It changes as you check things, and the result shows up in the same place.
- When you click, Brisa repeats the dry run. If something can’t be cleaned anymore, nothing is deleted: it’s unchecked and you see why before clicking again.
- “Free up space” in Home is now “Review” and opens Clean with what’s safe already checked, like the one in the menu bar panel.
- After cleaning, nothing is left checked.
- New look: flat backgrounds, new colors in the six themes, rounded titles, and switches, checkboxes and buttons of its own. What’s on is filled with the theme color, and measurements end in a curl, like a gust of wind.
- Motion only when you do something: the color crosses what you turn on and leaves on the other side when you turn it off, what was cleaned leaves with the wind, and a gust is drawn at the end. Nothing moves by itself, and with Reduce Motion there are no gusts.
- The gust rolls as it moves forward and settles at the end. The bars draw themselves once when you open a screen, and their curl opens and closes when you check something or move the pointer over them.
- In the sidebar and in the selectors, the background slides to what you choose, and the icon of the section sways once. Switches and checkboxes give a little when pressed.
- With a wide window, Clean shows how much each row weighs next to the others.
- Home shows the disk as a full-width line that ends in a curl, instead of a ring, and says next to it what would be cleaned, part by part, with a single button to review it.
- The memory and processor curves are now in Apps → Open. Home keeps how much each one is using.
- The sidebar only has the five sections and Settings; it no longer repeats the nine utilities. Open each one from Utilities, and go back with the arrow, <kbd>Esc</kbd> or by clicking Utilities.
- Each screen is a single panel, without cards inside it.
- Organize shows “What will happen” next to the list instead of a preview sheet, and the result, with “Undo last”, in the same place. The dry run is repeated when you click: if something changed, nothing is moved.
- Apps → Open has the state of the memory next to the list. An app you close leaves with the wind, and its gap stays until you move the pointer away, so nothing shifts under it. Brisa notices that an app has closed sooner.
- Forcing an app to quit and uninstalling are decided in that same column, without separate windows. Pressing Return never confirms them.
- When uninstalling, leftovers have clear names, such as Caches or Preferences, and you can see the total. If the app is open, you can quit it right there.
- In Utilities, the options of the one you choose are next to the list. Only Trackpad edges and Hide menu bar icons open their own screen.
- New app icon and menu bar icon: a gust that curls at the end.
- The title of each screen stays in place while the rest scrolls, with its tabs and “Refresh” next to it, always in the same spot. The search field for installed apps is there too, above the list.
- The sidebar, the tabs and the lists respond to the first click even when another app is in front.
- The line between the sidebar and the panel is gone. To hide the sidebar, use the View menu.
- When the pointer is over a button, a gust runs along its edge and curls around the corner, without touching the text. Buttons that delete for good don’t have it.
- The menu bar panel has the new look: plain tiles for the folders, utilities that are off are just an outline, and the bars show how much each app or group weighs. An app you close leaves with the wind, and organizing ends with a gust.
- When organizing from the panel, what can’t be moved comes first, with the reason, and “One by one…” is next to “Organize”.
- In the panel, the processor and the disk are only figures, and the “Utilities” heading is gone: “Open Brisa” was already there. The options of each utility are still in its context menu.
- Edge notes, the welcome screen and Settings have the new look too. The tab of the open note stands out, and in Settings each theme shows its background with its gust.

### Added
- Language in Settings: automatic, Spanish or English. It’s the same setting macOS keeps for Brisa, and you see the change when Brisa reopens.
- In the panel, right-click “Awake” to choose for how long.
- In Clean, “Quit” next to what can’t be cleaned because its app is open. Once it closes, Brisa looks again and keeps what you had checked.

## [1.21.0]

### Added
- Edge notes can be reordered: drag a tab up or down and it stays there, also after syncing with the Notes app. A click still opens the note, and VoiceOver has “Move up” and “Move down”.

### Changed
- The menu bar arrow turns as the icons come out or go away, and they now start hiding right after the click instead of a moment later when the privacy indicator is one of them.

## [1.20.0]

### Added
- Experimental, off by default: move one finger in from an edge of the trackpad towards the center to show your notes or do any of the corner actions. Turn it on in Utilities → Edges.
- “Show notes” is also available for two taps in a corner.
- “Hide menu bar icons”, in Utilities, off by default: choose which icons to put away, from your apps and from Apple (Wi-Fi, battery, sound, Bluetooth, AirDrop, Focus, Screen Mirroring, Display and Now Playing), and bring them out with an arrow in the menu bar. They hide again by themselves. It uses the switches in System Settings → Menu Bar, so macOS asks you to choose a folder the first time. The clock, Control Center and the camera and microphone indicators can’t be hidden.
- The macOS 27.3 indicator that an app controls others can also be hidden. It’s off by default and comes with a warning, because it’s a privacy signal.

## [1.19.0]

### Added
- The edges and corners of the trackpad can do something different in each app. Add an app in Utilities → Edges and change only what you want; the rest stays as in all apps.
- More things to do from the edges of the trackpad: switch tabs, undo and redo, move the text cursor, scroll the page (on the sides, in the same direction as your trackpad) and change the keyboard light. Your current edges stay as they are until you choose.
- Hold ⌥ while sliding to change volume and brightness in quarter steps.
- Choose how sensitive the edges are: gentle, normal or fast.

## [1.17.0]

### Changed
- Freeing up space takes two clicks: “Free up space” in Home and confirm. Caches, logs and Xcode leftovers are now deleted right away instead of going to the Trash, so the space is free as soon as it finishes. The Return key never confirms it.
- The preview is shorter: how much you’ll free up and one row per kind of file, with the detail a click away. The sheet fits what it shows.
- Home shows the disk in a ring, with what you can free up in a lighter shade. When there’s little to clean but a lot to review, it offers that instead.
- In Clean, each row says what it is in one line, and warnings no longer fill it with color.
- Temporary files are no longer selected for you, and still go to the Trash. Empty ones, which macOS services and apps keep reserved, aren’t listed anymore.
- “Review” in the menu bar panel opens the preview directly.

## [1.16.1]

### Fixed
- Edge notes now do hide over an app in full screen when you turn that option on. In 1.16.0 they usually stayed visible.

## [1.16.0]

### Added
- Choose which side of the screen edge notes are on: left or right.
- Edge notes can hide when an app is in full screen. It’s off until you turn it on, on the “Edge notes” screen.

## [1.15.0]

### Added
- Choose what each edge of the trackpad does, or turn it off: volume, brightness, skipping forward or back in what’s playing, changing track, switching desktops or switching windows. All four edges can work at once.
- Trackpad corners: tap one twice to pause, change track, mute, go back to the previous window, open Mission Control or lock the screen. They’re off until you choose something.
- Each utility has its own screen in the sidebar, with its switch and all its options. A dot marks the ones that are on. “Options…” in the menu bar panel goes straight to that screen.

### Changed
- The switch between side edges and top and bottom edges is gone, because each edge now has its own menu. Your volume and brightness stay where you had them.

## [1.14.0]

### Added
- “Lock the keyboard”, in Utilities and in the menu bar panel: turns the keyboard off so you can clean it, and back on with the mouse. It also unlocks by itself when the screen locks, the Mac goes to sleep or you quit Brisa, and the menu bar icon changes while it’s locked.

### Changed
- The note card is now solid, in the color of your theme, instead of glass. An open note uses about 6 MB less memory.
- Writing in long notes takes far less work: in a 400-line note, about a third of the processor time and a seventh of the energy it took in 1.12.0; with 100,000 characters, about a tenth of the time. Brisa now goes over only the line you change, not the whole note.
- While you write, notes are saved to disk every two seconds instead of about twice a second. Closing the note still saves it right away.

## [1.13.0]

### Added
- New look for the notes at the edge: a glass card that lets the colors behind it through, with a dot in the note’s color, a larger title and drawn checkboxes and bullets.

### Changed
- You no longer need the Notes app open to use your notes. Brisa opens it hidden for a few seconds when you open a note, and again after you make changes, then closes it. Before, it stayed open for as long as you had the note open. Its icon still shows in the Dock during that time, because macOS doesn’t allow hiding it.
- With the Notes app closed, a change made on the iPhone arrives when you open the note, or when you come back to a pinned one after five minutes.

## [1.12.0]

### Added
- “Update Brisa” button, in Settings: when there’s a new version, it downloads it, replaces the app and opens it again. It first checks that the new app is signed by Brisa and is the version announced; if not, nothing changes.

### Changed
- Releases are now always signed with the same certificate, so macOS keeps the permissions from one version to the next. It asks for them one last time when you go to this version, which you need to install by hand.

## [1.11.1]

### Fixed
- Window switching no longer stays on the same window when you use it quickly and the other app is busy. Brisa now jumps first and talks to the app afterwards, so the change is immediate.
- Switching to Brisa’s own window now works like switching to any other.

## [1.11.0]

### Added
- “Check for updates”, in Settings, the Brisa menu and the ⋯ menu of the menu bar panel. It tells you whether there’s a new version and opens its download page.

### Changed
- Brisa can now connect to the internet, but only when you click “Check for updates”. It asks GitHub for the number of the latest version, sends no data about you or your Mac, and never checks, downloads or installs anything on its own.

## [1.10.1]

### Fixed
- Notes deleted or changed in the Notes app now update in Brisa as soon as you leave Notes. Before, they could stay at the edge for a minute or more.
- If you delete a note in Notes while it’s open in Brisa, it closes like any other instead of turning into a message, and the remaining tabs move up smoothly.
- The message on read-only notes now mentions photos, which Brisa doesn’t show.

### Changed
- Checking the Notes app for changes uses about 8 times less processor.

## [1.10.0]

### Added
- “Edge notes” utility: colored tabs on the right edge of the screen. Move the pointer there to see the names, and click one to write. They have checkboxes, lists and five colors, and can be kept in view.
- Edge notes can sync with a folder of the Notes app, so you see and edit them on your iPhone. You choose the folder; Brisa only reads that one. It’s off by default, and macOS asks for permission when you turn it on.
- Notes with lists, checklists or formatting made in the Notes app are read-only in Brisa, so nothing gets lost. If a note changes in both places, both versions are kept.

### Changed
- Buttons give way when pressed, and the pages of the menu bar panel slide in and out. With Reduce Motion on, they only fade.

## [1.9.1]

### Changed
- “Switch windows” shows the last preview of each window right away and replaces it with the current one as it arrives. Previews also load faster, starting with the windows that don’t have one yet.
- To do this, Brisa keeps the previews of your 16 most recent windows in memory. They’re never written to disk, and they’re released when you turn off the utility or quit.

## [1.9.0]

### Added
- “Trackpad edges” now vibrates slightly at each volume or brightness step, so you feel it without looking. You can turn it off in Utilities → Trackpad edges. It needs a Force Touch trackpad.

### Fixed
- With mouse gestures or the two-button middle click on, releasing one button and pressing it again while holding the other could leave the app thinking a button was still pressed.

## [1.8.0]

### Added
- Organize Downloads, Desktop or Documents from the menu bar: see the proposal, confirm it and undo it without opening the window. Home has the same three folders.
- When organizing, files locked in Finder are announced and skipped. Before, they were listed as ready and then failed.
- The archived versions of your apps, in “Xcode leftovers”, now carry a warning: Xcode can’t recreate them.
- If a folder can’t be read because a permission is missing, Brisa says so and takes you to the right place in System Settings.

### Changed
- New design for the menu bar panel and the whole app: the status first, then what you can do, then the detail.
- The menu bar panel shows whole names, with a page of its own for the apps that use the most memory. The memory and processor charts are now in Home.
- Apps → Open puts the apps you haven’t used for over 30 minutes first.
- In Clean, “Review first” is always open, with its warnings in view. Nothing in it is selected, as before.
- In Projects, the Git history has its own block, with its warning always visible.
- In Utilities, each one is a row that opens to show its options. “Reverse scrolling” is no longer repeated in Settings.
- The list of apps is only read while it’s shown, so the menu bar panel does less work.

### Fixed
- In the menu bar panel, the list of apps no longer moves while the pointer is over it, so you don’t quit the wrong one, and it tells you if an app is still open.
- Undoing now says which files are no longer where Brisa left them.
- When nothing could be moved, no empty folders are left behind.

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
