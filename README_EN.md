# CatBreak

<p align="center">
  <a href="README.md">简体中文</a> | <a href="README_EN.md">English</a>
</p>

<p align="center">
  <img src="Resources/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" alt="CatBreak Logo" width="128">
</p>

<p align="center">
  <strong>🐱 macOS Break Reminder - Enforce Rest, Protect Your Vision</strong>
</p>

<p align="center">
  A menu bar tool for macOS that enforces regular breaks through fullscreen overlays, preventing prolonged screen time and sedentary behavior. Cat-themed for a delightful break experience.
</p>

---

**[Download CatBreak v3.1.0](https://github.com/bbly-oneday/CatBreak/releases/tag/v3.1.0)** · macOS 13 or later · Apple silicon / Intel

## Getting started

Open the menu bar cat, preview the full-screen break for 10 seconds, then choose **Start timer**. Escape ends a preview. Previews never mute audio or count as a break. Notifications are optional; declining them does not disable breaks.

- The main panel shows time until the next break. **Take a break** starts early. A completed break waits for new input before starting a fresh cycle.
- On the main panel, drag the blue slider for work (1–120 minutes) or the mint slider for breaks (10 seconds to 20 minutes). Release to save, or use the arrows for small changes. Edits during a cycle apply to the next one.
- Open Settings from the panel or right-click the cat to choose a preset. The default is 60 minutes of work and a 5-minute break.
- The reminder covers the final 10% of the interval, up to 5 minutes. Optionally allow one 2-minute delay per cycle, off by default.
- When enabled, microphone protection checks input device activity, not audio content. Use 30-minute presentation protection for screen sharing without a microphone. End it early from the panel. Microphone protection ends after two consecutive idle checks. If a break is due or less than a minute away, you have a minute to save your work.
- A call during a break preserves the remaining time. For emergencies, press Escape or choose **Emergency return** and confirm. The remaining break resumes after a minute.
- Outside protection, 3 minutes without input pauses the clock and 10 minutes since last input resets it. When due after at least a minute without input, breaks wait for your return. System or display sleep long enough to cover a break resets the cycle.

### Quotes and favorites

- Random quotes in the interface language are the default. Breaks of up to 30 seconds use short quotes. Breaks under 3 minutes also include medium-length quotes. Longer breaks draw from the full selection, including long passages. Scroll to read longer text. Previews use your configured break length to choose a quote.
- Select the heart below a quote to save it or select it again to remove it. Open the menu bar cat → **Favorites** to read, select text or remove a quote. Both languages are saved locally, newest first.
- In **Settings → Break content**, choose **Random quotes**, **Break prompts** or **Quiet mode**. Quiet mode keeps the timer and exit controls visible. Existing quiet mode preferences are respected.

## Build and test

Run `xcodegen generate`, then `swift test` and `xcodebuild -project CatBreak.xcodeproj -scheme CatBreak -configuration Release build`.

## 📸 CatBreak v3.1.0

<p align="center">
  <img src="image/en-home.png" alt="Countdown and interval controls" width="320">
  <img src="image/en-settings.png" alt="Quick schedules and break settings" width="320">
</p>

<p align="center">
  <img src="image/en-break.png" alt="Read and save a quote during a break" width="644">
</p>

---

## 🚀 Installation

### Download & Install

1. Download the DMG from the [latest release](https://github.com/bbly-oneday/CatBreak/releases/latest) and check its SHA-256 against the release notes.
2. Quit the previous version. Open the DMG, drag `CatBreak.app` into Applications, replace the old copy and open the new one.
3. This build is ad hoc signed and not notarized by Apple. If macOS cannot verify the developer, check the source and see [Apple’s guidance](https://support.apple.com/en-us/102445). Stop if macOS reports damage or a threat.

### System Requirements

- macOS 13.0 (Ventura) or later
- Supports Intel + Apple Silicon (Universal Binary)

---

## 🔒 Privacy

- ❌ No network requests
- ❌ No data collection
- ❌ No user tracking
- ✅ All data stored locally

---

## 🛠️ Tech Stack

| Layer | Technology |
|-------|-----------|
| Language | Swift 5.9 |
| UI Framework | SwiftUI + AppKit |
| Build | Xcode 15.0 + XcodeGen |
| Minimum OS | macOS 13.0 |

---

## 📝 Changelog

### v3.1.0 · 2026-12-25

- Random quotes are the default again. Long passages scroll, and the text is back to 20 pt. Save quotes during a break or preview and open Favorites to read them later.
- Preview a break for 10 seconds, choose a preset, or switch to break prompts or quiet mode. Interval changes apply to the next cycle.
- Use 30-minute presentation protection or confirm an emergency return. If a call interrupts a break, only the remaining time is due.
- Fixed menu bar icon movement, panel misalignment and the blank About page. On macOS 14 and later, the focused slider no longer has a blue outline. Arrow keys still work.
- Click outside the panel or press Escape to close it. The previous auto-hide delay no longer applies.

### v3.0.0

#### New Features
- 🌍 Multi-language support: Chinese and English interfaces, instant switching
- 📚 Multi-language quotes: Automatically loads corresponding quote file based on language
- ⏱️ Auto-hide delay: Configurable window auto-hide time (5-60 seconds)
- 🎯 Window positioning: Window snaps to bottom of menu bar

#### Improvements
- 🎨 Optimized window positioning logic for multi-monitor environments
- 🎨 Improved quote loading mechanism with dynamic language switching

### v2.5.0

#### New Features
- ✨ Brand new UI design with modern interface style
- ✨ Progress bar color deepens with value
- ✨ Slider supports click positioning + tick marks
- ✨ Last 10 seconds yellow warning
- ✨ Window centered on cat icon
- ✨ Rounded window (16px)

#### Improvements
- 🎨 Optimized dark/light mode adaptation
- 🎨 Optimized interface spacing and layout
- 🎨 Optimized deferred break event display
- 🔧 Removed daily statistics feature
- 🔧 Removed warning notification

#### Bug Fixes
- 🐛 Fixed memory leak issues
- 🐛 Fixed popover positioning issues

---

## 📄 License

MIT License

---

## 🤝 Contributing

Issues and Pull Requests are welcome!

---

<p align="center">
  Made with ❤️ for healthy eyes
</p>
