$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing,UIAutomationClient,UIAutomationTypes
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class ExplorerShot {
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hwnd,IntPtr z,int x,int y,int w,int h,uint flags);
    [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr context);
}
'@
[void][ExplorerShot]::SetProcessDpiAwarenessContext([IntPtr](-4))
$guide = Join-Path $env:RUNNER_TEMP 'Сеньор Кабаньезе'
$shell = New-Object -ComObject Shell.Application
$window = $null
try {
    Start-Process explorer.exe -ArgumentList ('"' + $guide + '"')
    for ($i = 0; !$window -and $i -lt 40; $i++) {
        Start-Sleep -Milliseconds 250
        $window = $shell.Windows() | Where-Object { try {$_.Document.Folder.Self.Path -eq $guide} catch {$false} } | Select-Object -First 1
    }
    if (!$window) { throw 'Explorer window unavailable on this runner' }
    $handle = [IntPtr]$window.HWND
    [void][ExplorerShot]::SetWindowPos($handle,[IntPtr]::Zero,25,28,830,385,64)
    [void][ExplorerShot]::SetForegroundWindow($handle)
    $window.Document.CurrentViewMode = 4
    Start-Sleep -Milliseconds 700
    $ui = [Windows.Automation.AutomationElement]::FromHandle($handle)
    $entry = $ui.FindAll([Windows.Automation.TreeScope]::Descendants,[Windows.Automation.Condition]::TrueCondition) |
        Where-Object { $_.Current.Name -match '^senor-kabanyeze-windows(\.exe)?$' } | Select-Object -First 1
    if (!$entry) { throw 'Portable file did not appear in Explorer' }
    $row = $entry.Current.BoundingRectangle
    $bounds = $ui.Current.BoundingRectangle
    $left = [int]$row.X-4
    $top = [int]$bounds.Y+5
    $width = [int][Math]::Min(630,$bounds.Right-$left-10)
    $height = [int]($row.Bottom-$top+35)
    if ($width -lt 250 -or $height -lt 60) { throw 'Invalid file view' }
    $image = New-Object Drawing.Bitmap($width,$height)
    $g = [Drawing.Graphics]::FromImage($image)
    try {
        $g.CopyFromScreen($left,$top,0,0,$image.Size)
        $image.Save((Join-Path $env:RUNNER_TEMP 'explorer-shot.png'),[Drawing.Imaging.ImageFormat]::Png)
    } finally { $g.Dispose(); $image.Dispose() }
} finally { if ($window) {$window.Quit()} }
