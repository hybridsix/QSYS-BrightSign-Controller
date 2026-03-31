# BrightSign Controller for Q-SYS

A Q-SYS plugin that controls BrightSign media players from within Q-SYS Designer and Core. It combines two communication methods:

- **UDP variables** -- push presentation variables to a running BrightSign presentation
- **DWS API (HTTPS)** -- poll player status and issue commands (reboot, HDMI power save)

## Features

- 8 configurable UDP variable slots with individual push buttons and a "Push All" batch send
- Live status polling: online/offline LED, device model, serial, firmware version, uptime, IP address
- Reboot command via the DWS REST API
- HDMI power save toggle (enable/disable video output)
- HTTP Digest authentication for the BrightSign Local DWS
- Adaptive poll backoff when the player is unreachable
- Setup page showing current configuration at a glance

## Requirements

- Q-SYS Designer 9.x or later
- Q-SYS Core (any model)
- BrightSign player running BrightSign OS 9.0.218+ (HTTPS-only DWS)
- Network connectivity between the Core and the BrightSign player

## Installation

Copy the compiled `BrightSign Controller.qplug` file to:

```
%USERPROFILE%\Documents\QSC\Q-Sys Designer\Plugins\BrightSign Controller\
```

Restart Q-SYS Designer. The plugin appears under **Hybridsix Software > BrightSign Controller** in the plugin browser.

## Configuration

Open the plugin's Properties panel in Q-SYS Designer and set:

| Property | Description | Default |
|---|---|---|
| Player Name | Friendly label shown on the block face | *(empty)* |
| Hostname or IP | BrightSign player address (e.g. `192.168.1.100`) | *(empty)* |
| DWS Password | Password for the Diagnostic Web Server (default is player serial number) | *(empty)* |
| HTTPS Port | DWS HTTPS port | `443` |
| UDP Destination Port | UDP listener port configured on the BrightSign | `5000` |
| Poll Interval (s) | Seconds between DWS status polls | `10` |

### BrightSign-side setup

1. In BA:connected (or BrightAuthor), configure the UDP receiver port under **Presentation Settings > Interactive > Networking**.
2. The DWS password defaults to the player's serial number. You can change it via the DWS web interface at `https://<player-ip>/`.

## UDP Variable Format

Each variable is sent as a UDP packet in the format:

```
variableName:value
```

When using "Push All", populated slots are batched into a single packet delimited by `!!`:

```
zone:lobby!!volume:75!!brightness:100
```

## Building from Source

### Prerequisites

- PLUGCC.exe (Q-SYS plugin compiler) in `plugincompile/`
- Git for Windows (provides `sh` for the version bump script)
- `uuidgen.exe` in `plugincompile/` (generates the plugin GUID on first build)

### Build

The VS Code build task (Ctrl+Shift+B) runs three steps:

1. Bumps the BuildVersion in `info.lua` (and generates a GUID on first build)
2. Runs PLUGCC to compile `plugin.lua` + all includes into `BrightSign Controller.qplug`
3. Copies the `.qplug` to the Q-SYS Designer plugins directory

You can also compile manually:

```
plugincompile\PLUGCC.exe "BrightSign Controller" plugin.lua
```

## Project Structure

```
plugin.lua              Entry point / orchestrator (PLUGCC reads this)
info.lua                Plugin identity (name, version, GUID)
properties.lua          Designer-time properties
controls.lua            Control definitions (buttons, LEDs, text, knobs)
layout.lua              Pixel-level panel layout
pages.lua               Tab page definitions
model.lua               Hardware model entry
runtime.lua             All live Core logic (polling, UDP, digest auth)
pins.lua                Signal pins (empty -- control-only plugin)
components.lua          Internal DSP components (empty)
wiring.lua              Internal component wiring (empty)
rectify_properties.lua  Dynamic property visibility (empty)
plugincompile/          Build tooling (PLUGCC, uuidgen, scripts)
.vscode/                VS Code build tasks and settings
```

## License

Copyright (c) Michael King. All rights reserved.

## Author

Michael King / [Hybridsix Software](https://github.com/Hybridsix)
