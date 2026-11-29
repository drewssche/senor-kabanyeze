$ErrorActionPreference = 'Stop'
$directory = Join-Path $env:RUNNER_TEMP ('Кабаньезе ' + [guid]::NewGuid().ToString('N'))
New-Item $directory -ItemType Directory | Out-Null
$url = 'https://github.com/drewssche/senor-kabanyeze/releases/latest/download/'
$file = Join-Path $directory 'Мой Кабаньезе.exe'
$receipt = (Invoke-WebRequest ($url + 'windows-release.txt') -UseBasicParsing).Content
if ($receipt -is [byte[]]) { $receipt = [Text.Encoding]::ASCII.GetString($receipt) }
$parts = $receipt.Trim().Split('|')
Invoke-WebRequest ($url + 'senor-kabanyeze-windows.exe') -OutFile $file -UseBasicParsing
if ((Get-FileHash $file -Algorithm SHA256).Hash.ToLowerInvariant() -ne $parts[4]) { throw 'Download hash mismatch' }

if (!(Get-ChildItem "${env:ProgramFiles(x86)}\Microsoft\EdgeWebView\Application" -Filter msedgewebview2.exe -Recurse -ErrorAction SilentlyContinue)) {
    $bootstrap = Join-Path $env:RUNNER_TEMP 'MicrosoftEdgeWebView2Setup.exe'
    Invoke-WebRequest 'https://go.microsoft.com/fwlink/p/?LinkId=2124703' -OutFile $bootstrap -UseBasicParsing
    if ((Get-AuthenticodeSignature $bootstrap).Status -ne 'Valid') { throw 'WebView2 bootstrap signature is invalid' }
    $setup = Start-Process $bootstrap -ArgumentList '/silent /install' -Wait -PassThru
    if ($setup.ExitCode -ne 0) { throw 'WebView2 installation unsuccessful' }
}
# Exercise the real first launch, including WebView2 and the model-ready signal.
$id = [guid]::NewGuid().ToString('N')
$ready = New-Object System.Threading.EventWaitHandle($false, [System.Threading.EventResetMode]::ManualReset, ('Local\SirKabanyeze.Ready.' + $id))
$launch = Start-Process $file -ArgumentList ('--kabaneze-update ' + $id) -PassThru
if (!$ready.WaitOne(90000) -or !$launch.WaitForExit(10000) -or $launch.ExitCode -ne 0) { throw 'Desktop scene did not report ready' }
$ready.Dispose()
$cache = Join-Path $env:LOCALAPPDATA 'SirKabanyeze\Runtime'
$actor = Get-ChildItem $cache -Recurse -Filter 'Сеньор Кабаньезе.exe' | Select-Object -First 1
if (!$actor -or (Get-ChildItem $directory -Force).Count -ne 1) { throw 'Portable folder should contain only the downloaded EXE' }
Get-Process | Where-Object { $_.Path -eq $actor.FullName } | Stop-Process -Force
Write-Host 'Portable EXE rendered the scene in an empty directory.'
$guide = New-Item -ItemType Directory (Join-Path $env:RUNNER_TEMP 'Сеньор Кабаньезе')
Copy-Item $file (Join-Path $guide.FullName 'senor-kabanyeze-windows.exe')


# Run off the UI thread while the dispatcher drives the real release dialog and relaunch.
$scratch = New-Item -ItemType Directory (Join-Path $env:RUNNER_TEMP ('ReleaseSmoke-' + $id))
$harness = Join-Path $scratch.FullName 'Smoke.exe'
Copy-Item (Join-Path $actor.DirectoryName 'release-key.txt') $scratch.FullName
$record = Join-Path $scratch.FullName 'receipt.txt'
[IO.File]::WriteAllText($record,$receipt.Trim())
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$windowsBase = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\WPF\WindowsBase.dll'
$wpf = Split-Path -Parent $windowsBase
$refs = @('PresentationCore','PresentationFramework') | ForEach-Object { '/r:' + (Join-Path $wpf ($_ + '.dll')) }
$webRefs = @('Microsoft.Web.WebView2.Core','Microsoft.Web.WebView2.Wpf') | ForEach-Object { '/r:' + (Join-Path $actor.DirectoryName ($_ + '.dll')) }
& $compiler @refs @webRefs /r:System.Drawing.dll /r:System.Xaml.dll /nologo /target:exe /platform:x64 "/out:$harness" /r:System.Windows.Forms.dll "/r:$windowsBase" (Join-Path $PSScriptRoot 'update-smoke.cs')
if ($LASTEXITCODE -ne 0) { throw 'Harness compilation failed' }
$env:KABANEZE_PORTABLE = $file
& $harness $actor.FullName $parts[0] $file $record
if ($LASTEXITCODE -ne 0) { throw 'Update verification failed' }
if ((Get-ChildItem $directory -Force).Count -ne 1) { throw 'Update left sibling files' }
Write-Host 'Anonymous signed release, rejection of tampered bytes and the Bitrix shortcut and both WebView2 settings sliders passed.'

# Start the previous, publicly distributed desktop build and accept the real update dialog.
if ([version]$parts[0] -gt [version]'1.4.0') {
    Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class ReleaseTestButtons {
    [DllImport("user32.dll", SetLastError=true)] public static extern bool PostMessage(IntPtr hwnd, uint msg, IntPtr wp, IntPtr lp);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hwnd);
}
'@
    function Press-TestButton($button,$parent) {
        $invoke=$null
        if($button.TryGetCurrentPattern([Windows.Automation.InvokePattern]::Pattern,[ref]$invoke)) { $invoke.Invoke();return }
        $handle=[IntPtr]$button.Current.NativeWindowHandle
        if($handle -ne [IntPtr]::Zero -and [ReleaseTestButtons]::PostMessage($handle,0x00F5,[IntPtr]::Zero,[IntPtr]::Zero)){return}
        [void][ReleaseTestButtons]::SetForegroundWindow([IntPtr]$parent.Current.NativeWindowHandle)
        $button.SetFocus()
        [System.Windows.Forms.SendKeys]::SendWait(' ')
    }
    $legacyDir = New-Item -ItemType Directory (Join-Path $env:RUNNER_TEMP ('Previous-' + $id))
    $previous = Join-Path $legacyDir.FullName 'Кабаньезе для друга.exe'
    $releases = Invoke-RestMethod 'https://api.github.com/repos/drewssche/senor-kabanyeze/releases?per_page=100' -Headers @{ Authorization = "Bearer $env:GH_TOKEN" }
    $previousVersion = $releases | Where-Object { !$_.draft -and !$_.prerelease -and $_.tag_name -match '^v[0-9]+\.[0-9]+\.[0-9]+$' } |
        ForEach-Object { [version]$_.tag_name.Substring(1) } |
        Where-Object { $_ -ge [version]'1.4.0' -and $_ -lt [version]$parts[0] } |
        Sort-Object -Descending | Select-Object -First 1
    if (!$previousVersion) { throw 'Previous public version could not be found' }
    $base = "https://github.com/drewssche/senor-kabanyeze/releases/download/v$previousVersion/"
    Invoke-WebRequest ($base + 'senor-kabaneze-windows.exe') -OutFile $previous -UseBasicParsing
    # Close the copy created by this test on the disposable runner.
    Get-Process | Where-Object { $_.Path -eq $actor.FullName } | Stop-Process -Force
    $stamp = [guid]::NewGuid().ToString('N')
    $signal = New-Object System.Threading.EventWaitHandle($false, [System.Threading.EventResetMode]::ManualReset, ('Local\SirKabanyeze.Ready.' + $stamp))
    $warm = Start-Process $previous -ArgumentList ('--kabaneze-update ' + $stamp) -PassThru
    if (!$signal.WaitOne(90000) -or !$warm.WaitForExit(10000) -or $warm.ExitCode -ne 0) { throw 'Previous scene failed' }
    $signal.Dispose()
    $previousPet = if ($previousVersion -lt [version]'1.9.2') { 'Кабанезе' } else { 'Кабаньезе' }
    $pastActor = (Get-ChildItem $cache -Recurse -Filter "Сеньор $previousPet.exe" | Where-Object { $_.Directory.Name -like "$previousVersion-*" } | Select-Object -First 1)
    Get-Process | Where-Object { $_.Path -eq $pastActor.FullName } | Stop-Process -Force
    $env:KABANEZE_PORTABLE = $previous
    Write-Host "Launching previous app and selecting Check for updates."
    $before = Start-Process $pastActor.FullName -ArgumentList '--check-update-menu' -PassThru
    $root = [Windows.Automation.AutomationElement]::RootElement
    $windowName = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::NameProperty, "Обновление $previousPet")
    $buttonName = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::NameProperty, 'Обновить')
    $dialog = $null
    for ($i=0; $i -lt 110 -and !$dialog; $i++) {
        Start-Sleep -Milliseconds 350
        $dialog = $root.FindFirst([Windows.Automation.TreeScope]::Children,$windowName)
    }
    if (!$dialog) { throw 'Real previous version did not offer an update' }
    $button = $dialog.FindFirst([Windows.Automation.TreeScope]::Descendants,$buttonName)
    if (!$button) { throw 'Update button is missing' }
    Write-Host "Update button found in the result dialog."
    Press-TestButton $button $dialog
    for ($i=0; $i -lt 120 -and !$before.HasExited; $i++) {
        Start-Sleep -Seconds 1
        $visible=$root.FindAll([Windows.Automation.TreeScope]::Children,[Windows.Automation.Condition]::TrueCondition)
        foreach ($w in $visible) {
            if ($w.Current.Name -eq 'Open File - Security Warning') {
                $labels=$w.FindAll([Windows.Automation.TreeScope]::Descendants,[Windows.Automation.Condition]::TrueCondition) | ForEach-Object {$_.Current.Name}
                if (($labels -join ' ') -like '*Кабаньезе для друга.exe*') {
                    $runName = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::NameProperty, 'Run')
                    $allow=$w.FindFirst([Windows.Automation.TreeScope]::Descendants,$runName)
                    if($allow){Press-TestButton $allow $w;Write-Host 'Confirmed the named demo executable on this runner.'}
                }
            }
        }
        if($i % 20 -eq 0){Write-Host ('Visible windows: ' + (($visible | ForEach-Object {$_.Current.Name}) -join ', '))}
    }
    if (!$before.HasExited) {
        $visible=$root.FindAll([Windows.Automation.TreeScope]::Children,[Windows.Automation.Condition]::TrueCondition)
        foreach($w in $visible) {
            if($w.Current.Name -match 'Кабаньезе|Warning|Screen') {
                Write-Host (($w.FindAll([Windows.Automation.TreeScope]::Descendants,[Windows.Automation.Condition]::TrueCondition) | ForEach-Object {$_.Current.Name}) -join ', ')
            }
        }
        throw 'Old application did not finish handing off'
    }
    if ((Get-FileHash $previous -Algorithm SHA256).Hash.ToLowerInvariant() -ne $parts[4]) { throw 'Previous EXE did not become the latest signed release' }
    if (!(Get-Process | Where-Object { $_.Path -eq $actor.FullName }) -or (Get-ChildItem $legacyDir -Force).Count -ne 1) { throw 'New companion did not take over the portable folder' }
    Write-Host ('Actual tray update from ' + $previousVersion + ' to ' + $parts[0] + ' verified, including live relaunch.')
}
