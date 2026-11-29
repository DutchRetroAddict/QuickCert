<#
    QuickCert v1.0 - build script. Copyright (c) 2026 DutchRetroAddict

    Builds out\QuickCert.exe from source, every time with the latest stable versions:

      1. Go        the latest stable release from go.dev, checked against its SHA-256,
                   kept in %LOCALAPPDATA%\QuickCert-build (no install, nothing on PATH)
      2. csc       QuickCertApp.exe, the window host, with the C# compiler that is part of Windows
                   (.NET Framework 4), so the window shows as QuickCert, not as PowerShell
      3. Caddy     the latest stable release, compiled from its Go source into QuickCert.exe
      4. go-winres the latest release, puts the icon, version info and admin manifest in the exe
      5. go build  QuickCert.exe: main.go + QuickCert.ps1 + QuickCertApp.exe (embedded) + Caddy
      6. Inno Setup out\QuickCert-1.0-setup.exe, the installer (needs Inno Setup 7 on this PC;
                   without it the build still makes QuickCert.exe and says so)

    Double-click build.bat, or:  powershell -ExecutionPolicy Bypass -File build.ps1
    -Offline  builds with the Go and Caddy versions already here (go.mod), without checking for newer ones.
#>
param([switch]$Offline)

$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$Here  = $PSScriptRoot
$Tools = Join-Path $env:LOCALAPPDATA 'QuickCert-build'
$Out   = Join-Path $Here 'out'
$Arch  = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'arm64' } else { 'amd64' }
New-Item -ItemType Directory -Force -Path $Tools, $Out | Out-Null

function Write-Step([string]$Text) { Write-Host ''; Write-Host "== $Text" -ForegroundColor Red }
function Write-Info([string]$Text) { Write-Host "   $Text" -ForegroundColor Gray }

# run a program; stop the build when it fails
function Invoke-Tool([string]$Exe, [string[]]$Arguments) {
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$([IO.Path]::GetFileName($Exe)) $($Arguments -join ' ') failed (exit code $LASTEXITCODE)." }
}

# ------------------------------------------------------------------ 1. Go
Write-Step 'Go: the latest stable release'
if ($Offline) {
    $goDir = Get-ChildItem $Tools -Directory -Filter 'go1.*' | Sort-Object { [version]($_.Name -replace '^go', '') } | Select-Object -Last 1
    if (-not $goDir) { throw 'No Go here yet: run the build once without -Offline.' }
    $goVersion = $goDir.Name
} else {
    # go.dev lists only stable releases here, the newest first
    $releases = Invoke-RestMethod -Uri 'https://go.dev/dl/?mode=json' -UseBasicParsing
    $release  = @($releases | Where-Object { $_.stable }) | Select-Object -First 1
    if (-not $release) { throw 'go.dev did not return a stable Go release.' }
    $goVersion = $release.version
    $file = @($release.files | Where-Object { $_.os -eq 'windows' -and $_.arch -eq $Arch -and $_.kind -eq 'archive' }) | Select-Object -First 1
    if (-not $file) { throw "go.dev has no Windows $Arch archive for $goVersion." }
    $goDir = Get-Item -LiteralPath (Join-Path $Tools $goVersion) -ErrorAction SilentlyContinue
    if (-not $goDir -or -not (Test-Path (Join-Path $goDir.FullName 'go\bin\go.exe'))) {
        $zip = Join-Path $Tools $file.filename
        Write-Info "Downloading $($file.filename) ($([math]::Round($file.size / 1MB)) MB)..."
        Invoke-WebRequest -UseBasicParsing -Uri "https://go.dev/dl/$($file.filename)" -OutFile $zip
        $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $zip).Hash
        if ($hash -ne $file.sha256.ToUpper()) { Remove-Item $zip; throw "The Go download does not match its SHA-256 checksum - not used." }
        Write-Info 'Checksum OK. Unpacking...'
        $target = Join-Path $Tools $goVersion
        if (Test-Path $target) { Remove-Item $target -Recurse -Force }
        New-Item -ItemType Directory -Path $target | Out-Null
        $tar = Join-Path $env:SystemRoot 'System32\tar.exe'
        if (Test-Path $tar) { Invoke-Tool $tar @('-xf', $zip, '-C', $target) }
        else                { Expand-Archive -LiteralPath $zip -DestinationPath $target }
        Remove-Item $zip
        $goDir = Get-Item -LiteralPath $target
        # older Go versions are no longer needed
        Get-ChildItem $Tools -Directory -Filter 'go1.*' | Where-Object { $_.Name -ne $goVersion } | Remove-Item -Recurse -Force
    }
}
$GoExe = Join-Path $goDir.FullName 'go\bin\go.exe'
$env:Path        = (Split-Path $GoExe) + ';' + $env:Path
$env:GOTOOLCHAIN = 'local'                    # this Go, never a download behind our back
$env:GOBIN       = Join-Path $Tools 'bin'     # go-winres goes here
$env:GOOS        = 'windows'
$env:GOARCH      = $Arch
$env:CGO_ENABLED = '0'
$env:GOFLAGS     = '-mod=mod'
Write-Info (& $GoExe version)

Push-Location $Here
try {
    # first: QuickCert.exe has it built in, and the Go steps below look for it
    # ------------------------------------------------------------------ 2. QuickCertApp.exe
    Write-Step 'QuickCertApp.exe: the window host, with its own name and icon'
    $csc = @((Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'),
             (Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe')) | Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $csc) { throw 'The C# compiler of .NET Framework 4 (csc.exe) was not found. It is part of Windows 10 and 11.' }
    # Windows PowerShell 5.1, as installed with Windows
    $sma = Join-Path $env:WINDIR 'Microsoft.NET\assembly\GAC_MSIL\System.Management.Automation\v4.0_3.0.0.0__31bf3856ad364e35\System.Management.Automation.dll'
    if (-not (Test-Path $sma)) { throw "Windows PowerShell 5.1 was not found ($sma)." }
    $hostExe = Join-Path $Here 'host\QuickCertApp.exe'
    Invoke-Tool $csc @('/nologo', '/target:winexe', '/optimize+', '/platform:anycpu', "/out:$hostExe",
        "/win32icon:$(Join-Path $Here 'assets\icon\quickcert.ico')", "/reference:$sma", '/reference:System.Windows.Forms.dll',
        (Join-Path $Here 'host\QuickCertApp.cs'))
    Write-Info "-> $hostExe"

    # ------------------------------------------------------------------ 3. Caddy
    Write-Step 'Caddy: the latest stable release, from source'
    if (-not $Offline) {
        # @latest is the newest release that is not a pre-release (beta, rc)
        Invoke-Tool $GoExe @('get', 'github.com/caddyserver/caddy/v2@latest')
    }
    Invoke-Tool $GoExe @('mod', 'tidy')
    $caddyVersion = (& $GoExe list -m -f '{{.Version}}' github.com/caddyserver/caddy/v2)
    Write-Info "Caddy $caddyVersion"

    # ------------------------------------------------------------------ 4. go-winres
    Write-Step 'go-winres: icon, version info and administrator manifest'
    $winres = Join-Path $env:GOBIN 'go-winres.exe'
    if (-not $Offline -or -not (Test-Path $winres)) {
        Invoke-Tool $GoExe @('install', 'github.com/tc-hib/go-winres@latest')
    }
    Get-ChildItem $Here -Filter 'rsrc_windows_*.syso' | Remove-Item
    Invoke-Tool $winres @('make', '--in', 'winres\winres.json', '--out', 'rsrc')

    # ------------------------------------------------------------------ 5. QuickCert.exe
    Write-Step 'Building QuickCert.exe'
    $exe = Join-Path $Out 'QuickCert.exe'
    Invoke-Tool $GoExe @('vet', '.')
    # -H windowsgui: no console window; -s -w: smaller; -trimpath: no build paths inside
    Invoke-Tool $GoExe @('build', '-trimpath', '-ldflags', '-s -w -H windowsgui', '-o', $exe, '.')

    $sha = (Get-FileHash -Algorithm SHA256 -LiteralPath $exe).Hash
    $info = @(
        "QuickCert v1.0 - Copyright (c) 2026 DutchRetroAddict"
        "Built      $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
        "Go         $goVersion"
        "Caddy      $caddyVersion (Apache License 2.0)"
        "Platform   windows/$Arch"
        "SHA-256    $sha"
    )
    # ------------------------------------------------------------------ 6. the installer
    Write-Step 'Installer: Inno Setup 7 with the look of the TurboClad Installer Kit'
    $iscc = @((Join-Path $env:ProgramFiles 'Inno Setup 7\ISCC.exe'),
              (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 7\ISCC.exe'),
              (Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 7\ISCC.exe')) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    $setupExe = Join-Path $Out 'QuickCert-1.0-setup.exe'
    if ($iscc) {
        $kit = Join-Path $Here 'installer\kit'
        # the colours of the controls, made from the dark style of this Inno Setup
        & (Join-Path $kit 'look\make-style.ps1') -Iscc $iscc -Out (Join-Path $kit 'look\gen\turboclad-dark.vsf')
        $innoArch = if ($Arch -eq 'arm64') { 'arm64' } else { 'x64compatible' }
        Invoke-Tool $iscc @('/Q', "/DArch=$innoArch", (Join-Path $Here 'installer\QuickCert.iss'))
        Write-Info "-> $setupExe"
        $info += "Installer  QuickCert-1.0-setup.exe, SHA-256 $((Get-FileHash -Algorithm SHA256 -LiteralPath $setupExe).Hash)"
    } else {
        Write-Host '   Inno Setup 7 is not installed, so there is no installer this time (QuickCert.exe is ready).' -ForegroundColor Yellow
        Write-Host '   Get it from https://jrsoftware.org/isdl.php and run build.bat again.' -ForegroundColor Yellow
        if (Test-Path $setupExe) { Remove-Item $setupExe }
    }

    Set-Content -Path (Join-Path $Out 'BUILD-INFO.txt') -Value $info -Encoding UTF8
    Copy-Item (Join-Path $Here 'THIRD-PARTY-NOTICES.md') $Out -Force
    Copy-Item (Join-Path $Here 'LICENSE') (Join-Path $Out 'LICENSE.txt') -Force
    Copy-Item (Join-Path $Here 'NOTICE') (Join-Path $Out 'NOTICE.txt') -Force

    Write-Step 'Done'
    $info | ForEach-Object { Write-Info $_ }
    Write-Info "-> $exe ($([math]::Round((Get-Item $exe).Length / 1MB, 1)) MB)"
} finally {
    Pop-Location
}
