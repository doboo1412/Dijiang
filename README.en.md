# Dijiang Desktop Pet

[简体中文](README.md)

Dijiang (帝江) is a free, offline desktop pet for macOS. It wanders around your desktop, pauses in place, and reminds you to take a short break after a stretch of continuous computer use.

## Features

- Get a break reminder after 120 minutes of continuous activity. The timer resets after 5 minutes of system inactivity. It pauses while your Mac is asleep, the screen is locked, or the display is asleep, and starts fresh when you return.
- Schedule one-time, daily, weekday, or fixed-interval reminders. Dismiss a reminder with **Got it** or snooze it with **In 10 minutes**.
- Drag the pet around your desktop or let it wander on its own. Use the menu bar to mute reminders for an hour, hide the pet, or bring it back to your current display.
- Adjust the pet’s size, toggle roaming and reminder sounds, and choose whether Dijiang starts at login.
- The interface follows your macOS language preferences and supports Simplified Chinese and English.
- Reminder data and the pet’s position stay on your Mac. Dijiang uses system idle time to track activity without reading keystrokes or mouse input details. It runs offline and has no paid features.

## Run Dijiang

On macOS 13 or later, extract `帝江-macOS.zip` and open `帝江.app`. After a local build, the app is available at `dist/帝江.app`.

Dijiang appears in the menu bar and the pet floats on the desktop. Click the pet to open the reminders panel, right-click it for quick actions, or drag it to move it.

## Build from source

Building requires the macOS SDK and Swift toolchain. Keep the `dijiang-ark-seedream-5-5/` animation asset directory alongside `Dijiang/`. The build script reads the standing and walking frames from `../dijiang-ark-seedream-5-5/`.

From the directory containing this README, run:

```sh
./build.sh
```

The script builds for the architecture of the Mac running it, applies an ad hoc signature, and writes `dist/帝江.app`. To also create `dist/帝江-macOS.zip`, run `./build.sh --zip`.

## Verify

- `./test.sh` checks activity timing, idle resets, recurring reminders, Do Not Disturb, snoozing, time zone changes, and restoration of saved data.
- `./test.sh --visual` also checks desktop window rendering and writes screenshots to `.test-images/`.
- `./launch-test.sh` uses the app in `dist/` to check that a reminder appears when due. Build the app before running this test.

## Project files

- [`Sources/App.swift`](Sources/App.swift) handles the app lifecycle, menu bar, and reminder pop-ups.
- [`Sources/Pet.swift`](Sources/Pet.swift) handles the transparent pet window, animation, and desktop movement.
- [`Sources/Companion.swift`](Sources/Companion.swift) manages local state and saves reminders and settings.
- [`Sources/Timing.swift`](Sources/Timing.swift) implements activity timing and calendar-based reminder rules.
- [`Sources/Views.swift`](Sources/Views.swift) contains the SwiftUI panels and settings.
- [`Artwork/`](Artwork/) contains the app icon and its generation script.
