<#
Starts the monitor, measures it while idle, opens and closes its popup, and quits it.
Prints private memory, CPU time and handle growth, and fails above the limits at the end.
#>
param(
    [Parameter(Mandatory)] [string]$Exe,
    [int]$Seconds = 60,
    [string]$Screenshot = ''
)
$ErrorActionPreference = 'Stop'

Add-Type @'
using System;
using System.Runtime.InteropServices;
public struct Rect { public int Left, Top, Right, Bottom; }
public struct Pt { public int X, Y; }
public static class Win {
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hwnd, out Rect rect);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string title);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hwnd, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(Pt point);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint process);
    [DllImport("user32.dll")] public static extern uint GetGuiResources(IntPtr process, uint kind);
}
'@

$app = Start-Process $Exe -PassThru
$null = $app.Handle
Start-Sleep 10
if ($app.HasExited) { throw "The monitor stopped by itself with code $($app.ExitCode)" }
$strip = [Win]::FindWindow('Bloodstats', 'Bloodstats')
if ($strip -eq [IntPtr]::Zero) { throw 'The strip window was not created' }

function Measure-App {
    $app.Refresh()
    [pscustomobject]@{
        PrivateMB = [math]::Round($app.PrivateMemorySize64 / 1MB, 1)
        CpuMs     = $app.TotalProcessorTime.TotalMilliseconds
        Handles   = $app.HandleCount
        Gdi       = [Win]::GetGuiResources($app.Handle, 0)
        User      = [Win]::GetGuiResources($app.Handle, 1)
    }
}

$before = Measure-App
Start-Sleep $Seconds
$after = Measure-App
$before, $after | Format-Table | Out-String | Write-Host
$cpuPercent = ($after.CpuMs - $before.CpuMs) / ($Seconds * 10)
Write-Host ('CPU: {0:N3}% of one core' -f $cpuPercent)

# Every part of the strip takes clicks, not only its letters.
$at = New-Object Rect
if (-not [Win]::IsWindowVisible($strip) -or -not [Win]::GetWindowRect($strip, [ref]$at)) { throw 'The strip is not on the screen' }
$points = 0; $hits = 0
for ($y = $at.Top + 1; $y -lt $at.Bottom; $y += 3) {
    for ($x = $at.Left + 1; $x -lt $at.Right; $x += 3) {
        $point = New-Object Pt; $point.X = $x; $point.Y = $y
        $owner = [uint32]0
        $null = [Win]::GetWindowThreadProcessId([Win]::WindowFromPoint($point), [ref]$owner)
        $points++
        if ($owner -eq $app.Id) { $hits++ }
    }
}
Write-Host "Clicks: $hits of $points points on the strip"
if ($points -eq 0 -or $hits -ne $points) { throw 'Part of the strip does not take clicks' }

# A click on the strip opens the popup, and a second one closes it.
$popup = [Win]::FindWindow('Bloodstats', 'Bloodstats details')
if ($popup -eq [IntPtr]::Zero -or [Win]::IsWindowVisible($popup)) { throw 'The popup should exist and be hidden' }
$null = [Win]::PostMessage($strip, 0x0202, [IntPtr]::Zero, [IntPtr]::Zero)
Start-Sleep 5
if (-not [Win]::IsWindowVisible($popup)) { throw 'A click did not open the popup' }

if ($Screenshot) {
    try {
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing
        # Only the corner with the strip and the popup, not whatever else is on the screen.
        $screen = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        $area = New-Object System.Drawing.Rectangle ($screen.Right - 520), ($screen.Bottom - 48), 520, 48
        $below = New-Object Rect
        if ([Win]::GetWindowRect($popup, [ref]$below)) { $area = [System.Drawing.Rectangle]::FromLTRB($below.Left, $below.Top, $below.Right, $screen.Bottom) }
        $image = New-Object System.Drawing.Bitmap $area.Width, $area.Height
        [System.Drawing.Graphics]::FromImage($image).CopyFromScreen($area.Location, [System.Drawing.Point]::Empty, $area.Size)
        $image.Save((Join-Path (Get-Location) $Screenshot))
    } catch { Write-Warning "No screenshot: $_" }
}

$null = [Win]::PostMessage($strip, 0x0202, [IntPtr]::Zero, [IntPtr]::Zero)
Start-Sleep 1
if ([Win]::IsWindowVisible($popup)) { throw 'A second click did not close the popup' }

# WM_CLOSE asks the app to quit the way Windows would.
$null = [Win]::PostMessage($strip, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
if (-not $app.WaitForExit(5000)) { $app.Kill(); throw 'The monitor did not close' }
if ($app.ExitCode -ne 0) { throw "The monitor closed with code $($app.ExitCode)" }
if ($after.PrivateMB -gt 15) { throw "Private memory is $($after.PrivateMB) MB; the limit is 15" }
if ($cpuPercent -gt 0.5) { throw 'Idle CPU is above 0.5% of one core' }
if ($after.Gdi - $before.Gdi -gt 2 -or $after.User - $before.User -gt 2) { throw 'The monitor leaks GDI or USER objects' }
Write-Host 'ok'
