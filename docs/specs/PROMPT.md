# Build prompt: Break Reminder overlay for macOS

You are working in `~/Desktop/Antigravity/break-reminder/`. Build everything inside this folder. The design decisions below are already made, so do not reopen them or ask about them. Write a short plan in `plans/break-reminder.md` as the workspace rules require, then execute it without waiting for approval. Stop and ask only before deleting anything, and for the one case marked **ASK** below. Reply in Italian, per the root `GEMINI.md`. Code, comments and on-screen text are in English.

## Goal

Replace the current 20-minute macOS notification with a small floating panel at the centre of the screen. It shows a calm animation and a 2-minute countdown, and the whole thing can be switched off from the menu bar.

The user works long writing sessions and also has video calls and live presentations. The break must be easy to follow, and it must never trap him, steal his typing or appear during a call.

## What exists today (checked on this Mac, 2026-11-02)

- macOS 27.0.1, Apple Silicon (arm64)
- Swift 6.4 with **Command Line Tools only**: `xcode-select -p` gives `/Library/Developer/CommandLineTools`. There is no Xcode, so `xcodebuild` and `.xcodeproj` are not options.
- The current reminder is a launchd job, `com.damiano.break-reminder`:
  - plist: `~/Library/LaunchAgents/com.damiano.break-reminder.plist`, `StartInterval` 1200
  - script: `~/Library/Application Support/break-reminder/remind.sh`. It exits quietly if the Mac has been idle for 5 minutes or more, otherwise it shows a notification with the title "20 minutes: take a break", the text "Look away from the screen, get up, drink some water." and the sound "Glass".

## Stack (fixed)

- A native Swift app using AppKit for the panel and menu bar, and SwiftUI for the panel's content. No Electron, Python, web view or third-party dependency.
- Built with Swift Package Manager (`swift build -c release`). A `build.sh` wraps the binary into `BreakReminder.app` with an `Info.plist` containing `LSUIElement = true` (no Dock icon) and ad-hoc signs it with `codesign --force -s -`.
- If Swift 6 strict concurrency gets in the way, set language mode 5 in `Package.swift` rather than scattering `@unchecked Sendable` around the code.
- Install the app to `~/Applications/BreakReminder.app`.

## The panel

- Size about 340 × 340 pt, rounded corners, system material background, follows light and dark mode.
- Centred on the screen that currently holds the mouse pointer.
- From top to bottom:
  1. **Animation:** a circle that slowly grows and shrinks, like breathing, about 8 seconds per cycle, with a thin ring around it that empties as the break runs out. If the system's Reduce Motion setting is on, show only the ring.
  2. **Countdown:** `2:00` counting down, large, with monospaced digits so it does not jitter.
  3. **Text:** "Look away from the screen, get up, drink some water."
  4. **Two buttons:** `Skip` and `5 more minutes`.
- Fades in and out over about 0.3 seconds. The screen behind it is not dimmed.
- Plays the sound "Glass" when it appears and again when the break ends, because he will be looking away at that moment. Sound can be turned off in the menu.
- Closes by itself at 0:00.

### Window behaviour (this is the part that usually goes wrong)

- Use an `NSPanel` with `.nonactivatingPanel` and `.borderless`. It must not take keyboard focus from the app he is typing in: if the panel appears mid-sentence, his keystrokes keep going to his document, and pressing Space or Return must not press a button.
- Buttons must work on the first click, without a prior click to focus the panel. Test this explicitly.
- Window level `.statusBar`; `collectionBehavior` includes `.canJoinAllSpaces`, `.fullScreenAuxiliary`, `.stationary`, `.ignoresCycle`, so it appears over full-screen apps and in every Space.
- The app must not need Accessibility or Screen Recording permission. Do not add global keyboard monitors.

## When it appears

Implement this as a small, pure state machine with an injectable clock and injectable signals (idle time, mic in use, locked), so it can be tested without waiting 20 minutes. Evaluate on a timer every 15 seconds. Use real elapsed time, not a count of ticks.

| Situation | Behaviour |
|---|---|
| 20 minutes of work pass | Show the panel |
| Idle for 5 minutes or more at any evaluation | Show nothing, restart the 20 minutes when he returns: time away counts as a break |
| Screen locked, display asleep or Mac asleep | Show nothing, restart the 20 minutes on unlock or wake |
| Microphone in use when due (he is probably on a call) | Do not show. Recheck every minute and show within a minute of the mic being released |
| `Skip` pressed | Close, restart the 20 minutes |
| `5 more minutes` pressed | Close, show again in 5 minutes |
| Break completed | Close, restart the 20 minutes |
| Mac sleeps during a break | Close the panel on wake, restart the 20 minutes |
| Reminders switched off, or paused | Show nothing, and close any open panel |

- Idle time: `CGEventSource.secondsSinceLastEventType(.combinedSessionState, ...)`, not `ioreg`.
- Mic in use: CoreAudio `kAudioDevicePropertyDeviceIsRunningSomewhere` on the default input device. This reads a state and needs no microphone permission. Confirm that no permission prompt appears.
- Locked: the distributed notifications `com.apple.screenIsLocked` and `com.apple.screenIsUnlocked`. Sleep and wake: `NSWorkspace` notifications.

## Turning it off: the menu bar item

An `NSStatusItem` with a small SF Symbol (for example `eye`), showing a different symbol (for example `eye.slash`) when off or paused. Menu, in order:

- A status line, not clickable: `Next break in 14 min`, `Off`, or `Paused until 16:30`
- `Reminders On` with a checkmark. Toggling it is the main off switch. The state persists across restarts.
- `Pause` submenu: `1 hour`, `2 hours`, `Until tomorrow`. Pauses end by themselves. This is for presentations, lectures and the viva.
- `Take a break now`
- `Settings` submenu, all persisted in `UserDefaults`:
  - Interval: 15, 20, 30, 45 minutes (default 20)
  - Break length: 1, 2, 3, 5 minutes (default 2)
  - Sound on or off (default on)
  - Start at login on or off (default on)
- `Quit Break Reminder`. Quit must stay quit until next login, so launchd must not restart it.

## Start at login

A new LaunchAgent, `com.damiano.break-overlay`, with `RunAtLoad` true and `KeepAlive` set to `{ SuccessfulExit = false }`, so a crash restarts the app and a normal Quit does not. The Settings toggle loads or unloads this agent via `launchctl bootstrap` and `launchctl bootout` in `gui/$(id -u)`.

## Project files to create

- `Package.swift`, `Sources/`, and tests or a self-test (below)
- `build.sh`, `install.sh`, `uninstall.sh`
- `README.md`: what it does, how to build, install, switch off and uninstall, in plain words for a non-developer
- `GEMINI.md` and `context.md`, per the workspace convention
- `.gitignore` covering `.build/` and the built `.app`
- Add the project to `context/progetti.md` and to the project list in the root `GEMINI.md`

Do not commit or push unless he asks.

## Install and migration

`install.sh` must, in this order: build, copy the app to `~/Applications`, install and load the new agent, confirm the new app is actually running, and only then disable the old job with `launchctl bootout gui/$(id -u)/com.damiano.break-reminder`. If any step fails, the old reminder must stay on. He should never end up with zero reminders, or with both running.

**ASK** before deleting the old plist or the `~/Library/Application Support/break-reminder/` folder. By default keep them, disabled. `uninstall.sh` removes the new app and agent, and offers to re-enable the old job.

## Testing

A build that compiles is not done. Run all of this against the real system and report what happened in each case.

1. **State machine:** test every row of the table with a fake clock. Note that XCTest may be missing with Command Line Tools only. If it is, write a small `selftest` executable target that exits non-zero on failure. Do not install Xcode.
2. **Test mode:** `BreakReminder --test` uses a 20-second interval and a 15-second break, for a real run on screen. Never persist these values to the user's settings.
3. **Real run:** install it, then confirm:
   - the app shows in the menu bar and not in the Dock
   - no permission prompt appears, including for the microphone
   - the panel appears centred, over a full-screen app, and on the screen holding the pointer if a second display is connected
4. **Hand these checks to him as a short numbered list,** because they need a person at the keyboard and you cannot observe them. Say plainly which ones you could not verify yourself:
   - typing in a document while the panel appears: no keystrokes lost, focus unchanged
   - `Skip` and `5 more minutes` work on the first click
   - the switch off holds after logging out and back in
   - with a Zoom or Meet call open, no panel appears until the call ends
   - the breathing animation and the countdown stay smooth
   - Quit stays quit, and a killed process comes back

## Done means

The new app is installed and running at 20 minutes and 2 minutes, the old job is disabled and untouched on disk, the tests pass, the README exists, and you have reported which checks passed and which are still his to do. Anything not verified is called unverified, not done.
