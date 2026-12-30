# Bloodstats

A small system monitor for Windows 11, written in [Blood](https://blood-lang.org). It shows CPU, memory, GPU and network beside the taskbar clock. Click for two minutes of history and the disk.

[![Windows](https://github.com/tejasnafde/bloodstats/actions/workflows/windows.yml/badge.svg?branch=main)](https://github.com/tejasnafde/bloodstats/actions/workflows/windows.yml)

![The strip at the bottom right and the popup above it, on a plain background](docs/popup.png)

**Early work.** Expect rough edges.

## Download

Get `bloodstats.exe` from the [releases page](https://github.com/tejasnafde/bloodstats/releases) and run it. There is no installer. The build is not signed, so Windows may warn you before it starts. It needs Microsoft's Visual C++ runtime, which many PCs already have.

To quit, right-click the strip or the tray icon.

## What works

Tested on one Windows 11 26H2 laptop, with mouse clicks sent by a script, two screens, a dark taskbar and the main screen at 100% scale:

- The strip sits beside the clock, and hides while another program is full screen.
- A click on the strip opens the popup. A second click, or a click elsewhere, closes it.
- CPU, memory, network, free disk space and GPU agree with Windows' own performance counters. The GPU load was a video encode on the built-in Intel GPU: 21% here, 20 to 21% in Windows.
- After 69 hours it used 7.3 MB of private memory, and 0.13% of one processor core on average.
- A second copy exits by itself, and the program closes cleanly when it is asked to.

For every change, Windows Server 2025 in CI runs the unit tests, compares the Win32 declarations with the Windows headers, reads the sensors, and starts, measures and closes the program.

**Not tested:** a main screen that is scaled, a light taskbar on Windows 11, load on a separate graphics card, disk activity under load, the tray icon and its menu, and "Start with Windows".

**Known limits:**

- Only the letters and digits of the strip take clicks. A click between them goes to the taskbar behind.
- On a narrow screen, or with many apps open, the strip covers taskbar buttons.

## What it reads

It needs no administrator rights, installs no driver, and never uses the network itself.

| Value | Source |
|---|---|
| CPU | `GetSystemTimes`. Task Manager weighs in clock speed, so its number can differ |
| Memory | `GlobalMemoryStatusEx` |
| GPU | Windows' "GPU Engine" performance counters: the busiest engine of any GPU |
| Network | `GetIfTable2`: physical cards that are up |
| Disk | `IOCTL_DISK_PERFORMANCE` for the first disk, and the free space on C: |

Temperatures and fans are left out, because reading them needs a driver.

Windows 11 has no supported way to put text in the taskbar. Bloodstats places its own window over the free space left of the tray icons, and hides it during full-screen apps. A tray icon shows CPU and memory as two bars.

## Build

On Windows, with [Blood 0.0.23](https://github.com/anomalyco/blood), LLVM and the Visual Studio C++ build tools:

```powershell
blood test
blood build monitor.main -o bloodstats.exe
```

`sensor_probe.main` is a console program that prints the same readings, for comparing with Task Manager.

`blood check` and `blood test` also work on a Mac. `tools/link-on-mac.sh` can link the program there, to check that it is complete.

See [CONTRIBUTING.md](CONTRIBUTING.md) for the other checks, and what CI proves.

## Code

| Folder | What it holds |
|---|---|
| `apps/monitor` | The windows, the event loop, the sampler and the layout |
| `apps/sensor-probe` | Prints the readings |
| `lib/stats` | Arithmetic and number formatting, with no system access |
| `lib/draw` | Shapes as plain data, so layout can be tested anywhere |
| `lib/winapi` | Win32 declarations and small helpers for tray apps |

[MIT](LICENSE). See also [THIRD-PARTY.md](THIRD-PARTY.md).
