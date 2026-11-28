$ErrorActionPreference = 'Stop'
$directory = Join-Path $env:RUNNER_TEMP ('Кабанезе ' + [guid]::NewGuid().ToString('N'))
New-Item $directory -ItemType Directory | Out-Null
$url = 'https://github.com/drewssche/senor-kabaneze/releases/latest/download/'
$file = Join-Path $directory 'Мой Кабанезе.exe'
$receipt = (Invoke-WebRequest ($url + 'windows-update.txt') -UseBasicParsing).Content
if ($receipt -is [byte[]]) { $receipt = [Text.Encoding]::ASCII.GetString($receipt) }
$parts = $receipt.Trim().Split('|')
Invoke-WebRequest ($url + 'senor-kabaneze-windows.exe') -OutFile $file -UseBasicParsing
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
$actor = Get-ChildItem $cache -Recurse -Filter 'Сеньор Кабанезе.exe' | Select-Object -First 1
if (!$actor -or (Get-ChildItem $directory -Force).Count -ne 1) { throw 'Portable folder should contain only the downloaded EXE' }
Get-Process | Where-Object { $_.Path -eq $actor.FullName } | Stop-Process -Force
Write-Host 'Portable EXE rendered the scene in an empty directory.'

# Run off the UI thread while the dispatcher drives the real release dialog and relaunch.
$scratch = New-Item -ItemType Directory (Join-Path $env:RUNNER_TEMP ('ReleaseSmoke-' + $id))
$harness = Join-Path $scratch.FullName 'Smoke.exe'
Copy-Item (Join-Path $actor.DirectoryName 'release-key.txt') $scratch.FullName
$record = Join-Path $scratch.FullName 'receipt.txt'
[IO.File]::WriteAllText($record,$receipt.Trim())
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$windowsBase = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\WPF\WindowsBase.dll'
& $compiler /nologo /target:exe /platform:x64 "/out:$harness" /r:System.Windows.Forms.dll "/r:$windowsBase" (Join-Path $PSScriptRoot 'update-smoke.cs')
if ($LASTEXITCODE -ne 0) { throw 'Harness compilation failed' }
$env:KABANEZE_PORTABLE = $file
& $harness $actor.FullName $parts[0] $file $record
if ($LASTEXITCODE -ne 0) { throw 'Update verification failed' }
if ((Get-ChildItem $directory -Force).Count -ne 1) { throw 'Update left sibling files' }
Write-Host 'Signed anonymous feed, update prompt, EXE replacement and rendered relaunch passed.'
