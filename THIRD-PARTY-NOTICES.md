# Third-party software in QuickCert

QuickCert.exe contains software made by others, compiled from its source code by `build.ps1`.

## Caddy

- Project: https://github.com/caddyserver/caddy
- Copyright 2015 Matthew Holt and The Caddy Authors
- License: Apache License 2.0 (https://www.apache.org/licenses/LICENSE-2.0)

Caddy is the web server inside QuickCert.exe that acts as the local HTTPS proxy and signs the
local certificates. It is used unmodified. The exact version is in `out\BUILD-INFO.txt`. Caddy's
own dependencies, and their licenses, are listed in `go.sum` and can be read in the Go module
cache after a build (`go env GOMODCACHE`).

## Go

- Project: https://go.dev
- License: BSD 3-Clause (https://go.dev/LICENSE)

The Go runtime and standard library are compiled into QuickCert.exe.

## go-winres

- Project: https://github.com/tc-hib/go-winres
- License: MIT

Used only while building, to put the icon, version info and manifest into QuickCert.exe.

## Windows PowerShell and .NET Framework

QuickCertApp.exe, the window, runs on Windows PowerShell 5.1 and .NET Framework 4, which are part
of Windows. Nothing of them is included in QuickCert; `build.ps1` uses the C# compiler that comes
with .NET Framework to build QuickCertApp.exe.

## Chakra Petch

- Project: https://github.com/m4rc1e/Chakra-Petch
- Copyright 2018 The Chakra Petch Project Authors
- License: SIL Open Font License 1.1 (`assets/fonts/OFL.txt`)

The typeface of the "QuickCert" lettering in the logo. The logo files contain the letters as
outlines; the font file itself is in `assets/fonts` for making the logo again.
