<p align="center">
  <img src="Sources/KeyCast/Resources/KeyCastLogo.png" width="128" height="128" alt="KeyCast Logo" />
</p>

<h1 align="center">KeyCast</h1>

<p align="center">
  <strong>A fast, native macOS productivity launcher &amp; command palette built in Swift, AppKit, and SwiftUI.</strong><br/>
  Featuring Liquid Glass aesthetics, Clipboard History, Window Management, Real-Time Voice Dictation, Calculator, Snippets, Notes, Quicklinks, and more.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-macOS%2014%2B-black?style=flat-square&logo=apple" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Language-Swift%205.9-FF1E2D?style=flat-square&logo=swift" alt="Swift 5.9" />
  <img src="https://img.shields.io/badge/UI-AppKit%20%2B%20SwiftUI%20Liquid%20Glass-141416?style=flat-square" alt="Liquid Glass" />
</p>

---

## Features

- **Floating Launcher & Global Search (`⌥ Space`)**
  - Instant fuzzy, prefix, initials, and frecency-ranked search across apps, commands, System Settings panes, and utilities.
  - **Expanded** (`480px`) and **Compact** (`64px` single-bar) window modes + **Small / Medium / Large** interface sizing.
  - Full keyboard-first navigation (`↑`, `↓`, `↵`, `Esc`, `⌘K` Actions menu).
- **Clipboard History (`⌘ ⇧ V`)**
  - Monitors text, links, hex/RGB colors, images, and files with deduplication, pinning, sensitive/password-manager filtering, and persistent local storage (`1 Week`, `1 Month`, or `3 Months` retention).
  - **Paste Sequentially** & **Reset Paste Sequence** for pasting copied items in order.
- **Real-Time Voice Dictation (`⌥ D`)**
  - Bottom-center floating capsule with live audio-reactive waveform (`AVAudioEngine` + `Speech.framework`).
  - Streams transcribed text **live** directly into the active text field (browsers, ChatGPT, Google Search, Notes, etc.).
- **Window Management**
  - 40+ positioning & sizing commands via `AXUIElement`: Halves, Thirds, Quarters, Sixths, Maximize, Almost Maximize, Reasonable Size, Center, Nudge, Multi-Display move, Restore, and configurable inner/outer gaps.
- **Calculator, Units, Dates & Colors**
  - Inline math (`2 + 3 * 4`, `sqrt(144)`, `20% of 150`, `0xff`), unit & currency conversions (`100 c to f`, `10 km to m`), timezones (`time in tokyo`), relative dates (`5 days from now`), hex color previews, and persistent Calculator History.
- **Productivity Utilities**
  - **Notes (`⌘ ⌥ N`):** Floating & inline markdown notes (up to 5 notes, pin to root search).
  - **Snippets:** Reusable text templates with `{date}`, `{time}`, `{datetime}`, `{clipboard}`, `{uuid}` placeholders + JSON Import/Export.
  - **Quicklinks & Web Searches:** Custom `{query}` links + Google, DuckDuckGo, and Bing presets + JSON Import/Export.
  - **Emoji & Symbols Picker:** Full Unicode emoji & Mac symbol search.
  - **File Search & Screenshots:** Spotlight `NSMetadataQuery` search + recent screenshots viewer.
  - **Apple Integrations:** Calendar (`My Schedule` + `Create Event` + Join Meeting link detection), Contacts (`Search Contacts` + `Create Contact`), Dictionary (`Define Word`), and Apple Shortcuts (`Run Shortcut`).
  - **Focus Timer & Typing Practice:** Animated Pomodoro ring timer and live WPM/accuracy typing trainer.
  - **System Actions & Auto-Quit:** Keep Awake, Toggle Appearance, Hidden Files, Stage Manager, Empty/Open Trash, Eject Disks, Power, Volume, Media Keys, Wi-Fi, Bluetooth, Confetti, and per-app Auto-Quit rules.
  - **Script Commands & Extension Store:** Run Raycast-compatible `@raycast.title` shell/Python/AppleScript commands and browse/install public extension manifests.

---

## Download & Installation

### Option 1: Build `KeyCast.app` from Source (Recommended)

**Requirements:** macOS 14.0+ (macOS 26+ for native `NSGlassEffectView` Liquid Glass) and Xcode Command Line Tools (`swift`).

```zsh
git clone https://github.com/Kartik-Developer-2012/KeyCast.git
cd KeyCast
chmod +x scripts/build_app.sh
./scripts/build_app.sh
```

This compiles the release binary, generates `AppIcon.icns`, packages `build/KeyCast.app`, and ad-hoc signs it.

To install into your Applications folder and launch:
```zsh
cp -R build/KeyCast.app /Applications/
open /Applications/KeyCast.app
```

*(You can also download pre-built releases from the [Releases](https://github.com/Kartik-Developer-2012/KeyCast/releases) tab if published.)*

---

## How to Use KeyCast

| Action | Default Shortcut |
|---|---|
| Toggle KeyCast Launcher | `⌥ Space` |
| Open Clipboard History | `⌘ ⇧ V` |
| Toggle Voice Dictation | `⌥ D` |
| Open Floating Notes | `⌘ ⌥ N` |
| Open Settings | `⌘ ,` (inside Launcher) |
| Action Panel | `⌘ K` |
| Navigate / Execute / Back | `↑` `↓` / `↵` / `Esc` |

All global shortcuts can be customized in **KeyCast Settings → Shortcuts**.

### Granting macOS Permissions

KeyCast requests permissions only when you use features that need them:

1. **Accessibility** (*System Settings → Privacy & Security → Accessibility*): Required for Window Management, direct Paste from Clipboard History, Menu Bar Item Search, and real-time Voice Dictation typing.
2. **Microphone & Speech Recognition** (*System Settings → Privacy & Security*): Required for Voice Dictation (`⌥ D`).
3. **Calendar & Contacts**: Required for `My Schedule`, `Create Event`, and `Search Contacts`.
4. **Apple Events / Automation**: Required for System Appearance toggle, Empty Trash, and Power actions.

---

## Running Unit Tests

```zsh
swift test --no-parallel
```

---

## Data Storage

KeyCast stores all local configuration, clipboard history, notes, snippets, and quicklinks in:
```text
~/Library/Application Support/KeyCast/
```
