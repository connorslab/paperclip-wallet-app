# Use an isolated Windows CI user with no pre-existing Paperclip install.
param([Parameter(Mandatory)][string] $Bundle, [Parameter(Mandatory)][string] $Output)
$ErrorActionPreference = 'Stop'
$compiler = Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'
$install = Join-Path $env:LOCALAPPDATA 'Programs\Paperclip Wallet'
$data = Join-Path $env:LOCALAPPDATA 'Paperclip'
if ((Test-Path $install) -or (Test-Path $data)) { throw 'Use a fresh Windows test user.' }
New-Item -ItemType Directory -Path $data | Out-Null
$marker = Join-Path $data 'installer-test.txt'
$expected = [guid]::NewGuid().ToString()
Set-Content -LiteralPath $marker -Value $expected
function Run-Installer([string] $Executable) {
    $process = Start-Process -FilePath $Executable -ArgumentList '/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART','/SP-' -Wait -PassThru
    if ($process.ExitCode -ne 0) { throw "Installer exit code $($process.ExitCode)" }
    if ((Get-Content -LiteralPath $marker -Raw).Trim() -ne $expected) { throw 'Wallet data marker changed.' }
}

foreach ($version in '0.1.99','0.2.0') {
    & $compiler "/DBundle=$Bundle" "/DOutput=$Output" "/DAppVersion=$version" "$PSScriptRoot\Paperclip.iss"
    if ($LASTEXITCODE -ne 0) { throw 'Installer compilation failed.' }
    Run-Installer (Join-Path $Output "Paperclip-Wallet-$version-windows-x64.exe")
    foreach ($file in 'PaperclipLauncher.exe','paperclip-walletd.exe','PaperclipJars\PaperclipJars.exe','PaperclipTor\tor\tor.exe','runtime.json') {
        $actual = (Get-FileHash (Join-Path $install $file)).Hash
        if ($actual -ne (Get-FileHash (Join-Path $Bundle "PaperclipLauncher\$file")).Hash) { throw "Invalid installed $file" }
    }
    if (Test-Path "$install\PaperclipLauncherQA*") { throw 'QA runtime included in installation.' }
}
Run-Installer (Join-Path $install 'unins000.exe')
if (Test-Path (Join-Path $install 'PaperclipLauncher.exe')) { throw 'Uninstall left the launcher installed.' }
Remove-Item -LiteralPath $marker
