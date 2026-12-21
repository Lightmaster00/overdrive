# How Overdrive is built

Overdrive is one Swift package (`Package.swift`): an executable target in `Sources/Overdrive`
and its tests in `Tests/OverdriveTests`. `build.sh` turns the executable into a signed
`Overdrive.app` with `Resources/Info.plist`.

## Source files

| File | Lines | Role |
|------|------:|------|
| `AppDelegate.swift` | 298 | Menu bar item, menu and shortcuts. |
| `Brand.swift` | 27 | Colours and the app icon drawn in code. |
| `Core.swift` | 305 | Tool model: tweaks (on while enabled) and actions (run once). |
| `CoreAudioHelpers.swift` | 116 | Core Audio helpers for the sound tools. |
| `EventTap.swift` | 117 | Keyboard and mouse event tap used by the tweaks. |
| `FinderTools.swift` | 468 | Finder tools (cut and paste, rename, new text file, context menu…). |
| `HotKeys.swift` | 67 | Global shortcuts through the Carbon hot-key API (needs no Accessibility permission). |
| `HUD.swift` | 94 | On-screen confirmation, like the system volume overlay. |
| `InputLock.swift` | 98 | Locks keyboard and mouse input. |
| `KeyboardTools.swift` | 211 | Keyboard tools (Hyper key…). |
| `Localization.swift` | 179 | Interface strings in English, French, Spanish, German and Japanese, picked from the system language. |
| `MoreTools.swift` | 719 | Dock, apps, clipboard, files and other tools. |
| `ScreenTools.swift` | 290 | Screen tools. |
| `SettingsView.swift` | 395 | Settings window and tool search. |
| `Shortcuts.swift` | 201 | Shortcut recorder and the list of actions that can get a shortcut. |
| `ToolCatalog.swift` | 436 | The list of every tool, its category and permissions. |
| `ToolKit.swift` | 268 | Helpers shared by the tools. |
| `Updater.swift` | 311 | In-app updates: reads the latest GitHub release, downloads the `.zip`, checks that the new app satisfies the running app's code-signing requirement, then swaps it in and relaunches. |
| `WindowTools.swift` | 376 | Window tools (hide, isolate, minimize, center, fill…). |

## Tests

`swift test` runs `OverdriveTests.swift`. They cover the logic that runs without the
interface; screens are checked by hand.

## Continuous integration

- `.github/workflows/ci.yml`: on every push and pull request, builds the app and runs the tests on a Mac.
- `.github/workflows/release.yml`: on a push to `main` whose `CFBundleShortVersionString` has no
  release yet, tests, builds, signs and publishes `Overdrive.dmg` (downloads) and `Overdrive.zip`
  (in-app updates). Without the signing secrets it stops with a notice.

## Updates

`Updater.swift` reads the latest release of this repository, downloads the `.zip`, checks with
`codesign` that the new app satisfies the running app's designated requirement (same certificate),
then replaces the app and relaunches it.
