# TurboClad Installer Kit · © 2026 DutchRetroAddict
# Makes the look's colours: look\gen\turboclad-dark.vsf, a VCL style made from the dark style that
# comes with Inno Setup 7 (see make-style.cs). check-look.cmd calls it before ISCC; call it from a
# product's own build the same way:  make-style.ps1 -Iscc <path to ISCC.exe> -Out <kit>\look\gen\turboclad-dark.vsf
param([Parameter(Mandatory)][string]$Iscc, [Parameter(Mandatory)][string]$Out)
$ErrorActionPreference = 'Stop'
$src = Join-Path (Split-Path $Iscc) 'SetupCustomStyle.e64'
if (-not (Test-Path $src)) { throw "No SetupCustomStyle.e64 next to $Iscc. The installer needs Inno Setup 7." }
Add-Type -Path (Join-Path $PSScriptRoot 'make-style.cs')
Write-Host ([TurboCladStyle]::Run($src, [IO.Path]::GetFullPath($Out)))
