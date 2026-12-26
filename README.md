# Productive Pomodoro Workspace

A theme-adaptive Pomodoro timer for the [Omarchy](https://omarchy.org) bar.

The bar shows your purpose label beside an `MM:SS` countdown. Click it to open a
two-tab popup with presets, purpose editing, a circular progress ring, and
settings. Scrolling on the bar changes time by a minute per notch and plays a
mechanical tick. Phase changes notify you and switch automatically, and the
whole workspace (timer, purpose, settings, and completed-session count) survives
reloads and restarts.

![Productive Pomodoro Workspace preview](preview.png)

## Features

- Starts ready on load: work phase, purpose `Studying`, paused at `25:00`.
- **Bar widget:** single line with an elided purpose label plus the timer
  (`Studying 25:00`). Click opens the popup; scroll adjusts by ±1 minute.
- **Scroll-to-adjust:** one minute per notch, clamped to `01:00`–`120:00`.
  Scrolling pauses a running timer without losing elapsed time, and plays a
  bundled tick sound (can be turned off). If the current phase is untouched at
  its default, scrolling also updates that phase's configured duration;
  otherwise only the remaining time changes.
- **Timer tab:** purpose heading elided to the timer width (`Break` and
  `Long break` are shown during breaks), editable purpose field, presets
  (`Studying`, `Research`, `Coding`, `Break`), big countdown with an optional
  circular progress ring, Start/Pause, Reset, and Skip.
- **Settings tab:** work, break, and long-break durations (1–120 minutes),
  long break interval (after 1–12 completed work sessions), four countdown
  styles, ring on/off, and tick sound on/off. Changes save automatically.
- **Countdown styles:** `Plain digital` (default), `Slide/fade`,
  `Odometer/rolling`, and `Flip/split-flap`. All four animate in both the bar
  and the popup, and fall back to static digits when the desktop requests
  reduced motion.
- **Automatic phases with notifications:** finishing work notifies you and
  switches to break; every fourth completed work session switches to a long
  break; finishing a break notifies you and returns to work with your purpose
  preserved. The new phase is paused and reset to its default.
- **Persistence:** phase, remaining seconds, running state (using a wall-clock
  deadline so a running timer resumes accurately after a reload or restart),
  purpose, settings, touched state, and completed-session count are all saved
  immediately in the widget's entry in `~/.config/omarchy/shell.json`.

## Requirements and dependencies

Built for the Omarchy shell plugin API (Quickshell bar widget). It needs nothing
beyond a stock Omarchy install:

- The Omarchy shell's built-in QML components (`qs.Commons`, `qs.Ui`,
  `BarWidget`, `PopupCard`, `ShellIpc`, etc.).
- `omarchy-notification-send` (shipped with Omarchy) for phase notifications.
- `sh`, plus `pw-play` (PipeWire) or `paplay` (PulseAudio) for the optional
  tick sound. If neither player is available, the tick silently does nothing.
  The sound itself is bundled as `tick.wav`.
- No network access, no `sudo`, and no extra packages. The plugin stores its
  state only in its own entry in `~/.config/omarchy/shell.json`.

## Install

From GitHub:

```bash
omarchy plugin add https://github.com/yuiitsu0/omarchy-productive-pomodoro.git --enable --yes
```

The widget appears in the bar's center section beside the clock. To move or
re-place it later:

```bash
omarchy bar put farid.productive-pomodoro --section center
```

Or install manually by copying this repository into your plugins folder:

```bash
git clone https://github.com/yuiitsu0/omarchy-productive-pomodoro.git \
  ~/.config/omarchy/plugins/farid.productive-pomodoro
omarchy-shell shell rescanPlugins
omarchy plugin enable farid.productive-pomodoro --section center
```

## Remove

```bash
omarchy plugin remove farid.productive-pomodoro
```

This deletes the plugin directory and its `shell.json` entry, including saved
settings and timer state. To disable it temporarily without deleting it:

```bash
omarchy plugin disable farid.productive-pomodoro
```

## Usage

- **Click** the `Studying 25:00` bar widget to open the popup (Timer tab).
  Click it again, or click outside the popup, to close.
- **Scroll** on the bar widget: wheel up adds one minute, wheel down subtracts
  one minute (clamped to `01:00`–`120:00`). A running timer pauses at its
  current elapsed second. Scrolling an untouched default phase also changes
  that phase's configured duration.
- **Timer tab:**
  - Edit **Purpose** directly, press Enter or click away to commit, or pick a
    preset: `Studying`, `Research`, `Coding`, `Break`. Purpose text is trimmed,
    control characters are removed, and it is capped at 48 characters.
  - **Start / Pause** runs or pauses the countdown. **Reset** returns the
    current phase to its default, paused. **Skip** jumps to the next phase,
    paused at its default.
- **Settings tab:**
  - Work, break, and long-break durations (1–120 minutes) and long break
    interval (1–12 completed work sessions).
  - Countdown style: Plain digital, Slide/fade, Odometer/rolling, or
    Flip/split-flap.
  - Toggle the circular progress ring and the scroll tick sound.
- **Phase transitions:**
  - Work timer reaches `00:00`: a notification fires, the completed work count
    increases, and the timer switches (paused, at default) to a break or, every
    configured interval, to a long break.
  - Break or long-break finishes: a notification fires and the timer returns to
    the work phase, paused at its default, with your purpose preserved.
  - **Skip** switches phases paused and does not send a notification. Skipping
    work does not count as a completed session and goes to a regular break;
    skipping a break returns to work.
  - **Reset** resets only the current phase, paused at its default.

The purpose label is preserved through breaks while the popup heading shows
`Break` or `Long break`, so returning to work restores your purpose
automatically.

## Keybindings

These bindings are not installed automatically. Add them to
`~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + ALT + P", "Pomodoro: start / pause", "omarchy-shell farid.productive-pomodoro toggle")
o.bind("SUPER + ALT + SHIFT + P", "Pomodoro: reset timer", "omarchy-shell farid.productive-pomodoro reset")
o.bind("SUPER + ALT + BRACKETRIGHT", "Pomodoro: add 1 minute", "omarchy-shell farid.productive-pomodoro addMinute")
o.bind("SUPER + ALT + BRACKETLEFT", "Pomodoro: subtract 1 minute", "omarchy-shell farid.productive-pomodoro subMinute")
```

Reload Hyprland after saving (`hyprctl reload`), or bind any of the IPC actions
below to keys of your choice.

## IPC

Target: `farid.productive-pomodoro`. No arguments are required.

```bash
omarchy-shell farid.productive-pomodoro toggle        # Start or pause the timer
omarchy-shell farid.productive-pomodoro reset         # Reset current phase, paused
omarchy-shell farid.productive-pomodoro skip          # Skip to next phase, paused
omarchy-shell farid.productive-pomodoro addMinute     # Add 1 minute (same rules as scroll)
omarchy-shell farid.productive-pomodoro subMinute     # Subtract 1 minute
omarchy-shell farid.productive-pomodoro open          # Open popup on Timer tab
omarchy-shell farid.productive-pomodoro openSettings  # Open popup on Settings tab
omarchy-shell farid.productive-pomodoro togglePanel   # Open/close popup
omarchy-shell farid.productive-pomodoro show          # Open popup on Timer tab
omarchy-shell farid.productive-pomodoro close         # Close popup
omarchy-shell farid.productive-pomodoro hide          # Close popup
```

`addMinute` and `subMinute` follow the same rules as scrolling: ±1 minute,
clamped to `01:00`–`120:00`, pausing a running timer, updating the phase
duration only when the phase is untouched at its default, and ticking only when
time actually changes.

## Settings and persistence

Settings are stored beside the plugin's `id` in the inline `shell.json` entry:

| Key | Default | Meaning |
| --- | --- | --- |
| `workMinutes` | `25` | Work phase length, 1–120 minutes |
| `breakMinutes` | `5` | Break length, 1–120 minutes |
| `longBreakMinutes` | `15` | Long break length, 1–120 minutes |
| `longBreakInterval` | `4` | Long break after this many completed work sessions, 1–12 |
| `countdownStyle` | `"plain"` | `plain`, `slide`, `odometer`, or `flip` |
| `showRing` | `true` | Show the circular progress ring |
| `tickSound` | `true` | Play the scroll tick sound |

Runtime keys saved in the same entry: `statePhase`, `stateRemaining`,
`stateRunning`, `stateDeadline`, `stateCompleted`, `stateTouched`, and
`purposeText`.

## Repository layout

```
manifest.json     Plugin manifest (bar widget, center section, id farid.productive-pomodoro)
BarWidget.qml     Bar widget, popup, timer logic, settings, persistence, IPC
TimerDisplay.qml  Countdown display with plain/slide/odometer/flip styles
i18n/en.json      English UI strings
tick.wav          Bundled mechanical tick sound (75 ms, mono, 22.05 kHz)
preview.png       Popup and bar preview image
LICENSE           MIT license
```

## License

[MIT](LICENSE)
