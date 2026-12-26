# Bloodstats

A small system monitor for Windows 11, written in [Blood](https://blood-lang.org). It shows CPU, memory, GPU and network beside the taskbar clock. Click for two minutes of history and the disk.

**Early work.** Expect rough edges.

## What works

| | Checked how |
|---|---|
| Rates, percentages, history, layout | Unit tests |
| Win32 declarations | Compared with the Windows headers by a C++ compiler |
| Starting, the strip, the popup, reading the sensors, memory, idle CPU, closing | On a Windows Server 2025 runner for every change |

**Not checked yet:** Windows 11 itself, readings from a real graphics card, scaled screens, the dark taskbar, full-screen apps, and "Start with Windows".

On that runner, after a minute of idling, it used 8.2 MB of private memory and 0.08% of one processor core.

**Known limit:** on a narrow screen, or with many apps open, the strip covers taskbar buttons.

There is no download yet. Each [workflow run](../../actions) keeps an unsigned build for 14 days.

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

The program needs Microsoft's Visual C++ runtime, which many PCs already have.

On Windows, with [Blood 0.0.23](https://github.com/anomalyco/blood), LLVM and the Visual Studio C++ build tools:

```powershell
blood test
blood build monitor.main -o bloodstats.exe
```

`sensor_probe.main` is a console program that prints the same readings, for comparing with Task Manager.

`blood check` and `blood test` also work on a Mac. `tools/link-on-mac.sh` can link the program there, to check that it is complete.

## Code

| Folder | What it holds |
|---|---|
| `apps/monitor` | The windows, the event loop, the sampler and the layout |
| `apps/sensor-probe` | Prints the readings |
| `lib/stats` | Arithmetic and number formatting, with no system access |
| `lib/draw` | Shapes as plain data, so layout can be tested anywhere |
| `lib/winapi` | Win32 declarations and small helpers for tray apps |

[MIT](LICENSE). See also [THIRD-PARTY.md](THIRD-PARTY.md).
