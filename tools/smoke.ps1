<#
Starts the monitor, checks that its windows exist, measures it while idle, and closes it.
Prints private memory, CPU time and handle growth. Fails when a limit in DESIGN.md is broken.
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
public static class Win {
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string title);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hwnd, uint msg, IntPtr w, IntPtr l);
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

if ($Screenshot) {
    try {
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing
        $area = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        $image = New-Object System.Drawing.Bitmap $area.Width, $area.Height
        [System.Drawing.Graphics]::FromImage($image).CopyFromScreen($area.Location, [System.Drawing.Point]::Empty, $area.Size)
        $image.Save((Join-Path (Get-Location) $Screenshot))
    } catch { Write-Warning "No screenshot: $_" }
}

# WM_CLOSE asks the app to quit the way Windows would.
$null = [Win]::PostMessage($strip, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
if (-not $app.WaitForExit(5000)) { $app.Kill(); throw 'The monitor did not close' }
if ($app.ExitCode -ne 0) { throw "The monitor closed with code $($app.ExitCode)" }
if ($after.PrivateMB -gt 15) { throw "Private memory is $($after.PrivateMB) MB; the limit is 15" }
if ($cpuPercent -gt 0.5) { throw 'Idle CPU is above 0.5% of one core' }
if ($after.Gdi - $before.Gdi -gt 2 -or $after.User - $before.User -gt 2) { throw 'The monitor leaks GDI or USER objects' }
Write-Host 'ok'
