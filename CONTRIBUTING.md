# Contributing

Bug reports and small pull requests are welcome. For a big change, open an issue first.

## Tools

- [Blood 0.0.23](https://github.com/anomalyco/blood/releases/tag/v0.0.23)
- To build on Windows: LLVM and the Visual Studio C++ build tools

## Check, test, build

From the root of the repo:

```powershell
blood check
blood test
blood build monitor.main -o bloodstats.exe
blood build sensor_probe.main -o sensor-probe.exe
```

`blood check` and `blood test` also work on a Mac.

If you change a declaration in `lib/winapi`, compare it with the Windows headers. This needs Python and clang++, and a shell such as Git Bash:

```sh
tools/fetch-reference.sh
python tools/check-win32.py reference/mingw-w64/mingw-w64-headers clang++
```

`tools/smoke.ps1 -Exe bloodstats.exe` starts the program, opens and closes the popup, measures it and quits it. It takes over a minute. Quit any running Bloodstats first.

## What CI proves

Every pull request runs all of the above on a Windows Server 2025 machine. It proves that the code builds, that the unit tests pass, that the declarations match the headers, that the sensors can be read, and that the program starts, opens and closes its popup, quits, and stays under 15 MB and 0.5% of one core.

It does not prove that anything looks right, or that it works on Windows 11, with a load on a graphics card, or on a scaled screen. Say in the pull request what you tried yourself.
