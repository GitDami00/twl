# TWL — Time Well Spent

A native macOS menu bar app that shows where my working time actually goes, and helps me plan the day before I start.

I designed it for myself and built it with AI coding agents: the first version (a break reminder) with Antigravity, then everything else with Claude Code. I use it every day. The interface is in Italian.

![The day plan](docs/screenshots/plan-light.png)

## Why

I work long sessions at the Mac, often alongside AI assistants. Two problems kept coming back: I didn't know how many hours really went to my main project, and I opened the computer without deciding what the day was for. TWL answers both, without asking me to log anything by hand.

## What it does

- **Timer**, two modes: Pomodoro (focus, short and long breaks) or a reminder to step away after a stretch of continuous work. It pauses itself when I'm idle, when the screen locks and during calls (microphone in use).
- **Where the time goes**: once a minute it records which app is in front, only its name. Time is split by project ("ambito"): coding tools and browsers take the project of the AI session active in that minute.
- **Day plan**: a calendar of the day in coloured blocks (focus, training, lunch…), a weekly template, up to five results for the week, and a banner when one block ends and the next begins.
- **Check-ins**: before opening the AI assistant, "What do I want to understand or build?" and "What am I leaving out today?"; at the end, "What did I do with my own hands today?".
- **Hours and roadmap**: active minutes per day and week, the share spent on the main project, and the words written against the plan.

## Privacy

Everything stays on the Mac, in `~/Library/Application Support/TWL/`. TWL never reads window titles, documents or the text of AI conversations: only app names, timestamps and the folders sessions run in.

## Build and run

Requires macOS 13 or later and the Swift toolchain from the Command Line Tools (no Xcode needed).

```zsh
./build.sh          # builds TWL.app
./install.sh        # copies it to ~/Applications and starts it at login
./uninstall.sh      # removes it
swift run selftest  # 108 deterministic tests on the core logic
```

`TWL --snapshot-plan <folder>` draws the plan screen with sample data, in light and dark mode, without reading or writing any data.

## How it is made

- `Sources/TWLCore`: the logic, with no UI. Timer state machine, activity log, projects, hours, day plan, check-ins.
- `Sources/TWL`: the app (AppKit and SwiftUI): menu bar, break panel, the "Oggi" window with its slides, settings.
- `Sources/SelfTest`: the tests.
- `docs/specs`: the specifications I gave the AI agents to build the first version (the build prompt, the context and the plan of each feature). They show how the app was defined before any code was written.

About 7,000 lines of Swift.
