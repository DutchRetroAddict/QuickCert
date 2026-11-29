// QuickCert v1.0 - trusted, local HTTPS names for the devices on your network.
// Copyright (c) 2026 DutchRetroAddict
//
// One program, two jobs:
//
//   QuickCert.exe                 starts the QuickCert window (QuickCert.ps1, embedded below,
//                                 run by QuickCertApp.exe so Windows shows it as QuickCert)
//   QuickCert.exe --uninstall     undoes everything QuickCert set up (the uninstaller runs it)
//   QuickCert.exe <caddy command> is Caddy itself (run, validate, version, ...), compiled from
//                                 Caddy's source into this program by build.ps1
//
// When the window starts, the program copies itself to C:\ProgramData\QuickCert\caddy.exe. The
// window and the "QuickCert Proxy" task use that copy as the proxy engine, so the proxy keeps
// running from a folder only SYSTEM and Administrators can change.

//go:build windows

package main

import (
	"bytes"
	"crypto/sha256"
	_ "embed"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"syscall"
	"time"
	"unsafe"

	caddycmd "github.com/caddyserver/caddy/v2/cmd"

	// the standard Caddy modules: reverse_proxy, tls internal, redir, logging, ...
	_ "github.com/caddyserver/caddy/v2/modules/standard"
)

//go:embed QuickCert.ps1
var appScript []byte

// the logo in the window's header and the window's icon (made in assets/, see assets/README.md)
//
//go:embed assets/header/quickcert-header.png
var headerLogo []byte

//go:embed assets/icon/quickcert.ico
var appIcon []byte

// the window host: runs QuickCert.ps1 in a process of its own, so Task Manager and the taskbar
// show "QuickCert" with its icon instead of Windows PowerShell (host/QuickCertApp.cs; build.ps1
// compiles it before this program)
//
//go:embed host/QuickCertApp.exe
var appHost []byte

const createNoWindow = 0x08000000

func main() {
	if len(os.Args) == 2 && os.Args[1] == "--uninstall" {
		// run by the uninstaller: Undo everything, then remove QuickCert's folders
		if err := uninstall(); err != nil {
			messageBox("QuickCert could not undo everything:\n\n" + err.Error())
			os.Exit(1)
		}
		return
	}
	if len(os.Args) > 1 {
		// any other argument: behave exactly like caddy.exe
		caddycmd.Main()
		return
	}
	if err := startWindow(); err != nil {
		messageBox("QuickCert could not start:\n\n" + err.Error())
		os.Exit(1)
	}
}

// the places QuickCert uses, and its own path
type setup struct {
	root, appDir, self, script string
}

// prepare puts the app script, its pictures and (for the window) the proxy engine in place.
func prepare(withEngine bool) (*setup, error) {
	programData := os.Getenv("ProgramData")
	if programData == "" {
		return nil, fmt.Errorf("the ProgramData folder is not set")
	}
	s := &setup{root: filepath.Join(programData, "QuickCert")}
	s.appDir = filepath.Join(s.root, "app")
	if err := os.MkdirAll(s.appDir, 0o755); err != nil {
		return nil, err
	}
	lockDown(s.root)

	self, err := os.Executable()
	if err != nil {
		return nil, err
	}
	s.self = self
	if withEngine {
		if err := installEngine(self, filepath.Join(s.root, "caddy.exe")); err != nil {
			return nil, fmt.Errorf("could not install the proxy engine: %w", err)
		}
	}

	s.script = filepath.Join(s.appDir, "QuickCert.ps1")
	if err := writeIfChanged(s.script, appScript); err != nil {
		return nil, fmt.Errorf("could not write the app script: %w", err)
	}
	for name, data := range map[string][]byte{"quickcert-header.png": headerLogo, "quickcert.ico": appIcon} {
		if err := writeIfChanged(filepath.Join(s.appDir, name), data); err != nil {
			return nil, fmt.Errorf("could not write %s: %w", name, err)
		}
	}
	return s, nil
}

// run starts the app script with its switches (-Uninstall, ...), in the window host, or in Windows
// PowerShell when the host can't start. wait = until it is done.
func (s *setup) run(wait bool, args ...string) error {
	// QUICKCERT_EXE tells the window where this program is, so a button pinned to the taskbar
	// starts QuickCert.exe
	env := append(os.Environ(), "QUICKCERT_EXE="+s.self)
	hostExe := filepath.Join(s.appDir, "QuickCertApp.exe")
	if err := installProgram(hostExe, appHost); err == nil {
		cmd := exec.Command(hostExe, args...)
		cmd.Env = env
		if err := cmd.Start(); err == nil {
			if wait {
				return cmd.Wait()
			}
			return nil
		}
	}

	// fallback: Windows PowerShell itself. CREATE_NO_WINDOW alone keeps the console away. No
	// HideWindow here: Windows applies a "start hidden" request to the first window the process
	// shows, and that is QuickCert's own.
	powershell := filepath.Join(os.Getenv("SystemRoot"), `System32\WindowsPowerShell\v1.0\powershell.exe`)
	cmd := exec.Command(powershell, append([]string{"-NoProfile", "-ExecutionPolicy", "Bypass", "-File", s.script}, args...)...)
	cmd.Env = env
	cmd.SysProcAttr = &syscall.SysProcAttr{CreationFlags: createNoWindow}
	if wait {
		return cmd.Run()
	}
	return cmd.Start()
}

// startWindow puts everything in place, then opens the window.
func startWindow() error {
	s, err := prepare(true)
	if err != nil {
		return err
	}
	return s.run(false)
}

// uninstall closes an open QuickCert window, runs Undo everything (no window), then removes
// C:\ProgramData\QuickCert and this user's logs in %LOCALAPPDATA%\QuickCert.
func uninstall() error {
	quiet(filepath.Join(os.Getenv("SystemRoot"), `System32\taskkill.exe`), "/F", "/IM", "QuickCertApp.exe")
	s, err := prepare(false)
	if err != nil {
		return err
	}
	if err := s.run(true, "-Uninstall"); err != nil {
		return err
	}
	for _, dir := range []string{s.root, filepath.Join(os.Getenv("LOCALAPPDATA"), "QuickCert")} {
		if dir == "QuickCert" {
			continue // LOCALAPPDATA not set
		}
		// a program that just ended can hold its file for a moment
		for i := 0; i < 10; i++ {
			if os.RemoveAll(dir) == nil {
				break
			}
			time.Sleep(300 * time.Millisecond)
		}
	}
	return nil
}

// quiet runs a helper program without a window and ignores how it ends
func quiet(exe string, args ...string) {
	cmd := exec.Command(exe, args...)
	cmd.SysProcAttr = &syscall.SysProcAttr{HideWindow: true, CreationFlags: createNoWindow}
	_ = cmd.Run()
}

// lockDown gives only SYSTEM and Administrators access to the data folder: it holds the
// certificate authority's private key and the engine that runs as SYSTEM.
func lockDown(dir string) {
	cmd := exec.Command(filepath.Join(os.Getenv("SystemRoot"), `System32\icacls.exe`), dir,
		"/inheritance:r", "/grant:r", "*S-1-5-18:(OI)(CI)F", "*S-1-5-32-544:(OI)(CI)F", "/Q")
	cmd.SysProcAttr = &syscall.SysProcAttr{HideWindow: true, CreationFlags: createNoWindow}
	_ = cmd.Run()
}

// installEngine copies this program to dst when dst differs. A running engine can't be
// overwritten, but it can be renamed: the old one becomes caddy.exe.old and keeps running until
// the proxy restarts (Apply does that); it is removed on a later start.
func installEngine(self, dst string) error {
	old := dst + ".old"
	_ = os.Remove(old)
	same, err := sameFile(self, dst)
	if err == nil && same {
		return nil
	}
	if _, err := os.Stat(dst); err == nil {
		if err := os.Rename(dst, old); err != nil {
			return err
		}
	}
	return copyFile(self, dst)
}

func sameFile(a, b string) (bool, error) {
	ha, err := hashFile(a)
	if err != nil {
		return false, err
	}
	hb, err := hashFile(b)
	if err != nil {
		return false, err
	}
	return bytes.Equal(ha, hb), nil
}

func hashFile(path string) ([]byte, error) {
	f, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	h := sha256.New()
	if _, err := io.Copy(h, f); err != nil {
		return nil, err
	}
	return h.Sum(nil), nil
}

func copyFile(src, dst string) error {
	in, err := os.Open(src)
	if err != nil {
		return err
	}
	defer in.Close()
	tmp := dst + ".tmp"
	out, err := os.Create(tmp)
	if err != nil {
		return err
	}
	if _, err := io.Copy(out, in); err != nil {
		out.Close()
		os.Remove(tmp)
		return err
	}
	if err := out.Close(); err != nil {
		os.Remove(tmp)
		return err
	}
	return os.Rename(tmp, dst)
}

// installProgram writes an embedded program to path when it differs. A program that is running
// can't be overwritten but can be renamed, so the running one becomes .old (removed on a later start).
func installProgram(path string, data []byte) error {
	old := path + ".old"
	_ = os.Remove(old)
	if cur, err := os.ReadFile(path); err == nil && bytes.Equal(cur, data) {
		return nil
	}
	if _, err := os.Stat(path); err == nil {
		if err := os.Rename(path, old); err != nil {
			return err
		}
	}
	return os.WriteFile(path, data, 0o755)
}

func writeIfChanged(path string, data []byte) error {
	if cur, err := os.ReadFile(path); err == nil && bytes.Equal(cur, data) {
		return nil
	}
	return os.WriteFile(path, data, 0o644)
}

func messageBox(text string) {
	user32 := syscall.NewLazyDLL("user32.dll")
	proc := user32.NewProc("MessageBoxW")
	t, _ := syscall.UTF16PtrFromString(text)
	c, _ := syscall.UTF16PtrFromString("QuickCert")
	const mbIconError = 0x10
	proc.Call(0, uintptr(unsafe.Pointer(t)), uintptr(unsafe.Pointer(c)), mbIconError)
}
