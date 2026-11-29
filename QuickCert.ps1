<#
    QuickCert v1.0 - trusted, local HTTPS names for devices on your network.
    Copyright (c) 2026 DutchRetroAddict

    Gives a device like https://192.168.1.100:8443 a friendly name such as
    https://mydevice.home.arpa with a certificate your PC trusts, so the browser
    stops showing security warnings. Everything happens on this PC:

      * a hosts-file entry points the name at this PC (127.0.0.1)
      * Caddy (a small web server) runs here as a reverse proxy
      * Caddy's own local certificate authority signs the certificate
      * that authority is added to Windows' trusted root store

    Windows 10/11, Windows PowerShell 5.1. This script is embedded in QuickCert.exe (see main.go
    and build.ps1), which also carries Caddy, built from source, as the proxy engine.
    -Preview opens the window without administrator rights and changes nothing.
    -Uninstall undoes everything without a window (QuickCert.exe --uninstall, run by the uninstaller).
#>
param([switch]$Preview, [switch]$Uninstall)

$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'

# ------------------------------------------------------------------ crash log
# QuickCert runs without a console window, so an error that stops it would vanish without a trace.
# Instead it writes a crash log to %LOCALAPPDATA%\QuickCert\crash-logs (the newest 20 are kept)
# and says so, with a button that opens the log.
$CrashDir = Join-Path $env:LOCALAPPDATA 'QuickCert\crash-logs'

# every start writes its steps to %LOCALAPPDATA%\QuickCert\startup.log: if QuickCert ever hangs
# before its window shows, the last line says where
$TraceFile = Join-Path $env:LOCALAPPDATA 'QuickCert\startup.log'
$script:TraceClock = [Diagnostics.Stopwatch]::StartNew()
function Trace-Step([string]$Step) {
    if ($script:Shown) { return }
    try {
        $line = '{0,7:N0} ms  {1}' -f $script:TraceClock.ElapsedMilliseconds, $Step
        [IO.File]::AppendAllText($TraceFile, $line + "`r`n")
    } catch { }
}
try {
    New-Item -ItemType Directory -Force -Path (Split-Path $TraceFile) | Out-Null
    [IO.File]::WriteAllText($TraceFile, "QuickCert v1.0 startup, $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $(if ($Preview) { 'preview' } else { 'administrator' })`r`n")
} catch { }

function Write-CrashLog($Problem, [string]$Where) {
    try {
        $ex = if ($Problem -is [System.Management.Automation.ErrorRecord]) { $Problem.Exception } else { $Problem }
        # an error from a window event arrives wrapped; the PowerShell error inside has the line
        $record = if ($Problem -is [System.Management.Automation.ErrorRecord]) { $Problem } else { $null }
        $e = $ex
        while ($e -and -not $record) {
            if ($e -is [System.Management.Automation.IContainsErrorRecord]) { $record = $e.ErrorRecord }
            $e = $e.InnerException
        }
        $L = New-Object System.Collections.Generic.List[string]
        $L.Add("QuickCert v1.0 crash log, $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
        $L.Add('')
        $L.Add("Where:    $Where")
        $L.Add("Windows:  $([Environment]::OSVersion.VersionString), $(if ([Environment]::Is64BitOperatingSystem) { '64-bit' } else { '32-bit' })")
        $L.Add("Shell:    Windows PowerShell $($PSVersionTable.PSVersion), .NET runtime $([Environment]::Version)")
        $L.Add("Mode:     $(if ($Preview) { 'preview (no administrator rights)' } else { 'administrator' })")
        $L.Add("Script:   $PSCommandPath")
        $L.Add('')
        $L.Add('Error')
        $e = $ex; $n = 0
        while ($e -and $n -lt 6) { $L.Add("  $($e.GetType().FullName): $($e.Message)"); $e = $e.InnerException; $n++ }
        if ($record) {
            if ($record.InvocationInfo -and $record.InvocationInfo.ScriptLineNumber) {
                $L.Add("  at line $($record.InvocationInfo.ScriptLineNumber): $($record.InvocationInfo.Line.Trim())")
            }
            if ($record.ScriptStackTrace) {
                $L.Add(''); $L.Add('PowerShell stack')
                foreach ($s in ($record.ScriptStackTrace -split "`r?`n")) { $L.Add("  $s") }
            }
        }
        if ($ex -and $ex.StackTrace) {
            $L.Add(''); $L.Add('.NET stack')
            foreach ($s in ($ex.StackTrace -split "`r?`n")) { $L.Add("  $($s.Trim())") }
        }
        try {
            if ($txtLog -and -not $txtLog.IsDisposed) {
                $L.Add(''); $L.Add('Activity (the last 40 lines)')
                foreach ($s in @($txtLog.Lines | Where-Object { $_ } | Select-Object -Last 40)) { $L.Add("  $s") }
            }
        } catch { }
        New-Item -ItemType Directory -Force -Path $CrashDir | Out-Null
        $file = Join-Path $CrashDir ('crash-{0:yyyyMMdd-HHmmss-fff}.log' -f (Get-Date))
        [IO.File]::WriteAllLines($file, [string[]]$L, (New-Object Text.UTF8Encoding $false))
        Get-ChildItem $CrashDir -Filter 'crash-*.log' | Sort-Object Name -Descending | Select-Object -Skip 20 |
            Remove-Item -Force -ErrorAction SilentlyContinue
        return $file
    } catch { return $null }
}

function Show-Crash([string]$Message, [string]$File, [bool]$Fatal) {
    $title = if ($Fatal) { 'QuickCert could not continue' } else { 'Something went wrong' }
    $text = $Message
    if ($File) { $text += "`r`n`r`nA crash log was saved:`r`n$File" }
    try {
        if ('QuickCertUI.RcDialog' -as [type]) {
            $owner = if (-not $Fatal -and $form -and $form.Visible) { $form } else { $null }
            $buttons = if ($File) { [string[]]@('Open crash log', 'Close') } else { [string[]]@('Close') }
            $answer = [QuickCertUI.RcDialog]::Ask($owner, $title, $text, $buttons, -1, -1)
            if ($File -and $answer -eq 0) { Start-Process notepad.exe -ArgumentList "`"$File`"" }
        } else {
            Add-Type -AssemblyName System.Windows.Forms
            $buttons = if ($File) { 'YesNo' } else { 'OK' }
            if ($File) { $text += "`r`n`r`nOpen the crash log?" }
            $answer = [System.Windows.Forms.MessageBox]::Show($text, "QuickCert - $title", $buttons, 'Error')
            if ($answer -eq 'Yes') { Start-Process notepad.exe -ArgumentList "`"$File`"" }
        }
    } catch { }
}

# an error that stops the script (while starting up, or after the window has closed)
trap {
    $file = Write-CrashLog $_ 'starting up'
    Show-Crash $_.Exception.Message $file $true
    exit 1
}

# ------------------------------------------------------------------ elevation
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $Preview -and -not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    try {
        Start-Process powershell.exe -Verb RunAs -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$PSCommandPath`"")
    } catch {
        Add-Type -AssemblyName System.Windows.Forms
        [void][System.Windows.Forms.MessageBox]::Show(
            'QuickCert needs administrator rights to edit the hosts file and trust its certificate.', 'QuickCert')
    }
    exit
}

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Trace-Step 'compiling the window controls'
Add-Type -ReferencedAssemblies System, System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace QuickCertUI
{
    // The house style: navy and red, as in the installer kit's look (colours as #rrggbb).
    public static class Pal
    {
        public static Color Hex(string h) { return ColorTranslator.FromHtml(h); }
        public static readonly Color Page      = Hex("#0b1220");   // window
        public static readonly Color Band      = Hex("#0e172a");   // header, panels
        public static readonly Color Deep      = Hex("#070c16");   // fields, log, status bar, title bar
        public static readonly Color Edge      = Hex("#1e2a44");   // panel border
        public static readonly Color Line      = Hex("#18233a");   // row lines, status bar lines
        public static readonly Color Btn       = Hex("#131d31");
        public static readonly Color BtnHot    = Hex("#1a2740");
        public static readonly Color Border    = Hex("#24324f");
        public static readonly Color BorderHot = Hex("#34466b");
        public static readonly Color RowHot    = Hex("#111b2e");
        public static readonly Color RowSel    = Hex("#15213a");
        public static readonly Color Text      = Hex("#e2e8f0");
        public static readonly Color Light     = Hex("#cbd5e1");
        public static readonly Color Soft      = Hex("#94a3b8");
        public static readonly Color Dim       = Hex("#64748b");
        public static readonly Color Red       = Hex("#ff4a3d");
        public static readonly Color RedHot    = Hex("#ff6b5f");
        public static readonly Color RedDown   = Hex("#e03a2e");
        public static readonly Color RedOff    = Hex("#8a3530");
        public static readonly Color RedOffTxt = Hex("#e7b4ae");
        public static readonly Color RedLight  = Hex("#ff8a80");
        public static readonly Color Green     = Hex("#22c55e");
        public static readonly Color Amber     = Hex("#f59e0b");
        public static readonly Color GreenBg   = Hex("#10261b");
        public static readonly Color GreenTxt  = Hex("#86efac");
        public static readonly Color AmberBg   = Hex("#2a2110");
        public static readonly Color AmberTxt  = Hex("#fcd34d");
        public static readonly Color GreyBg    = Hex("#1a2234");

        // a rounded rectangle; corners can be left square for joined buttons
        public static GraphicsPath Round(RectangleF r, float rad, bool left, bool right)
        {
            GraphicsPath p = new GraphicsPath();
            float d = rad * 2;
            if (d < 2) { p.AddRectangle(r); return p; }
            if (left) p.AddArc(r.X, r.Y, d, d, 180, 90); else p.AddLine(r.X, r.Y, r.X, r.Y);
            if (right) { p.AddArc(r.Right - d, r.Y, d, d, 270, 90); p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90); }
            else { p.AddLine(r.Right, r.Y, r.Right, r.Bottom); }
            if (left) p.AddArc(r.X, r.Bottom - d, d, d, 90, 90); else p.AddLine(r.X, r.Bottom, r.X, r.Bottom);
            p.CloseFigure();
            return p;
        }
        public static GraphicsPath Round(RectangleF r, float rad) { return Round(r, rad, true, true); }

        // icons from the Windows icon font (Segoe MDL2 Assets, on every Windows 10 and 11)
        static readonly Dictionary<float, Font> icons = new Dictionary<float, Font>();
        static int hasIcons = -1;
        public static Font Icons(float size)
        {
            Font f;
            if (!icons.TryGetValue(size, out f))
            {
                f = new Font("Segoe MDL2 Assets", size);
                if (f.Name != "Segoe MDL2 Assets") { f.Dispose(); f = new Font("Segoe Fluent Icons", size); }
                icons[size] = f;
            }
            return f;
        }
        public static bool HasIcons
        {
            get { if (hasIcons < 0) hasIcons = Icons(10f).Name.StartsWith("Segoe") ? 1 : 0; return hasIcons == 1; }
        }
    }

    public static class Native
    {
        [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, string l);
        [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int value, int size);
        [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)] static extern int SetWindowTheme(IntPtr h, string app, string idList);

        // dark title bar (Windows 10 1809+), in the status-bar navy on Windows 11
        public static void DarkTitle(IntPtr h)
        {
            try
            {
                int on = 1;
                if (DwmSetWindowAttribute(h, 20, ref on, 4) != 0) DwmSetWindowAttribute(h, 19, ref on, 4);
                int c = Pal.Deep.R | (Pal.Deep.G << 8) | (Pal.Deep.B << 16);
                DwmSetWindowAttribute(h, 35, ref c, 4);
            }
            catch { }
        }
        public static void DarkScroll(IntPtr h) { try { SetWindowTheme(h, "DarkMode_Explorer", null); } catch { } }
        [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int cmd);
        [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
        // show the window for sure: a launcher's "start hidden" request applies to the first window
        // a process shows, so it can swallow the main window; a second ShowWindow always counts
        public static void Reveal(IntPtr h) { try { ShowWindow(h, 5 /* SW_SHOW */); SetForegroundWindow(h); } catch { } }
        // grey hint text inside an empty text box
        public static void Cue(IntPtr h, string text) { try { SendMessage(h, 0x1501, (IntPtr)1, text); } catch { } }
    }

    // The taskbar: QuickCert's own button (not grouped with PowerShell), named QuickCert, with its
    // icon; pinned, it starts QuickCert.exe. Windows reads this from properties on the window.
    public static class Taskbar
    {
        [StructLayout(LayoutKind.Sequential, Pack = 4)]
        struct PropertyKey { public Guid FormatId; public int PropertyId; public PropertyKey(Guid g, int id) { FormatId = g; PropertyId = id; } }

        [StructLayout(LayoutKind.Explicit, Size = 24)]
        struct PropVariant { [FieldOffset(0)] public ushort Type; [FieldOffset(8)] public IntPtr Value; }

        [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IPropertyStore
        {
            [PreserveSig] int GetCount(out uint count);
            [PreserveSig] int GetAt(uint index, out PropertyKey key);
            [PreserveSig] int GetValue(ref PropertyKey key, out PropVariant value);
            [PreserveSig] int SetValue(ref PropertyKey key, ref PropVariant value);
            [PreserveSig] int Commit();
        }

        [DllImport("shell32.dll")]
        static extern int SHGetPropertyStoreForWindow(IntPtr hwnd, ref Guid iid, [MarshalAs(UnmanagedType.Interface)] out IPropertyStore store);

        static readonly Guid AppUserModel = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3");

        static void Set(IPropertyStore store, int id, string text)
        {
            PropertyKey key = new PropertyKey(AppUserModel, id);
            PropVariant v = new PropVariant();
            v.Type = 31;   // VT_LPWSTR
            v.Value = Marshal.StringToCoTaskMemUni(text);
            try { store.SetValue(ref key, ref v); }
            finally { Marshal.FreeCoTaskMem(v.Value); }
        }

        public static void Identify(IntPtr window, string appId, string exe)
        {
            try
            {
                Guid iid = typeof(IPropertyStore).GUID;
                IPropertyStore store;
                if (SHGetPropertyStoreForWindow(window, ref iid, out store) != 0 || store == null) return;
                if (!string.IsNullOrEmpty(exe))
                {
                    Set(store, 2, "\"" + exe + "\"");   // RelaunchCommand
                    Set(store, 3, exe + ",0");           // RelaunchIconResource
                    Set(store, 4, "QuickCert");           // RelaunchDisplayNameResource
                }
                Set(store, 5, appId);                     // ID
                store.Commit();
                Marshal.ReleaseComObject(store);
            }
            catch { }
        }
    }

    public class RcControl : Control
    {
        public RcControl()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.UserPaint | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true);
            BackColor = Pal.Page;
            ForeColor = Pal.Text;
        }
        protected override void OnTextChanged(EventArgs e) { Invalidate(); base.OnTextChanged(e); }
    }

    // A button. Primary = red, Ghost = no fill until hovered, Danger = red text.
    // Glyph = an icon from the Windows icon font, drawn before the text.
    // RoundLeft/RoundRight = false for the inner corners of a joined pair.
    public class RcButton : RcControl
    {
        public bool Primary, Danger, Ghost;
        public bool RoundLeft = true, RoundRight = true;
        public string Glyph;
        public int Align;   // -1 left, 0 centre, 1 right
        bool hot, down;
        public RcButton() { SetStyle(ControlStyles.Selectable, false); Cursor = Cursors.Hand; }
        protected override void OnMouseEnter(EventArgs e) { hot = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hot = false; down = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseDown(MouseEventArgs e) { down = true; Invalidate(); base.OnMouseDown(e); }
        protected override void OnMouseUp(MouseEventArgs e) { down = false; Invalidate(); base.OnMouseUp(e); }
        protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.Clear(BackColor);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            Color fill, edge, txt;
            if (Primary)
            {
                if (!Enabled) { fill = Pal.RedOff; txt = Pal.RedOffTxt; }
                else if (down) { fill = Pal.RedDown; txt = Color.White; }
                else if (hot) { fill = Pal.RedHot; txt = Color.White; }
                else { fill = Pal.Red; txt = Color.White; }
                edge = fill;
            }
            else if (Ghost)
            {
                fill = (hot && Enabled) ? Pal.Btn : BackColor; edge = fill;
                txt = !Enabled ? Pal.Dim : Danger ? Pal.RedLight : hot ? Color.White : Pal.Soft;
            }
            else
            {
                if (!Enabled) { fill = Pal.Btn; edge = Pal.Border; txt = Pal.Dim; }
                else if (down) { fill = Pal.Page; edge = Pal.BorderHot; txt = Color.White; }
                else if (hot) { fill = Pal.BtnHot; edge = Pal.BorderHot; txt = Danger ? Pal.RedHot : Color.White; }
                else { fill = Pal.Btn; edge = Pal.Border; txt = Danger ? Pal.RedLight : Pal.Text; }
            }
            float rad = Math.Max(3f, Height * 6f / 32f);
            RectangleF r = new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f);
            using (GraphicsPath p = Pal.Round(r, rad, RoundLeft, RoundRight))
            using (SolidBrush b = new SolidBrush(fill))
            using (Pen pen = new Pen(edge))
            {
                g.FillPath(b, p);
                g.DrawPath(pen, p);
            }

            // icon + text, measured together so the pair is centred (or aligned)
            TextFormatFlags tf = TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix | TextFormatFlags.NoPadding | TextFormatFlags.VerticalCenter;
            bool icon = !string.IsNullOrEmpty(Glyph) && Pal.HasIcons;
            Font ifont = icon ? Pal.Icons(Font.SizeInPoints * 1.05f) : null;
            Size gs = icon ? TextRenderer.MeasureText(g, Glyph, ifont, Size.Empty, tf) : Size.Empty;
            Size ts = string.IsNullOrEmpty(Text) ? Size.Empty : TextRenderer.MeasureText(g, Text, Font, Size.Empty, tf);
            int gap = (icon && ts.Width > 0) ? Font.Height * 2 / 5 : 0;
            int total = gs.Width + gap + ts.Width;
            int pad = Font.Height / 2;
            int x = Align < 0 ? pad : Align > 0 ? Width - pad - total : (Width - total) / 2;
            if (icon)
            {
                TextRenderer.DrawText(g, Glyph, ifont, new Rectangle(x, 0, gs.Width, Height + 1), txt, tf);
                x += gs.Width + gap;
            }
            if (ts.Width > 0)
                TextRenderer.DrawText(g, Text, Font, new Rectangle(x, 0, Math.Min(ts.Width, Width - x), Height), txt, tf | TextFormatFlags.EndEllipsis);
        }
    }

    public class RcCheck : RcControl
    {
        bool isChecked, hot;
        public event EventHandler CheckedChanged;
        public bool Checked
        {
            get { return isChecked; }
            set { if (isChecked != value) { isChecked = value; Invalidate(); if (CheckedChanged != null) CheckedChanged(this, EventArgs.Empty); } }
        }
        public RcCheck() { Cursor = Cursors.Hand; ForeColor = Pal.Light; }
        protected override void OnMouseEnter(EventArgs e) { hot = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hot = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnClick(EventArgs e) { Checked = !Checked; base.OnClick(e); }
        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.Clear(BackColor);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            int s = Font.Height - 2;
            Rectangle box = new Rectangle(0, (Height - s) / 2, s, s);
            using (GraphicsPath p = Pal.Round(box, 3))
            {
                Color fill = isChecked ? Pal.Red : Pal.Deep;
                Color edge = isChecked ? Pal.Red : (hot ? Pal.BorderHot : Pal.Border);
                using (SolidBrush b = new SolidBrush(fill)) g.FillPath(b, p);
                using (Pen pen = new Pen(edge)) g.DrawPath(pen, p);
            }
            if (isChecked)
            {
                using (Pen pen = new Pen(Color.White, Math.Max(2f, s / 8f)))
                {
                    pen.StartCap = LineCap.Round; pen.EndCap = LineCap.Round; pen.LineJoin = LineJoin.Round;
                    g.DrawLines(pen, new PointF[] {
                        new PointF(box.X + s * 0.24f, box.Y + s * 0.52f),
                        new PointF(box.X + s * 0.43f, box.Y + s * 0.71f),
                        new PointF(box.X + s * 0.78f, box.Y + s * 0.30f) });
                }
            }
            Rectangle tr = new Rectangle(s + s / 2, 0, Width - s - s / 2, Height);
            TextRenderer.DrawText(g, Text, Font, tr, ForeColor,
                TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix | TextFormatFlags.EndEllipsis);
        }
    }

    // a text field: dark fill, rounded border, red border while typing or when Error is set,
    // and an optional grey hint (Cue) while it is empty
    public class RcField : Panel
    {
        public readonly TextBox Box = new TextBox();
        bool focused, error;
        string cue;
        public RcField()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
            BackColor = Pal.Band;
            Box.BorderStyle = BorderStyle.None;
            Box.AutoSize = false;           // the field decides the height, from the font
            Box.BackColor = Pal.Deep;
            Box.ForeColor = Pal.Text;
            Controls.Add(Box);
            Box.Enter += delegate { focused = true; Invalidate(); };
            Box.Leave += delegate { focused = false; Invalidate(); };
            Box.HandleCreated += delegate { if (cue != null) Native.Cue(Box.Handle, cue); };
            Cursor = Cursors.IBeam;
        }
        public string Cue { get { return cue; } set { cue = value; if (Box.IsHandleCreated) Native.Cue(Box.Handle, value); } }
        public bool Error { get { return error; } set { if (error != value) { error = value; Invalidate(); } } }
        public override string Text { get { return Box.Text; } set { Box.Text = value; } }
        protected override void OnClick(EventArgs e) { Box.Focus(); base.OnClick(e); }
        protected override void OnFontChanged(EventArgs e) { Box.Font = Font; base.OnFontChanged(e); PerformLayout(); }
        protected override void OnParentFontChanged(EventArgs e) { base.OnParentFontChanged(e); Box.Font = Font; PerformLayout(); }
        protected override void OnLayout(LayoutEventArgs e)
        {
            base.OnLayout(e);
            // the full height of a line of text (ascenders and descenders), centred in the field
            int h = Math.Min(Height - 4, TextRenderer.MeasureText("Agjy", Box.Font).Height + 2);
            int pad = Math.Max(8, Height / 3);
            Box.SetBounds(pad, Math.Max(2, (Height - h) / 2), Math.Max(10, Width - 2 * pad), h);
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.Clear(BackColor);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            float rad = Math.Max(3f, Height * 6f / 32f);
            using (GraphicsPath p = Pal.Round(new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f), rad))
            using (SolidBrush b = new SolidBrush(Pal.Deep))
            using (Pen pen = new Pen(error ? Pal.RedLight : focused ? Pal.Red : Pal.Border))
            {
                g.FillPath(b, p);
                g.DrawPath(pen, p);
            }
        }
    }

    // a rounded panel (the site list, the editor, the log)
    public class RcPanel : Panel
    {
        public Color Fill = Pal.Band, EdgeColor = Pal.Edge;
        public RcPanel()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
            BackColor = Pal.Page;
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.Clear(BackColor);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            float rad = Font.Height * 0.45f;
            using (GraphicsPath p = Pal.Round(new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f), rad))
            using (SolidBrush b = new SolidBrush(Fill))
            using (Pen pen = new Pen(EdgeColor))
            {
                g.FillPath(b, p);
                g.DrawPath(pen, p);
            }
        }
    }

    // the header: a navy band with the red accent line under it, 2 px at 100 %
    public class RcBand : Panel
    {
        public bool Accent = true;
        public RcBand()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
            BackColor = Pal.Band;
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            if (!Accent) return;
            int t = Math.Max(2, (int)Math.Round(2 * e.Graphics.DpiY / 96f));
            using (SolidBrush b = new SolidBrush(Pal.Red)) e.Graphics.FillRectangle(b, 0, Height - t, Width, t);
        }
    }

    // a thin vertical divider line
    public class RcDivider : RcControl
    {
        public RcDivider() { BackColor = Pal.Band; }
        protected override void OnPaint(PaintEventArgs e)
        {
            e.Graphics.Clear(BackColor);
            using (SolidBrush b = new SolidBrush(Pal.Border)) e.Graphics.FillRectangle(b, Width / 2, 0, 1, Height);
        }
    }

    // the overall status in the header: a rounded pill with a dot; it grows to fit its text,
    // keeping its right edge at RightEdge
    public class RcPill : RcControl
    {
        Color dot = Pal.Dim, fill = Pal.GreyBg, txt = Pal.Soft;
        public int RightEdge;
        public RcPill() { BackColor = Pal.Band; }
        public void SetState(string text, Color dotColor, Color fillColor, Color textColor)
        {
            dot = dotColor; fill = fillColor; txt = textColor; Text = text;
            Size ts = TextRenderer.MeasureText(text, Font, Size.Empty, TextFormatFlags.NoPadding | TextFormatFlags.SingleLine);
            int w = ts.Width + Font.Height * 2 + Font.Height / 2;
            Width = w;
            if (RightEdge > 0) Left = RightEdge - w;
            Invalidate();
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.Clear(BackColor);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            using (GraphicsPath p = Pal.Round(new RectangleF(0, 0, Width - 1, Height - 1), (Height - 1) / 2f))
            using (SolidBrush b = new SolidBrush(fill)) g.FillPath(b, p);
            int d = Math.Max(7, Font.Height * 2 / 5);
            int x = Font.Height * 3 / 4;
            using (SolidBrush b = new SolidBrush(dot)) g.FillEllipse(b, x, (Height - d) / 2f, d, d);
            TextRenderer.DrawText(g, Text, Font, new Rectangle(x + d + Font.Height / 3, 0, Width, Height), txt,
                TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix | TextFormatFlags.NoPadding);
        }
    }

    // one site in the list
    public class RcSiteItem
    {
        public string Name, Sub;
        public Color Dot = Pal.Dim;
        public bool On;
    }

    // the site list: a status dot, the name, a status line under it and an on/off switch per site;
    // the selected site has a red edge. Scrolls with the mouse wheel when it is longer than the panel.
    public class RcSiteList : RcControl
    {
        public readonly List<RcSiteItem> Items = new List<RcSiteItem>();
        public int SelectedIndex = -1;
        public string EmptyTitle = "No sites yet", EmptyText = "";
        public event EventHandler SelectionChanged;
        public event Action<int> ToggleClicked;
        int hot = -1, top;
        Font bold, small;
        public RcSiteList() { BackColor = Pal.Band; }
        int RowH { get { return (int)(Font.Height * 2.75f); } }
        protected override void OnFontChanged(EventArgs e)
        {
            base.OnFontChanged(e);
            bold = new Font("Segoe UI Semibold", Font.SizeInPoints);
            small = new Font(Font.FontFamily, Font.SizeInPoints * 0.9f);
        }
        Rectangle SwitchRect(int row)
        {
            int w = (int)(Font.Height * 1.9f), h = (int)(Font.Height * 1.0f);
            int y = row * RowH - top + (RowH - h) / 2;
            return new Rectangle(Width - w - Font.Height, y, w, h);
        }
        int RowAt(int y) { int i = (y + top) / RowH; return (i >= 0 && i < Items.Count) ? i : -1; }
        public void RefreshItems()
        {
            int max = Math.Max(0, Items.Count * RowH - Height);
            if (top > max) top = max;
            if (SelectedIndex >= Items.Count) SelectedIndex = -1;
            Invalidate();
        }
        protected override void OnMouseMove(MouseEventArgs e)
        {
            int i = RowAt(e.Y);
            if (i != hot) { hot = i; Invalidate(); }
            base.OnMouseMove(e);
        }
        protected override void OnMouseLeave(EventArgs e) { hot = -1; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseDown(MouseEventArgs e)
        {
            base.OnMouseDown(e);
            if (!Enabled || e.Button != MouseButtons.Left) return;
            int i = RowAt(e.Y);
            if (i < 0) return;
            Rectangle sw = SwitchRect(i); sw.Inflate(Font.Height / 3, Font.Height / 3);
            if (sw.Contains(e.Location)) { if (ToggleClicked != null) ToggleClicked(i); return; }
            if (i != SelectedIndex)
            {
                SelectedIndex = i; Invalidate();
                if (SelectionChanged != null) SelectionChanged(this, EventArgs.Empty);
            }
        }
        protected override void OnMouseWheel(MouseEventArgs e)
        {
            int max = Math.Max(0, Items.Count * RowH - Height);
            top = Math.Max(0, Math.Min(max, top - Math.Sign(e.Delta) * RowH));
            Invalidate();
            base.OnMouseWheel(e);
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.Clear(BackColor);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            if (bold == null) OnFontChanged(EventArgs.Empty);
            int fh = Font.Height, rh = RowH;
            if (Items.Count == 0)
            {
                Rectangle r1 = new Rectangle(0, Height / 2 - fh * 2, Width, fh * 2);
                TextRenderer.DrawText(g, EmptyTitle, Font, r1, Pal.Soft, TextFormatFlags.HorizontalCenter | TextFormatFlags.Bottom | TextFormatFlags.NoPrefix);
                Rectangle r2 = new Rectangle(fh, Height / 2 + fh / 4, Width - fh * 2, fh * 3);
                TextRenderer.DrawText(g, EmptyText, small, r2, Pal.Dim, TextFormatFlags.HorizontalCenter | TextFormatFlags.WordBreak | TextFormatFlags.NoPrefix);
                return;
            }
            for (int i = 0; i < Items.Count; i++)
            {
                int y = i * rh - top;
                if (y + rh < 0 || y > Height) continue;
                RcSiteItem it = Items[i];
                bool sel = i == SelectedIndex;
                if (sel || i == hot)
                    using (SolidBrush b = new SolidBrush(sel ? Pal.RowSel : Pal.RowHot)) g.FillRectangle(b, 0, y, Width, rh);
                if (sel)
                    using (SolidBrush b = new SolidBrush(Pal.Red)) g.FillRectangle(b, 0, y, Math.Max(3, fh / 6), rh);
                using (Pen pen = new Pen(Pal.Line)) g.DrawLine(pen, 0, y + rh - 1, Width, y + rh - 1);

                // dot with a soft ring
                int d = Math.Max(8, fh * 2 / 5);
                float cx = fh * 0.9f, cy = y + rh / 2f;
                using (SolidBrush b = new SolidBrush(Color.FromArgb(55, it.Dot))) g.FillEllipse(b, cx - d * 0.9f, cy - d * 0.9f, d * 1.8f, d * 1.8f);
                using (SolidBrush b = new SolidBrush(it.Dot)) g.FillEllipse(b, cx - d / 2f, cy - d / 2f, d, d);

                Rectangle sw = SwitchRect(i);
                int tx = (int)(fh * 1.8f), tw = sw.Left - tx - fh / 2;
                TextFormatFlags tf = TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPadding;
                TextRenderer.DrawText(g, it.Name, bold, new Rectangle(tx, y + rh / 2 - fh, tw, fh), it.On ? Pal.Text : Pal.Soft, tf | TextFormatFlags.Bottom);
                TextRenderer.DrawText(g, it.Sub, small, new Rectangle(tx, y + rh / 2 + fh / 10, tw, fh), Pal.Dim, tf);

                // the switch
                using (GraphicsPath p = Pal.Round(sw, sw.Height / 2f))
                using (SolidBrush b = new SolidBrush(it.On ? Pal.Green : Pal.Border)) g.FillPath(b, p);
                int k = sw.Height - 6;
                int kx = it.On ? sw.Right - 3 - k : sw.Left + 3;
                using (SolidBrush b = new SolidBrush(Color.White)) g.FillEllipse(b, kx, sw.Top + 3, k, k);
            }
            // a thin scroll indicator when the list is longer than the panel
            int total = Items.Count * rh;
            if (total > Height)
            {
                int bh = Math.Max(fh, Height * Height / total), by = top * (Height - bh) / (total - Height);
                using (SolidBrush b = new SolidBrush(Pal.Border)) g.FillRectangle(b, Width - 4, by, 3, bh);
            }
        }
    }

    // the status bar: four lights (click one for its details) and what QuickCert is doing now;
    // a red line runs along the bottom while it works
    public class RcStatusBar : RcControl
    {
        class Seg { public string Key, Label; public Color Dot; public Rectangle Bounds; }
        readonly List<Seg> segs = new List<Seg>();
        readonly Timer timer = new Timer();
        string activity = "Ready";
        bool busy;
        int hot = -1, phase;
        public event Action<string, Rectangle> SegmentClicked;
        public RcStatusBar()
        {
            BackColor = Pal.Deep;
            timer.Interval = 30;
            timer.Tick += delegate { phase = (phase + 2) % 140; Invalidate(); };
        }
        public string Activity { get { return activity; } set { activity = value ?? ""; Invalidate(); } }
        public bool Busy
        {
            get { return busy; }
            set { busy = value; if (busy) timer.Start(); else timer.Stop(); Invalidate(); }
        }
        public void SetSegment(string key, string label, Color dot)
        {
            Seg s = segs.Find(delegate(Seg x) { return x.Key == key; });
            if (s == null) { s = new Seg(); s.Key = key; segs.Add(s); }
            s.Label = label; s.Dot = dot;
            Invalidate();
        }
        protected override void OnMouseMove(MouseEventArgs e)
        {
            int i = segs.FindIndex(delegate(Seg s) { return s.Bounds.Contains(e.Location); });
            if (i != hot) { hot = i; Cursor = i >= 0 ? Cursors.Hand : Cursors.Default; Invalidate(); }
            base.OnMouseMove(e);
        }
        protected override void OnMouseLeave(EventArgs e) { hot = -1; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseClick(MouseEventArgs e)
        {
            base.OnMouseClick(e);
            Seg s = segs.Find(delegate(Seg x) { return x.Bounds.Contains(e.Location); });
            if (s != null && SegmentClicked != null) SegmentClicked(s.Key, s.Bounds);
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.Clear(BackColor);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            using (Pen pen = new Pen(Pal.Line)) g.DrawLine(pen, 0, 0, Width, 0);
            int fh = Font.Height, x = 0, d = Math.Max(7, fh * 2 / 5), pad = fh * 2 / 3;
            TextFormatFlags tf = TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix | TextFormatFlags.NoPadding | TextFormatFlags.VerticalCenter;
            for (int i = 0; i < segs.Count; i++)
            {
                Seg s = segs[i];
                int tw = TextRenderer.MeasureText(g, s.Label, Font, Size.Empty, tf).Width;
                int w = pad + d + fh / 3 + tw + pad;
                s.Bounds = new Rectangle(x, 1, w, Height - 1);
                if (i == hot) using (SolidBrush b = new SolidBrush(Pal.RowHot)) g.FillRectangle(b, s.Bounds);
                using (SolidBrush b = new SolidBrush(s.Dot)) g.FillEllipse(b, x + pad, (Height - d) / 2f, d, d);
                TextRenderer.DrawText(g, s.Label, Font, new Rectangle(x + pad + d + fh / 3, 0, tw + 2, Height), i == hot ? Color.White : Pal.Soft, tf);
                x += w;
                using (Pen pen = new Pen(Pal.Line)) g.DrawLine(pen, x, 1, x, Height);
            }
            Rectangle ar = new Rectangle(x + pad, 0, Width - x - pad * 2, Height);
            TextRenderer.DrawText(g, activity, Font, ar, busy ? Pal.Text : Pal.Dim, tf | TextFormatFlags.Right | TextFormatFlags.EndEllipsis);
            if (busy)
            {
                float w = Width * 0.3f, bx = (phase / 100f) * Width * 1.3f - w;
                using (SolidBrush b = new SolidBrush(Pal.Red)) g.FillRectangle(b, bx, Height - 2, w, 2);
            }
        }
    }

    // dark tooltips: hover text for icon buttons, and ShowAt for the status bar details
    public class RcToolTip : ToolTip
    {
        string current;
        Font font = new Font("Segoe UI", 9f);
        public RcToolTip()
        {
            OwnerDraw = true; InitialDelay = 400; ReshowDelay = 100;
            Popup += delegate(object s, PopupEventArgs e)
            {
                string t = current ?? GetToolTip(e.AssociatedControl) ?? "";
                Size sz = TextRenderer.MeasureText(t, font, new Size(420, 0), TextFormatFlags.WordBreak);
                e.ToolTipSize = new Size(sz.Width + font.Height, sz.Height + font.Height / 2 + 2);
            };
            Draw += delegate(object s, DrawToolTipEventArgs e)
            {
                using (SolidBrush b = new SolidBrush(Pal.Btn)) e.Graphics.FillRectangle(b, e.Bounds);
                using (Pen p = new Pen(Pal.BorderHot)) e.Graphics.DrawRectangle(p, 0, 0, e.Bounds.Width - 1, e.Bounds.Height - 1);
                Rectangle r = new Rectangle(font.Height / 2, font.Height / 4 + 1, e.Bounds.Width - font.Height, e.Bounds.Height);
                TextRenderer.DrawText(e.Graphics, e.ToolTipText, font, r, Pal.Text, TextFormatFlags.WordBreak | TextFormatFlags.NoPrefix);
                current = null;
            };
        }
        public void ShowAt(string text, IWin32Window window, Point p, int ms) { current = text; Show(text, window, p, ms); }
    }

    // dark menus (the Settings menu, the list of found devices); items tagged "danger" are red
    public class RcMenuColors : ProfessionalColorTable
    {
        public override Color ToolStripDropDownBackground { get { return Pal.Btn; } }
        public override Color ImageMarginGradientBegin { get { return Pal.Btn; } }
        public override Color ImageMarginGradientMiddle { get { return Pal.Btn; } }
        public override Color ImageMarginGradientEnd { get { return Pal.Btn; } }
        public override Color MenuBorder { get { return Pal.BorderHot; } }
        public override Color MenuItemBorder { get { return Pal.BtnHot; } }
        public override Color MenuItemSelected { get { return Pal.BtnHot; } }
        public override Color MenuItemSelectedGradientBegin { get { return Pal.BtnHot; } }
        public override Color MenuItemSelectedGradientEnd { get { return Pal.BtnHot; } }
        public override Color SeparatorDark { get { return Pal.Border; } }
        public override Color SeparatorLight { get { return Pal.Btn; } }
        public override Color CheckBackground { get { return Pal.Red; } }
        public override Color CheckSelectedBackground { get { return Pal.RedHot; } }
        public override Color CheckPressedBackground { get { return Pal.RedDown; } }
    }
    public class RcMenuRenderer : ToolStripProfessionalRenderer
    {
        public RcMenuRenderer() : base(new RcMenuColors()) { RoundedEdges = false; }
        protected override void OnRenderItemText(ToolStripItemTextRenderEventArgs e)
        {
            e.TextColor = !e.Item.Enabled ? Pal.Dim : ("danger".Equals(e.Item.Tag) ? Pal.RedLight : Pal.Text);
            base.OnRenderItemText(e);
        }
        protected override void OnRenderItemCheck(ToolStripItemImageRenderEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            Rectangle r = e.ImageRectangle; r.Inflate(-1, -1);
            using (GraphicsPath p = Pal.Round(r, 3)) using (SolidBrush b = new SolidBrush(Pal.Red)) g.FillPath(b, p);
            using (Pen pen = new Pen(Color.White, Math.Max(2f, r.Width / 8f)))
            {
                pen.StartCap = LineCap.Round; pen.EndCap = LineCap.Round;
                g.DrawLines(pen, new PointF[] {
                    new PointF(r.X + r.Width * 0.24f, r.Y + r.Height * 0.52f),
                    new PointF(r.X + r.Width * 0.43f, r.Y + r.Height * 0.71f),
                    new PointF(r.X + r.Width * 0.78f, r.Y + r.Height * 0.30f) });
            }
        }
    }

    // the house dialog: navy, a red line on top, text and buttons. Ask returns the index of the
    // button pressed (Escape = the last button). With a logo it becomes the centred About box.
    public class RcDialog : Form
    {
        int result;
        public RcDialog()
        {
            FormBorderStyle = FormBorderStyle.None; StartPosition = FormStartPosition.CenterParent;
            ShowInTaskbar = false; KeyPreview = true; BackColor = Pal.Band; ForeColor = Pal.Text;
            Font = new Font("Segoe UI", 10f); AutoScaleMode = AutoScaleMode.None;
        }
        protected override CreateParams CreateParams
        {
            get { CreateParams cp = base.CreateParams; cp.ClassStyle |= 0x20000; return cp; }   // drop shadow
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            int t = Math.Max(2, (int)Math.Round(2 * e.Graphics.DpiY / 96f));
            using (Pen p = new Pen(Pal.BorderHot)) e.Graphics.DrawRectangle(p, 0, 0, Width - 1, Height - 1);
            using (SolidBrush b = new SolidBrush(Pal.Red)) e.Graphics.FillRectangle(b, 0, 0, Width, t);
        }

        public static int Ask(IWin32Window owner, string title, string message, string[] buttons, int primary, int danger)
        {
            return Ask(owner, title, message, buttons, primary, danger, null, null, null);
        }

        public static int Ask(IWin32Window owner, string title, string message, string[] buttons, int primary, int danger,
                              Image logo, string tagline, string note)
        {
            using (RcDialog d = new RcDialog())
            {
                int fh = d.Font.Height, pad = fh + fh / 4, w = fh * 23, y = pad;
                bool centre = logo != null;
                if (logo != null)
                {
                    int lh = fh * 2 + fh / 2, lw = lh * logo.Width / logo.Height;
                    Bitmap bmp = new Bitmap(lw, lh);
                    using (Graphics g = Graphics.FromImage(bmp))
                    {
                        g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.PixelOffsetMode = PixelOffsetMode.HighQuality;
                        g.DrawImage(logo, 0, 0, lw, lh);
                    }
                    PictureBox pb = new PictureBox(); pb.Image = bmp; pb.Size = bmp.Size; pb.BackColor = Pal.Band;
                    pb.Location = new Point((w - lw) / 2, y); d.Controls.Add(pb);
                    y += lh + fh / 3;
                }
                if (!string.IsNullOrEmpty(tagline)) y = AddText(d, tagline, d.Font, Pal.Soft, pad, y, w - pad * 2, centre) + fh / 2;
                if (!string.IsNullOrEmpty(title))
                    y = AddText(d, title, new Font("Segoe UI Semibold", 11f), Color.White, pad, y, w - pad * 2, centre) + fh / 3;
                if (!string.IsNullOrEmpty(message)) y = AddText(d, message, d.Font, Pal.Light, pad, y, w - pad * 2, centre);
                if (!string.IsNullOrEmpty(note)) y = AddText(d, note, new Font("Segoe UI", 9f), Pal.Dim, pad, y + fh / 2, w - pad * 2, centre);
                y += fh + fh / 4;

                // buttons: right-aligned (centred in the About box), the main one in red
                int bh = fh * 2 - fh / 4, gap = fh / 2, total = 0;
                int[] bw = new int[buttons.Length];
                for (int i = 0; i < buttons.Length; i++)
                {
                    bw[i] = Math.Max(fh * 5, TextRenderer.MeasureText(buttons[i], d.Font).Width + fh * 2);
                    total += bw[i] + (i > 0 ? gap : 0);
                }
                int x = centre ? (w - total) / 2 : w - pad - total;
                for (int i = 0; i < buttons.Length; i++)
                {
                    RcButton b = new RcButton();
                    b.Text = buttons[i]; b.Font = d.Font; b.BackColor = Pal.Band;
                    b.Primary = i == primary; b.Danger = i == danger && i != primary;
                    b.Bounds = new Rectangle(x, y, bw[i], bh);
                    int idx = i;
                    b.Click += delegate { d.result = idx; d.DialogResult = DialogResult.OK; };
                    d.Controls.Add(b);
                    x += bw[i] + gap;
                }
                d.ClientSize = new Size(w, y + bh + pad);
                d.result = buttons.Length - 1;
                d.KeyDown += delegate(object s, KeyEventArgs e)
                {
                    if (e.KeyCode == Keys.Escape) { d.result = buttons.Length - 1; d.DialogResult = DialogResult.Cancel; }
                    if (e.KeyCode == Keys.Enter && primary >= 0) { d.result = primary; d.DialogResult = DialogResult.OK; }
                };
                if (owner == null) d.StartPosition = FormStartPosition.CenterScreen;
                d.ShowDialog(owner);
                return d.result;
            }
        }

        static int AddText(Form d, string text, Font f, Color c, int x, int y, int w, bool centre)
        {
            Label l = new Label();
            l.Text = text; l.Font = f; l.ForeColor = c; l.BackColor = Pal.Band; l.UseMnemonic = false;
            l.TextAlign = centre ? ContentAlignment.TopCenter : ContentAlignment.TopLeft;
            Size s = TextRenderer.MeasureText(text, f, new Size(w, 0), TextFormatFlags.WordBreak);
            l.Bounds = new Rectangle(x, y, w, s.Height + 2);
            d.Controls.Add(l);
            return y + s.Height + 2;
        }
    }

    public class RcLog : RichTextBox
    {
        public RcLog()
        {
            BorderStyle = BorderStyle.None; ReadOnly = true; BackColor = Pal.Deep; ForeColor = Pal.Soft;
            ScrollBars = RichTextBoxScrollBars.Vertical; WordWrap = false; DetectUrls = false;
        }
        protected override void OnHandleCreated(EventArgs e) { base.OnHandleCreated(e); Native.DarkScroll(Handle); }
        public void Add(string line, Color c)
        {
            SelectionStart = TextLength; SelectionLength = 0; SelectionColor = c;
            AppendText(line + "\n");
            SelectionColor = ForeColor;
            ScrollToCaret();
        }
    }

    // Find devices: which addresses on the local network are in use, and which of them serve
    // a web page. Runs in the background; the window polls IsCompleted.
    public class FoundDevice
    {
        public string Ip, Name;
        public int Port;
        public bool Https;
    }

    public static class Scanner
    {
        // ping x.y.z.1 to x.y.z.254 for each prefix "x.y.z."; returns the addresses that answered
        public static Task<string[]> PingSweep(string[] prefixes)
        {
            return Task.Run(delegate
            {
                List<Task<PingReply>> tasks = new List<Task<PingReply>>();
                List<Ping> pings = new List<Ping>();
                foreach (string pre in prefixes)
                    for (int i = 1; i < 255; i++)
                    {
                        Ping p = new Ping(); pings.Add(p);
                        try { tasks.Add(p.SendPingAsync(pre + i, 800)); } catch { }
                    }
                try { Task.WaitAll(tasks.ToArray(), 4000); } catch { }
                List<string> up = new List<string>();
                foreach (Task<PingReply> t in tasks)
                    if (t.Status == TaskStatus.RanToCompletion && t.Result.Status == IPStatus.Success)
                        up.Add(t.Result.Address.ToString());
                foreach (Ping p in pings) p.Dispose();
                return up.ToArray();
            });
        }

        // try the web ports of each address at once; the first port in `ports` that is open wins
        // (put the https ports first). Then look up the device names.
        public static Task<FoundDevice[]> Probe(string[] ips, int[] ports, int[] httpsPorts, int timeoutMs)
        {
            return Task.Run(delegate
            {
                List<TcpClient> clients = new List<TcpClient>();
                Task[,] conn = new Task[ips.Length, ports.Length];
                List<Task> all = new List<Task>();
                for (int i = 0; i < ips.Length; i++)
                    for (int j = 0; j < ports.Length; j++)
                    {
                        TcpClient c = new TcpClient(); clients.Add(c);
                        try { Task t = c.ConnectAsync(ips[i], ports[j]); conn[i, j] = t; all.Add(t); } catch { }
                    }
                try { Task.WaitAll(all.ToArray(), timeoutMs); } catch { }

                List<FoundDevice> found = new List<FoundDevice>();
                for (int i = 0; i < ips.Length; i++)
                    for (int j = 0; j < ports.Length; j++)
                    {
                        Task t = conn[i, j];
                        if (t != null && t.Status == TaskStatus.RanToCompletion)
                        {
                            FoundDevice f = new FoundDevice();
                            f.Ip = ips[i]; f.Port = ports[j]; f.Https = Array.IndexOf(httpsPorts, ports[j]) >= 0;
                            found.Add(f);
                            break;
                        }
                    }
                foreach (TcpClient c in clients) { try { c.Close(); } catch { } }

                List<Task<IPHostEntry>> names = new List<Task<IPHostEntry>>();
                foreach (FoundDevice f in found)
                {
                    Task<IPHostEntry> t = null;
                    try { t = Dns.GetHostEntryAsync(f.Ip); } catch { }
                    names.Add(t);
                }
                List<Task> pending = new List<Task>();
                foreach (Task<IPHostEntry> t in names) if (t != null) pending.Add(t);
                try { Task.WaitAll(pending.ToArray(), 2500); } catch { }
                for (int i = 0; i < found.Count; i++)
                {
                    Task<IPHostEntry> t = names[i];
                    if (t != null && t.Status == TaskStatus.RanToCompletion && t.Result.HostName != found[i].Ip)
                        found[i].Name = t.Result.HostName;
                }
                return found.ToArray();
            });
        }
    }
}
'@
Trace-Step 'compiling the browser helper'
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;

namespace QuickCertUI
{
    // Closing and reopening browsers so they pick up a new certificate or policy.
    public static class Browsers
    {
        // ---- closing: Windows' Restart Manager, the same thing Windows Update and installers use.
        // The browser gets the "Windows is ending your session" message, saves its tabs and quits.
        [StructLayout(LayoutKind.Sequential)]
        struct RM_UNIQUE_PROCESS { public int dwProcessId; public uint StartLow; public uint StartHigh; }

        [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)]
        static extern int RmStartSession(out uint session, int flags, StringBuilder key);
        [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)]
        static extern int RmRegisterResources(uint session, uint nFiles, string[] files,
            uint nApps, [In] RM_UNIQUE_PROCESS[] apps, uint nServices, string[] services);
        [DllImport("rstrtmgr.dll")]
        static extern int RmShutdown(uint session, uint flags, IntPtr progress);
        [DllImport("rstrtmgr.dll")]
        static extern int RmEndSession(uint session);

        [DllImport("kernel32.dll", SetLastError = true)]
        static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
        [DllImport("kernel32.dll", SetLastError = true)]
        static extern bool GetProcessTimes(IntPtr process, out long created, out long exited, out long kernel, out long user);
        [DllImport("kernel32.dll")]
        static extern bool CloseHandle(IntPtr handle);

        // Returns 0 when Windows reports that every given process closed.
        public static int Close(int[] pids)
        {
            List<RM_UNIQUE_PROCESS> apps = new List<RM_UNIQUE_PROCESS>();
            foreach (int pid in pids)
            {
                IntPtr h = OpenProcess(0x1000 /* QUERY_LIMITED_INFORMATION */, false, pid);
                if (h == IntPtr.Zero) continue;
                long created, exited, kernel, user;
                if (GetProcessTimes(h, out created, out exited, out kernel, out user))
                {
                    RM_UNIQUE_PROCESS a = new RM_UNIQUE_PROCESS();
                    a.dwProcessId = pid;
                    a.StartLow  = (uint)(created & 0xFFFFFFFF);
                    a.StartHigh = (uint)((ulong)created >> 32);
                    apps.Add(a);
                }
                CloseHandle(h);
            }
            if (apps.Count == 0) return 0;

            uint session;
            int r = RmStartSession(out session, 0, new StringBuilder(33));
            if (r != 0) return r;
            try
            {
                r = RmRegisterResources(session, 0, null, (uint)apps.Count, apps.ToArray(), 0, null);
                if (r != 0) return r;
                return RmShutdown(session, 0, IntPtr.Zero);
            }
            finally { RmEndSession(session); }
        }

        // ---- reopening: QuickCert runs as administrator, and a browser started from here would be too.
        // Instead the desktop (Explorer) starts it, so it runs as the normal user, exactly as from the
        // Start menu. (The documented way; see Raymond Chen, "How can I launch an unelevated process
        // from my elevated process".)
        [ComImport, Guid("85CB6900-4D95-11CF-960C-0080C7F4EE85"), InterfaceType(ComInterfaceType.InterfaceIsDual)]
        interface IShellWindows
        {
            void _1(); void _2(); void _3(); void _4(); void _5(); void _6(); void _7(); void _8();
            [return: MarshalAs(UnmanagedType.IDispatch)]
            object FindWindowSW([In, MarshalAs(UnmanagedType.Struct)] ref object location,
                [In, MarshalAs(UnmanagedType.Struct)] ref object locationRoot, int windowClass, out int hwnd, int options);
        }

        [ComImport, Guid("6D5140C1-7436-11CE-8034-00AA006009FA"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IComServiceProvider
        {
            [return: MarshalAs(UnmanagedType.IUnknown)]
            object QueryService([In] ref Guid service, [In] ref Guid riid);
        }

        [ComImport, Guid("000214E2-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IShellBrowser
        {
            void _1(); void _2(); void _3(); void _4(); void _5(); void _6();
            void _7(); void _8(); void _9(); void _10(); void _11(); void _12();
            IShellView QueryActiveShellView();
        }

        [ComImport, Guid("000214E3-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IShellView
        {
            void _1(); void _2(); void _3(); void _4(); void _5(); void _6();
            void _7(); void _8(); void _9(); void _10(); void _11(); void _12();
            [return: MarshalAs(UnmanagedType.IDispatch)]
            object GetItemObject(uint item, [In] ref Guid riid);
        }

        // Returns false if the desktop could not be reached (Explorer not running).
        public static bool RunAsUser(string file, string arguments)
        {
            try
            {
                IShellWindows windows = (IShellWindows)Activator.CreateInstance(
                    Type.GetTypeFromCLSID(new Guid("9BA05972-F6A8-11CF-A442-00A0C90A8F39")));
                object desktopLoc = 0x0000; /* CSIDL_DESKTOP */
                object empty = null;
                int hwnd;
                object desktop = windows.FindWindowSW(ref desktopLoc, ref empty, 8 /* SWC_DESKTOP */, out hwnd, 1 /* NEEDDISPATCH */);
                if (desktop == null) return false;

                Guid topLevel = new Guid("4C96BE40-915C-11CF-99D3-00AA004AE837");
                Guid browserId = typeof(IShellBrowser).GUID;
                IShellBrowser browser = (IShellBrowser)((IComServiceProvider)desktop).QueryService(ref topLevel, ref browserId);
                Guid dispatchId = new Guid("00020400-0000-0000-C000-000000000046");
                object view = browser.QueryActiveShellView().GetItemObject(0 /* SVGIO_BACKGROUND */, ref dispatchId);
                object shell = view.GetType().InvokeMember("Application", BindingFlags.GetProperty, null, view, null);
                shell.GetType().InvokeMember("ShellExecute", BindingFlags.InvokeMethod, null, shell,
                    new object[] { file, arguments ?? "", "", "open", 1 });
                return true;
            }
            catch { return false; }
        }
    }
}
'@
Trace-Step 'compiled'
# an error inside the window (a button, a timer, ...) is logged and reported, and the window stays open
[System.Windows.Forms.Application]::SetUnhandledExceptionMode([System.Windows.Forms.UnhandledExceptionMode]::CatchException)
[System.Windows.Forms.Application]::add_ThreadException({
    param($sender, $e)
    try { $file = Write-CrashLog $e.Exception 'in the window'; Show-Crash $e.Exception.Message $file $false } catch { }
})
[AppDomain]::CurrentDomain.add_UnhandledException({
    param($sender, $e)
    try { $file = Write-CrashLog $e.ExceptionObject 'in the background'; Show-Crash "$($e.ExceptionObject.Message)" $file $true } catch { }
})
[void][QuickCertUI.Native]::SetProcessDPIAware()
[System.Windows.Forms.Application]::EnableVisualStyles()
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

# ------------------------------------------------------------------ paths
$Root       = Join-Path $env:ProgramData 'QuickCert'
$CaddyExe   = Join-Path $Root 'caddy.exe'
$CaddyFile  = Join-Path $Root 'Caddyfile'
$DataDir    = Join-Path $Root 'data'
$ConfigFile = Join-Path $Root 'sites.json'
$SettingsFile = Join-Path $Root 'settings.json'
$LogFile    = Join-Path $Root 'caddy.log'
$ThumbFile  = Join-Path $Root 'root.thumbprint'
$RootCrt    = Join-Path $DataDir 'pki\authorities\local\root.crt'
$HostsFile  = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
$HostsTag   = '# QuickCert'
$TaskName   = 'QuickCert Proxy'
$FirefoxKey = 'HKLM:\SOFTWARE\Policies\Mozilla\Firefox\Certificates'

function Initialize-Folder {
    New-Item -ItemType Directory -Force -Path $Root | Out-Null
    # The folder holds the CA private key and the exe that runs as SYSTEM:
    # only SYSTEM and Administrators may touch it.
    $acl = New-Object Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)
    foreach ($sid in 'S-1-5-18', 'S-1-5-32-544') {
        $who = New-Object Security.Principal.SecurityIdentifier $sid
        $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule(
            $who, 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')))
    }
    Set-Acl -Path $Root -AclObject $acl
}
if (-not $Preview) { Initialize-Folder }
Trace-Step 'data folder ready'

# ------------------------------------------------------------------ sites
$script:Sites = New-Object System.Collections.ArrayList

function New-Site($Name, $Target, $Path, $Port, $SkipVerify, $Enabled = $true) {
    [pscustomobject]@{ Name = "$Name"; Target = "$Target"; Path = "$Path"; Port = [int]$Port; SkipVerify = [bool]$SkipVerify; Enabled = [bool]$Enabled }
}

function Read-Sites {
    $script:Sites.Clear()
    if (Test-Path $ConfigFile) {
        $data = Get-Content $ConfigFile -Raw | ConvertFrom-Json
        foreach ($s in $data) {
            $on = if ($null -eq $s.Enabled) { $true } else { [bool]$s.Enabled }   # older lists have no on/off
            [void]$script:Sites.Add((New-Site $s.Name $s.Target $s.Path $s.Port $s.SkipVerify $on))
        }
    }
}

function Save-Sites {
    if ($Preview) { return }
    $json = ConvertTo-Json -InputObject @($script:Sites) -Depth 3
    [IO.File]::WriteAllText($ConfigFile, $json, (New-Object Text.UTF8Encoding $false))
}

# Start with Windows: remembered in settings.json; a first start defaults to on
function Read-Settings {
    if (Test-Path $SettingsFile) {
        try { return [bool](Get-Content $SettingsFile -Raw | ConvertFrom-Json).AutoStart } catch { }
    }
    if (Test-Path $ConfigFile) { return [bool](Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) }
    return $true
}

function Save-Settings {
    if ($Preview) { return }
    $json = ConvertTo-Json -InputObject ([pscustomobject]@{ AutoStart = [bool]$script:AutoStart })
    [IO.File]::WriteAllText($SettingsFile, $json, (New-Object Text.UTF8Encoding $false))
}

function Get-SiteAddress($s) { if ($s.Port -eq 443) { $s.Name } else { "$($s.Name):$($s.Port)" } }
function Get-SiteUrl($s)     { $p = if ($s.Path) { $s.Path } else { '/' }; "https://$(Get-SiteAddress $s)$p" }

function Test-HostName([string]$n) {
    $n -match '^(?=.{1,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$'
}

function Get-SuffixNote([string]$n) {
    $n = $n.Trim().ToLower()
    if (-not $n)                     { return @('Type a name, e.g. mydevice.home.arpa or mydevice.internal', 'Dim') }
    if (-not (Test-HostName $n))     { return @('Not a valid name yet: letters, digits, hyphens and at least one dot', 'Red') }
    if ($n -match '\.home\.arpa$')   { return @('Reserved for home networks (RFC 8375) - safest choice', 'Green') }
    if ($n -match '\.internal$')     { return @('Reserved by ICANN for private networks - safe choice', 'Green') }
    if ($n -match '\.localhost$')    { return @('Reserved for "this computer" - perfect for a PC-only setup', 'Green') }
    if ($n -match '\.test$')         { return @('Reserved for testing - works fine', 'Green') }
    if ($n -match '\.local$')        { return @('.local clashes with mDNS/Bonjour - lookups can be slow', 'Amber') }
    return @('Not a reserved suffix - fine on this PC, could become public one day', 'Amber')
}

# ------------------------------------------------------------------ helpers
function Invoke-Native([string]$Exe, [string[]]$Arguments) {
    $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try   { $out = & $Exe @Arguments 2>&1 | ForEach-Object { "$_" }; $code = $LASTEXITCODE }
    finally { $ErrorActionPreference = $old }
    [pscustomobject]@{ Code = $code; Output = ($out -join "`r`n") }
}

function Wait-Until([scriptblock]$Condition, [int]$Seconds) {
    $end = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $end) {
        if (& $Condition) { return $true }
        Start-Sleep -Milliseconds 400
        [System.Windows.Forms.Application]::DoEvents()
    }
    return $false
}

function Get-PortOwner([int]$Port) {
    $c = Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $c) { return $null }
    if ($c.OwningProcess -eq 4) { return 'System (IIS / http.sys)' }
    $p = Get-Process -Id $c.OwningProcess -ErrorAction SilentlyContinue
    if ($p) { $p.ProcessName } else { "PID $($c.OwningProcess)" }
}

# the engine, and after an update the previous engine (caddy.exe.old) until the proxy restarts
function Get-CaddyProcess {
    Get-Process -ErrorAction SilentlyContinue | Where-Object {
        ($_.Path -and ($_.Path -eq $CaddyExe -or $_.Path -eq "$CaddyExe.old")) -or
        (-not $_.Path -and $_.ProcessName -eq 'caddy')
    }
}

# the proxy's control port answers (any HTTP answer counts). 127.0.0.1, not "localhost": Windows
# may try IPv6 (::1) first, where the proxy does not listen; and never through a web proxy.
function Test-AdminApi {
    try {
        $req = [System.Net.HttpWebRequest]::Create('http://127.0.0.1:2019/config/')
        $req.Proxy = $null; $req.Timeout = 2000; $req.ReadWriteTimeout = 2000
        $resp = $req.GetResponse(); $resp.Close()
        return $true
    } catch {
        $ex = $_.Exception
        while ($ex -and -not ($ex -is [System.Net.WebException])) { $ex = $ex.InnerException }
        if ($ex -and $ex.Response) { $ex.Response.Close(); return $true }
        return $false
    }
}

# the proxy is up: its control port answers, or the engine runs and listens on every site's port
function Test-ProxyReady([object[]]$Sites) {
    if (Test-AdminApi) { return $true }
    $ids = @(Get-CaddyProcess | ForEach-Object { $_.Id })
    if (-not $ids.Count) { return $false }
    foreach ($port in @($Sites | ForEach-Object { $_.Port } | Select-Object -Unique)) {
        $listen = @(Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue |
            Where-Object { $ids -contains $_.OwningProcess })
        if (-not $listen.Count) { return $false }
    }
    return $true
}

# what went wrong, in words: the errors from the proxy's own log (it writes one JSON object a line)
function Get-ProxyProblem {
    if (-not (Test-Path $LogFile)) { return 'The proxy wrote no log.' }
    $lines = @(Get-Content $LogFile -Tail 60)
    $errors = foreach ($l in $lines) {
        try {
            $j = $l | ConvertFrom-Json
            if ($j.level -in 'error', 'fatal', 'panic') { if ($j.error) { "$($j.msg): $($j.error)" } else { "$($j.msg)" } }
        } catch { }
    }
    $errors = @($errors | Select-Object -Last 3)
    if ($errors.Count) { return ($errors -join "`r`n") }
    return 'Its log shows no errors.'
}

function Get-HostsNames {
    if (-not (Test-Path $HostsFile)) { return @() }
    @(Get-Content $HostsFile | Where-Object { $_ -like "*$HostsTag*" } | ForEach-Object { ($_ -split '\s+')[1] })
}

function Test-RootTrusted {
    if (-not (Test-Path $ThumbFile)) { return $false }
    $t = (Get-Content $ThumbFile -Raw).Trim()
    [bool]($t -and (Test-Path "Cert:\LocalMachine\Root\$t"))
}

# ------------------------------------------------------------------ actions
# The proxy engine is QuickCert.exe itself (Caddy is compiled into it): QuickCert.exe copies
# itself to $CaddyExe when it starts. Run from the source folder, the script takes the engine
# from out\QuickCert.exe (made by build.bat). Nothing is downloaded.
function Install-Caddy {
    if (-not (Test-Path $CaddyExe)) {
        $built = Join-Path $PSScriptRoot 'out\QuickCert.exe'
        if (-not (Test-Path $built)) { throw 'The proxy engine is missing. Start QuickCert.exe, or build it first with build.bat.' }
        Copy-Item $built $CaddyExe
    }
    $v = Invoke-Native $CaddyExe @('version')
    if ($v.Code -ne 0) { throw "The proxy engine does not work:`r`n$($v.Output)" }
    Write-Log "Proxy engine ready: Caddy $(($v.Output -split '\s+')[0])"
}

function Build-Caddyfile([bool]$DisableRedirects) {
    $t = "`t"
    $L = New-Object System.Collections.Generic.List[string]
    $L.Add('# Generated by QuickCert - edit the sites in the app, not here.')
    $L.Add('{')
    $L.Add("${t}skip_install_trust")
    $L.Add("${t}admin 127.0.0.1:2019")
    if ($DisableRedirects) { $L.Add("${t}auto_https disable_redirects") }
    $L.Add("${t}storage file_system {")
    $L.Add("${t}${t}root `"$($DataDir.Replace('\', '/'))`"")
    $L.Add("${t}}")
    $L.Add("${t}log {")
    $L.Add("${t}${t}output file `"$($LogFile.Replace('\', '/'))`"")
    $L.Add("${t}}")
    $L.Add('}')
    foreach ($s in @($script:Sites | Where-Object { $_.Enabled })) {
        $L.Add('')
        $L.Add("$(Get-SiteAddress $s) {")
        $L.Add("${t}tls internal")
        if ($s.Path -and $s.Path -ne '/') {
            $L.Add("${t}@root path /")
            $L.Add("${t}redir @root $($s.Path) 302")
        }
        $L.Add("${t}reverse_proxy $($s.Target) {")
        $L.Add("${t}${t}header_up Host {upstream_hostport}")
        if ($s.Target -like 'https://*' -and $s.SkipVerify) {
            $L.Add("${t}${t}transport http {")
            $L.Add("${t}${t}${t}tls_insecure_skip_verify")
            $L.Add("${t}${t}}")
        }
        $L.Add("${t}}")
        $L.Add('}')
    }
    ($L -join "`r`n") + "`r`n"
}

function Set-HostsEntries([string[]]$Names) {
    try { (Get-Item $HostsFile).IsReadOnly = $false } catch { }
    $lines = @(Get-Content $HostsFile -ErrorAction SilentlyContinue | Where-Object { $_ -notlike "*$HostsTag*" })
    foreach ($n in $Names) { $lines += "127.0.0.1`t$n`t$HostsTag" }
    [IO.File]::WriteAllLines($HostsFile, [string[]]$lines)
    [void](Invoke-Native 'ipconfig.exe' @('/flushdns'))
}

function Stop-Proxy {
    if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
        Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    }
    Get-CaddyProcess | Stop-Process -Force -ErrorAction SilentlyContinue
    [void](Wait-Until { -not (Get-CaddyProcess) } 10)
}

function Start-Proxy([bool]$AutoStart) {
    if ($AutoStart) {
        $action    = New-ScheduledTaskAction -Execute $CaddyExe -Argument "run --config `"$CaddyFile`" --adapter caddyfile" -WorkingDirectory $Root
        $trigger   = New-ScheduledTaskTrigger -AtStartup
        $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
        $settings  = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 `
                        -RestartInterval (New-TimeSpan -Minutes 1) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
        Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
        Start-ScheduledTask -TaskName $TaskName
    } else {
        if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
            Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
        }
        Start-Process -FilePath $CaddyExe -ArgumentList @('run', '--config', "`"$CaddyFile`"", '--adapter', 'caddyfile') `
            -WorkingDirectory $Root -WindowStyle Hidden
    }
}

# returns $true when the authority was not trusted yet (then open browsers need a restart)
function Install-RootTrust {
    $crt = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($RootCrt)
    $known = Test-Path "Cert:\LocalMachine\Root\$($crt.Thumbprint)"
    if (-not $known) {
        Import-Certificate -FilePath $RootCrt -CertStoreLocation Cert:\LocalMachine\Root | Out-Null
        Write-Log "Trusted 'Caddy Local Authority' in Windows (thumbprint $($crt.Thumbprint))."
    }
    Set-Content -Path $ThumbFile -Value $crt.Thumbprint
    -not $known
}

# Every browser trusts it. Chrome, Edge, Brave, Opera, Vivaldi and other Chromium browsers use the
# Windows certificate store, which Install-RootTrust fills. Firefox has its own store but imports
# the Windows one (on by default since Firefox 120, and can be switched off): the policy below makes
# that permanent. Firefox-based browsers read the same policy from distribution\policies.json in
# their install folder; LibreWolf ships with the import switched off, so this matters there.
$GeckoBrowsers = @('Firefox Developer Edition', 'Firefox Nightly', 'LibreWolf', 'Waterfox', 'Floorp', 'Ablaze Floorp', 'Zen Browser')

function Get-GeckoInstallDirs {
    $bases = @($env:ProgramFiles, ${env:ProgramFiles(x86)}, (Join-Path $env:LOCALAPPDATA 'Programs')) | Where-Object { $_ }
    foreach ($b in $bases) {
        foreach ($n in $GeckoBrowsers) {
            $d = Join-Path $b $n
            if (Test-Path (Join-Path $d '*.exe')) { $d }
        }
    }
}

function Set-PolicyFile([string]$Dir, [bool]$On) {
    $dist = Join-Path $Dir 'distribution'
    $file = Join-Path $dist 'policies.json'
    if (-not $On -and -not (Test-Path $file)) { return }
    $json = if (Test-Path $file) { Get-Content $file -Raw | ConvertFrom-Json } else { $null }
    if (-not $json) { $json = [pscustomobject]@{} }
    if (-not $json.policies) { $json | Add-Member -NotePropertyName policies -NotePropertyValue ([pscustomobject]@{}) -Force }
    if (-not $json.policies.Certificates) { $json.policies | Add-Member -NotePropertyName Certificates -NotePropertyValue ([pscustomobject]@{}) -Force }
    if ($On) { $json.policies.Certificates | Add-Member -NotePropertyName ImportEnterpriseRoots -NotePropertyValue $true -Force }
    else     { $json.policies.Certificates.PSObject.Properties.Remove('ImportEnterpriseRoots') }
    New-Item -ItemType Directory -Force -Path $dist | Out-Null
    [IO.File]::WriteAllText($file, (ConvertTo-Json -InputObject $json -Depth 20), (New-Object Text.UTF8Encoding $false))
}

function Set-BrowserTrust([bool]$On, [switch]$Quiet) {
    if ($On) {
        New-Item -Path $FirefoxKey -Force | Out-Null
        New-ItemProperty -Path $FirefoxKey -Name ImportEnterpriseRoots -Value 1 -PropertyType DWord -Force | Out-Null
    } elseif (Test-Path $FirefoxKey) {
        Remove-ItemProperty -Path $FirefoxKey -Name ImportEnterpriseRoots -ErrorAction SilentlyContinue
    }
    $found = @()
    foreach ($d in Get-GeckoInstallDirs) {
        try { Set-PolicyFile $d $On; $found += (Split-Path $d -Leaf) }
        catch { Write-Log "WARN  Could not update $d\distribution\policies.json: $($_.Exception.Message)" }
    }
    if ($On -and -not $Quiet) {
        $extra = if ($found.Count) { ", plus $($found -join ', ')" } else { '' }
        Write-Log "All browsers trust it: Chrome, Edge and other Chromium browsers through Windows, Firefox through its policy$extra."
    }
}

# Open browsers only read new certificates and policies when they start, so QuickCert offers to
# close and reopen them. They are closed the way Windows Update closes apps (each saves its tabs),
# then started again as the normal user with those tabs restored. Tor and Mullvad are left alone.
$BrowserNames = [ordered]@{
    chrome = 'Chrome'; msedge = 'Edge'; brave = 'Brave'; vivaldi = 'Vivaldi'; opera = 'Opera'; chromium = 'Chromium'
    firefox = 'Firefox'; librewolf = 'LibreWolf'; waterfox = 'Waterfox'; floorp = 'Floorp'; zen = 'Zen'
}
$GeckoExes     = @('firefox', 'librewolf', 'waterfox', 'floorp', 'zen')
$GeckoProfiles = @('Mozilla\Firefox', 'librewolf', 'Waterfox', 'Floorp', 'zen')   # under AppData\Roaming

function Get-OpenBrowsers {
    $filter = ($BrowserNames.Keys | ForEach-Object { "Name='$_.exe'" }) -join ' OR '
    foreach ($p in Get-CimInstance Win32_Process -Filter $filter) {
        $exe = $p.ExecutablePath; $cmd = [string]$p.CommandLine
        if (-not $exe -or $exe -match '\\(Tor Browser|Mullvad)') { continue }
        if ($cmd -match '\s--type=|\s-contentproc\b|\s--backgroundtask\b') { continue }   # helpers, not the browser
        $key  = [IO.Path]::GetFileNameWithoutExtension($exe).ToLower()
        $proc = Get-Process -Id $p.ProcessId -ErrorAction SilentlyContinue
        if (-not $proc) { continue }
        [pscustomobject]@{
            Name      = $BrowserNames[$key]
            Exe       = $exe
            Id        = [int]$p.ProcessId
            Gecko     = $GeckoExes -contains $key
            HasWindow = $proc.MainWindowHandle -ne [IntPtr]::Zero               # Edge's startup boost has none
        }
    }
}

function Join-Names([string[]]$Names) {
    if ($Names.Count -le 1) { return ($Names -join '') }
    (($Names[0..($Names.Count - 2)]) -join ', ') + ' and ' + $Names[-1]
}

# Firefox-style profiles that are open right now: parent.lock is held while the browser runs.
function Get-OpenGeckoProfiles {
    $users = Split-Path $env:USERPROFILE
    foreach ($u in Get-ChildItem $users -Directory -ErrorAction SilentlyContinue) {
        foreach ($rel in $GeckoProfiles) {
            $base = Join-Path $u.FullName "AppData\Roaming\$rel"
            $dirs = @(Get-ChildItem (Join-Path $base 'Profiles') -Directory -ErrorAction SilentlyContinue | ForEach-Object FullName)
            $ini  = Join-Path $base 'profiles.ini'
            if (Test-Path $ini) {
                foreach ($line in Get-Content $ini) {
                    if ($line -match '^Path=(.+)$') {
                        $p = $Matches[1].Trim() -replace '/', '\'
                        $dirs += if ([IO.Path]::IsPathRooted($p)) { $p } else { Join-Path $base $p }
                    }
                }
            }
            foreach ($d in $dirs | Select-Object -Unique) {
                $lock = Join-Path $d 'parent.lock'
                if (-not (Test-Path $lock)) { continue }
                try   { ([IO.File]::Open($lock, 'Open', 'ReadWrite', 'None')).Close() }   # opens = not in use
                catch { $d }
            }
        }
    }
}

function Restart-Browsers {
    $open = @(Get-OpenBrowsers)
    if (-not $open.Count) { return }
    $names = Join-Names @($open | ForEach-Object Name | Select-Object -Unique)
    $verb  = if (@($open | ForEach-Object Name | Select-Object -Unique).Count -gt 1) { 'are' } else { 'is' }
    $answer = [QuickCertUI.RcDialog]::Ask($form, 'Restart your browsers?',
        "$names $verb open and will only see the change after a restart. QuickCert can close and reopen them now, and your tabs come back.`r`n`r`nText typed into a page but not yet sent may be lost.",
        [string[]]@('Restart now', 'Later'), 0, -1)
    if ($answer -ne 0) { Write-Log "Restart $names yourself once so the change takes effect."; return }

    Write-Log "Closing $names..."
    $profiles = @(Get-OpenGeckoProfiles)
    $ids = [int[]]@($open | ForEach-Object Id)
    $rc  = [QuickCertUI.Browsers]::Close($ids)
    if (-not (Wait-Until { -not (Get-Process -Id $ids -ErrorAction SilentlyContinue) } 20)) {
        $left = @($open | Where-Object { Get-Process -Id $_.Id -ErrorAction SilentlyContinue })
        Write-Log "WARN  $(Join-Names @($left | ForEach-Object Name | Select-Object -Unique)) did not close by itself (code $rc) - closing it."
        $exes = @($left | ForEach-Object Exe)
        Get-CimInstance Win32_Process | Where-Object { $exes -contains $_.ExecutablePath } |
            ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
        [void](Wait-Until { -not (Get-Process -Id $ids -ErrorAction SilentlyContinue) } 10)
    }

    # Firefox-based browsers: restore the session on the next start only, as their own Restart does.
    foreach ($d in $profiles) {
        try {
            [IO.File]::AppendAllText((Join-Path $d 'prefs.js'),
                "user_pref(`"browser.sessionstore.resume_session_once`", true);`n", (New-Object Text.UTF8Encoding $false))
        } catch { Write-Log "WARN  Could not set tab restore for $d : $($_.Exception.Message)" }
    }

    Start-Sleep -Milliseconds 800
    $reopened = @()
    foreach ($b in @($open | Where-Object HasWindow | Sort-Object Exe -Unique)) {
        $flags = if ($b.Gecko) { '' } else { '--restore-last-session' }
        if (-not [QuickCertUI.Browsers]::RunAsUser($b.Exe, $flags)) {
            Start-Process explorer.exe -ArgumentList "`"$($b.Exe)`""   # still as the normal user, without tab restore
        }
        $reopened += $b.Name
    }
    if ($reopened.Count) { Write-Log "Reopened $(Join-Names $reopened) with your tabs." }
    else                 { Write-Log "$names closed. It had no window open, so it was not reopened." }
}

# returns ok, down (the device did not answer), untrusted or error
function Test-Site($s, [int]$TimeoutMs = 10000) {
    $url = Get-SiteUrl $s
    $req = [System.Net.HttpWebRequest]::Create($url)
    $req.AllowAutoRedirect = $false
    $req.Timeout = $TimeoutMs
    $code = 0
    try {
        $resp = $req.GetResponse(); $code = [int]$resp.StatusCode; $resp.Close()
    } catch {
        $ex = $_.Exception
        while ($ex -and -not ($ex -is [System.Net.WebException])) { $ex = $ex.InnerException }
        if ($ex -and $ex.Response) {
            $code = [int]$ex.Response.StatusCode; $ex.Response.Close()
        } else {
            $msg = if ($ex) { $ex.Message } else { $_.Exception.Message }
            if ($msg -match 'trust') { Write-Log "FAIL  $url  - certificate NOT trusted: $msg"; return 'untrusted' }
            Write-Log "FAIL  $url  - $msg"
            return 'error'
        }
    }
    $issuer = if ($req.ServicePoint.Certificate) { ($req.ServicePoint.Certificate.Issuer -replace '^CN=', '') } else { 'unknown' }
    if ($code -eq 502 -or $code -eq 504) {
        Write-Log "WARN  $url  - certificate trusted (issuer: $issuer), but $($s.Target) did not answer (HTTP $code)."
        return 'down'
    }
    Write-Log "OK    $url  - trusted certificate from '$issuer', HTTP $code"
    return 'ok'
}

# writes the configuration for the sites that are switched on, points their names here, (re)starts
# the proxy, makes sure everything trusts the certificate, then tests each site
function Invoke-Apply {
    $active = @($script:Sites | Where-Object { $_.Enabled })
    Write-Log '--- Apply ---'
    Set-Activity "Preparing the proxy engine$ellipsis" $true
    Install-Caddy
    Set-Activity "Stopping the old proxy$ellipsis" $true
    Stop-Proxy
    Save-Sites
    if (-not $active.Count) {
        Set-HostsEntries @()
        if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) { Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false }
        Write-Log 'No sites are switched on: the proxy is stopped and their names are out of the hosts file.'
        return
    }

    foreach ($s in $active) {
        $owner = Get-PortOwner $s.Port
        if ($owner) { throw "Port $($s.Port) is already used by $owner.`r`nPick another port for $($s.Name), for example 8443 or 9443." }
    }
    $owner80 = Get-PortOwner 80
    if ($owner80) { Write-Log "Port 80 is used by $owner80 - always type https:// (no automatic redirect)." }

    Set-Activity "Writing the configuration$ellipsis" $true
    [IO.File]::WriteAllText($CaddyFile, (Build-Caddyfile ([bool]$owner80)), (New-Object Text.UTF8Encoding $false))
    $v = Invoke-Native $CaddyExe @('validate', '--config', $CaddyFile, '--adapter', 'caddyfile')
    if ($v.Code -ne 0) { throw "Caddy rejected the configuration:`r`n$($v.Output)" }
    Write-Log "Configuration written and validated ($CaddyFile)."

    Set-Activity "Writing hosts entries$ellipsis" $true
    Set-HostsEntries @($active | ForEach-Object { $_.Name } | Select-Object -Unique)
    Write-Log 'Hosts file updated - the name(s) now point to this PC.'

    Set-Activity "Starting the proxy$ellipsis" $true
    Start-Proxy $script:AutoStart
    if (-not (Wait-Until { Test-ProxyReady $active } 20)) {
        if (Test-Path $LogFile) { foreach ($l in @(Get-Content $LogFile -Tail 8)) { Write-Log "      caddy: $l" } }
        $problem = Get-ProxyProblem
        if (Get-CaddyProcess) { throw "The proxy started, but it does not answer yet.`r`n`r`n$problem`r`n`r`nThe last lines of its log are in Activity. Press Secure to try again." }
        throw "The proxy stopped right after it started.`r`n`r`n$problem`r`n`r`nThe last lines of its log are in Activity."
    }
    Write-Log 'Proxy is running.'

    if (-not (Wait-Until { Test-Path $RootCrt } 20)) { throw "Caddy did not create its certificate authority ($RootCrt)." }
    Set-Activity "Trusting the certificate$ellipsis" $true
    $newTrust = Install-RootTrust
    Set-BrowserTrust $true -Quiet:(-not $newTrust)

    Test-ActiveSites
    Write-Log 'Done.'
    # browsers only need a restart when the authority is new to them
    if ($newTrust) { Restart-Browsers }
}

function Invoke-Undo {
    Write-Log '--- Undo everything ---'
    Set-Activity "Stopping the proxy$ellipsis" $true
    Stop-Proxy
    if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) { Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false }
    Set-Activity "Removing the names and the certificate$ellipsis" $true
    Set-HostsEntries @()
    if (Test-Path $ThumbFile) {
        $t = (Get-Content $ThumbFile -Raw).Trim()
        if ($t -and (Test-Path "Cert:\LocalMachine\Root\$t")) { Remove-Item "Cert:\LocalMachine\Root\$t" }
        Remove-Item $ThumbFile
    }
    Set-BrowserTrust $false
    foreach ($p in $DataDir, $CaddyFile, $LogFile) { if (Test-Path $p) { Remove-Item $p -Recurse -Force } }
    $script:State.Clear()
    Write-Log 'Removed: hosts entries, proxy, autostart task, trusted certificate and the local CA. Your site list is kept.'
    Restart-Browsers
}

# ------------------------------------------------------------------ uninstall
# QuickCert.exe --uninstall (the uninstaller runs it): Undo everything, without a window. The log
# goes to %TEMP%\QuickCert-uninstall.log; browsers are not asked to restart.
if ($Uninstall) {
    $UninstallLog = Join-Path $env:TEMP 'QuickCert-uninstall.log'
    function Write-Log([string]$Message) {
        try { [IO.File]::AppendAllText($UninstallLog, ('[{0:HH:mm:ss}] {1}' -f (Get-Date), $Message) + "`r`n") } catch { }
    }
    function Set-Activity([string]$Text, [bool]$Working = $false) { }
    function Restart-Browsers { }
    $script:State = @{}
    Trace-Step 'uninstalling'
    Invoke-Undo
    Trace-Step 'uninstalled'
    exit 0
}

# ------------------------------------------------------------------ UI
Trace-Step 'building the window'
$g = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $script:Scale = $g.DpiX / 96.0; $g.Dispose()
function S([double]$v) { [int][math]::Round($v * $script:Scale) }
function Add-Control($Parent, $Control, $X, $Y, $W, $H) {
    $Control.Location = New-Object System.Drawing.Point((S $X), (S $Y))
    $Control.Size     = New-Object System.Drawing.Size((S $W), (S $H))
    $Parent.Controls.Add($Control)
    $Control
}
function New-Label([string]$Text, $Color, $Back, [float]$Size = 9) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $Text; $l.TextAlign = 'MiddleLeft'; $l.UseMnemonic = $false; $l.AutoEllipsis = $true
    $l.ForeColor = $Color; $l.BackColor = $Back
    $l.Font = New-Object System.Drawing.Font('Segoe UI', $Size)
    $l
}
function New-Button([string]$Text, [string]$Glyph, $Back, [switch]$Primary, [switch]$Ghost, [switch]$Danger) {
    $b = New-Object QuickCertUI.RcButton
    $b.Text = $Text; $b.Glyph = $Glyph; $b.BackColor = $Back
    $b.Primary = $Primary.IsPresent; $b.Ghost = $Ghost.IsPresent; $b.Danger = $Danger.IsPresent
    $b
}
function New-Field([string]$Cue) { $f = New-Object QuickCertUI.RcField; $f.Font = $font; $f.Cue = $Cue; $f }

$P = [QuickCertUI.Pal]
$Copyright = "$([char]0xA9) 2026 DutchRetroAddict"
$dot = [string][char]0xB7
$ellipsis = [string][char]0x2026
# icons from the Windows icon font
$Icon = @{
    Settings = [string][char]0xE713; Info = [string][char]0xE946; Lock = [string][char]0xE72E; Add = [string][char]0xE710
    Find = [string][char]0xE721; Open = [string][char]0xE8A7; Delete = [string][char]0xE74D
}

$font      = New-Object System.Drawing.Font('Segoe UI', 10)
$fontSmall = New-Object System.Drawing.Font('Segoe UI', 9)
$fontSemi  = New-Object System.Drawing.Font('Segoe UI Semibold', 10)

$form = New-Object System.Windows.Forms.Form
$form.Text = 'QuickCert v1.0'
if ($Preview) { $form.Text += '  (preview)' }
$form.AutoScaleMode = 'None'
$form.Font = $font
$form.ClientSize = New-Object System.Drawing.Size((S 880), (S 682))
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox = $false
$form.StartPosition = 'CenterScreen'
$form.BackColor = $P::Page
$form.ForeColor = $P::Text
# the QuickCert icon and header logo: next to the script (QuickCert.exe puts them there), or in
# the source folder's assets when the script runs from the source
function Find-Asset([string[]]$Names) {
    foreach ($n in $Names) { $f = Join-Path $PSScriptRoot $n; if (Test-Path $f) { return $f } }
    return $null
}
$form.Icon = [System.Drawing.SystemIcons]::Shield
$iconFile = Find-Asset @('quickcert.ico', 'assets\icon\quickcert.ico')
try { if ($iconFile) { $form.Icon = New-Object System.Drawing.Icon($iconFile) } }
catch { try { if (Test-Path $CaddyExe) { $form.Icon = [System.Drawing.Icon]::ExtractAssociatedIcon($CaddyExe) } } catch { } }
$form.Add_HandleCreated({
    [QuickCertUI.Native]::DarkTitle($form.Handle)
    # its own taskbar button; QuickCert.exe passes its own path, so a pinned button starts it
    [QuickCertUI.Taskbar]::Identify($form.Handle, 'DutchRetroAddict.QuickCert', $env:QUICKCERT_EXE)
})

# ---- header: the logo, a divider, the tagline; on the right the overall status and Settings / About
$header = New-Object QuickCertUI.RcBand
[void](Add-Control $form $header 0 0 880 64)
$script:LogoImage = $null
$logoFile = Find-Asset @('quickcert-header.png', 'assets\header\quickcert-header.png')
$x = 16
if ($logoFile) {
    # scaled once, smoothly, to the exact size for this screen
    $script:LogoImage = [System.Drawing.Image]::FromFile($logoFile)
    $lh = S 38
    $lw = [int][math]::Round($lh * $script:LogoImage.Width / $script:LogoImage.Height)
    $bmp = New-Object System.Drawing.Bitmap($lw, $lh)
    $gfx = [System.Drawing.Graphics]::FromImage($bmp)
    $gfx.InterpolationMode = 'HighQualityBicubic'; $gfx.PixelOffsetMode = 'HighQuality'; $gfx.SmoothingMode = 'HighQuality'
    $gfx.DrawImage($script:LogoImage, 0, 0, $lw, $lh)
    $gfx.Dispose()
    $logo = New-Object System.Windows.Forms.PictureBox
    $logo.Image = $bmp; $logo.BackColor = $P::Band
    $logo.Location = New-Object System.Drawing.Point((S 16), (S 13))
    $logo.Size = New-Object System.Drawing.Size($lw, $lh)
    $header.Controls.Add($logo)
    $x = 16 + [math]::Round($lw / $script:Scale) + 14
} else {
    $title = New-Label 'QuickCert' ([System.Drawing.Color]::White) $P::Band 16
    [void](Add-Control $header $title 16 12 140 40)
    $x = 160
}
$divider = New-Object QuickCertUI.RcDivider
[void](Add-Control $header $divider $x 20 3 24)
$tagline = New-Label 'Certified in a snap' $P::Soft $P::Band 9.5
[void](Add-Control $header $tagline ($x + 14) 20 220 24)

$btnSet = New-Button '' $Icon.Settings $P::Band
$btnSet.RoundRight = $false; $btnSet.Font = New-Object System.Drawing.Font('Segoe UI', 11)
[void](Add-Control $header $btnSet 794 16 36 32)
$btnAbout = New-Button '' $Icon.Info $P::Band
$btnAbout.RoundLeft = $false; $btnAbout.Font = $btnSet.Font
[void](Add-Control $header $btnAbout 829 16 35 32)
$pill = New-Object QuickCertUI.RcPill
$pill.Font = $fontSmall
[void](Add-Control $header $pill 620 20 160 24)
$pill.RightEdge = S 782

# ---- the two panels: sites (left) and the editor (right), the same size
$lblSites = New-Label 'Sites' $P::Dim $P::Page
[void](Add-Control $form $lblSites 16 78 300 28)
$lblEditor = New-Label 'New site' $P::Dim $P::Page
[void](Add-Control $form $lblEditor 446 78 300 28)
$listPanel = New-Object QuickCertUI.RcPanel
[void](Add-Control $form $listPanel 16 112 418 386)
$edPanel = New-Object QuickCertUI.RcPanel
[void](Add-Control $form $edPanel 446 112 418 386)

$siteList = New-Object QuickCertUI.RcSiteList
$siteList.Font = $font
$siteList.EmptyText = 'Fill in the form on the right, or let Find devices look for one.'
[void](Add-Control $listPanel $siteList 1 1 416 322)
$btnNew = New-Button 'New site' $Icon.Add $P::Band
$btnNew.RoundRight = $false
[void](Add-Control $listPanel $btnNew 14 336 196 36)
$btnFind = New-Button 'Find devices' $Icon.Find $P::Band
$btnFind.RoundLeft = $false
[void](Add-Control $listPanel $btnFind 209 336 195 36)

# the editor
$lblHint = New-Label "Fill in the device's address, or let Find devices fill it in." $P::Dim $P::Band
[void](Add-Control $edPanel $lblHint 14 12 390 30)
$chips = New-Object System.Windows.Forms.FlowLayoutPanel
$chips.BackColor = $P::Band; $chips.WrapContents = $false; $chips.Visible = $false
[void](Add-Control $edPanel $chips 14 12 390 30)

[void](Add-Control $edPanel (New-Label 'Device address' $P::Soft $P::Band) 14 52 390 18)
$txtAddr = New-Field 'https://192.168.1.100:8443'
[void](Add-Control $edPanel $txtAddr 14 70 390 32)
$errAddr = New-Label '' $P::RedLight $P::Band
[void](Add-Control $edPanel $errAddr 14 102 390 18)

[void](Add-Control $edPanel (New-Label 'Local name' $P::Soft $P::Band) 14 122 390 18)
$txtName = New-Field 'mydevice.home.arpa'
[void](Add-Control $edPanel $txtName 14 140 390 32)
$noteName = New-Label '' $P::Dim $P::Band
[void](Add-Control $edPanel $noteName 14 172 390 18)

[void](Add-Control $edPanel (New-Label 'Open at' $P::Soft $P::Band) 14 192 290 18)
$lblNamePort = New-Label 'Name port' $P::Soft $P::Band
[void](Add-Control $edPanel $lblNamePort 314 192 90 18)
$txtPath = New-Field '/'
[void](Add-Control $edPanel $txtPath 14 210 290 32)
$txtPort = New-Field '443'
[void](Add-Control $edPanel $txtPort 314 210 90 32)
# under the fields: what the site will open as (or what is wrong)
$errMore = New-Label '' $P::Soft $P::Band
[void](Add-Control $edPanel $errMore 14 242 390 18)

$chkSkip = New-Object QuickCertUI.RcCheck
$chkSkip.BackColor = $P::Band; $chkSkip.Font = $fontSmall
$chkSkip.Text = "Accept the device's own self-signed certificate"
[void](Add-Control $edPanel $chkSkip 14 262 390 22)

$btnSecure = New-Button 'Secure' $Icon.Lock $P::Band -Primary
$btnSecure.Font = $fontSemi
[void](Add-Control $edPanel $btnSecure 14 336 390 36)
$btnOpen = New-Button 'Open in browser' $Icon.Open $P::Band -Ghost
$btnOpen.Align = -1
[void](Add-Control $edPanel $btnOpen 8 344 196 28)
$btnRemove = New-Button 'Remove site' $Icon.Delete $P::Band -Ghost -Danger
$btnRemove.Align = 1
[void](Add-Control $edPanel $btnRemove 214 344 196 28)

# ---- activity log
[void](Add-Control $form (New-Label 'Activity' $P::Dim $P::Page) 16 508 200 28)
$btnClear = New-Button 'Clear' '' $P::Page -Ghost
$btnClear.Font = $fontSmall
[void](Add-Control $form $btnClear 804 510 60 24)
$logPanel = New-Object QuickCertUI.RcPanel
$logPanel.Fill = $P::Deep
[void](Add-Control $form $logPanel 16 538 848 100)
$txtLog = New-Object QuickCertUI.RcLog
$txtLog.Font = New-Object System.Drawing.Font('Consolas', 9)
[void](Add-Control $logPanel $txtLog 12 8 830 86)

# ---- status bar: four lights and what QuickCert is doing
$sbar = New-Object QuickCertUI.RcStatusBar
$sbar.Font = $fontSmall
[void](Add-Control $form $sbar 0 652 880 30)

$tip = New-Object QuickCertUI.RcToolTip
$tip.SetToolTip($btnSet, 'Settings')
$tip.SetToolTip($btnAbout, 'About QuickCert')
$tip.SetToolTip($lblNamePort, "The port of the new name. Keep 443, then the name needs no port.`r`nThe device's own port belongs in Device address, like https://192.168.1.100:8443")

# ---- the Settings menu
$menuRenderer = New-Object QuickCertUI.RcMenuRenderer
$menu = New-Object System.Windows.Forms.ContextMenuStrip
$menu.Renderer = $menuRenderer; $menu.Font = $font
$miAuto = New-Object System.Windows.Forms.ToolStripMenuItem 'Start with Windows'
$miAuto.CheckOnClick = $true
$miNote1 = New-Object System.Windows.Forms.ToolStripMenuItem 'Every browser trusts it, Firefox included.'
$miNote1.Enabled = $false
$miNote2 = New-Object System.Windows.Forms.ToolStripMenuItem 'Open browsers restart with their tabs.'
$miNote2.Enabled = $false
$miUndo = New-Object System.Windows.Forms.ToolStripMenuItem "Undo everything$ellipsis"
$miUndo.Tag = 'danger'
[void]$menu.Items.Add($miAuto)
[void]$menu.Items.Add($miNote1)
[void]$menu.Items.Add($miNote2)
[void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
[void]$menu.Items.Add($miUndo)
# found devices that do not fit on the line above the address
$foundMenu = New-Object System.Windows.Forms.ContextMenuStrip
$foundMenu.Renderer = $menuRenderer; $foundMenu.Font = $font; $foundMenu.ShowImageMargin = $false

# ------------------------------------------------------------------ UI logic
$script:Sel = -1           # the site in the editor (-1 = a new site)
$script:Touched = $false   # the name was typed (or loaded), so the address no longer suggests one
$script:Loading = $false   # filling fields from code, not from typing
$script:Busy = $false
$script:State = @{}        # site name -> ok, down, untrusted, error, checking, pending
$script:SegDetail = @{}
$script:Found = @()
$script:ProxyUp = $false
$script:TaskUp = $false
$script:HostsNames = @()
$script:SelfIps = @()

function Write-Log([string]$Message) {
    $color = $P::Soft
    if ($Message -match '^(OK|Done)')          { $color = $P::Green }
    elseif ($Message -match '^WARN')           { $color = $P::Amber }
    elseif ($Message -match '^(FAIL|ERROR)')   { $color = $P::RedLight }
    elseif ($Message -match '^---')            { $color = $P::Text }
    $txtLog.Add(('[{0:HH:mm:ss}] {1}' -f (Get-Date), $Message), $color)
    [System.Windows.Forms.Application]::DoEvents()
}

function Set-Activity([string]$Text, [bool]$Working = $false) {
    $sbar.Activity = $Text
    if ($Working) { $sbar.Busy = $true } elseif (-not $script:Busy) { $sbar.Busy = $false }
    [System.Windows.Forms.Application]::DoEvents()
}
function Get-Stamp { "  $dot  " + (Get-Date -Format 'HH:mm') }

function Show-Warning([string]$Text) {
    [void][QuickCertUI.RcDialog]::Ask($form, 'Something went wrong', $Text, [string[]]@('OK'), 0, -1)
}

# ---- what the window shows
function Get-SiteState($s) {
    if (-not $s.Enabled) { return @('Off', $P::Dim) }
    switch ($script:State[$s.Name]) {
        'ok'        { return @('Working', $P::Green) }
        'down'      { return @('Device not answering', $P::Amber) }
        'untrusted' { return @('Certificate not trusted', $P::Red) }
        'error'     { return @('Not reachable', $P::Red) }
        'checking'  { return @("Checking$ellipsis", $P::Soft) }
        'pending'   { return @("Applying$ellipsis", $P::Soft) }
    }
    if ($script:ProxyUp -and $script:HostsNames -contains $s.Name) { return @('Not checked yet', $P::Dim) }
    return @('Not active yet', $P::Dim)
}

function Update-List {
    $siteList.Items.Clear()
    foreach ($s in $script:Sites) {
        $st = Get-SiteState $s
        $where = $s.Target -replace '^https?://', ''
        if ($s.Path -and $s.Path -ne '/') { $where += $s.Path }
        $it = New-Object QuickCertUI.RcSiteItem
        $it.Name = $s.Name; $it.On = [bool]$s.Enabled; $it.Dot = $st[1]
        $it.Sub = "$($st[0])  $dot  $where"
        $siteList.Items.Add($it)
    }
    $siteList.SelectedIndex = $script:Sel
    $siteList.RefreshItems()
    $lblSites.Text = if ($script:Sites.Count) { "Sites  $dot  $($script:Sites.Count)" } else { 'Sites' }
}

function Update-Pill {
    $active = @($script:Sites | Where-Object { $_.Enabled })
    if ($Preview) { $pill.SetState('Preview mode', $P::Amber, $P::AmberBg, $P::AmberTxt); return }
    if (-not $active.Count) { $pill.SetState('Nothing active', $P::Dim, $P::GreyBg, $P::Soft); return }
    $states = @($active | ForEach-Object { $script:State[$_.Name] })
    $bad = @($states | Where-Object { $_ -in 'down', 'untrusted', 'error' }).Count
    $ok  = @($states | Where-Object { $_ -eq 'ok' }).Count
    if ($bad) {
        $t = if ($bad -gt 1) { "$bad sites need attention" } else { '1 site needs attention' }
        $pill.SetState($t, $P::Amber, $P::AmberBg, $P::AmberTxt)
    } elseif (@($states | Where-Object { $_ -in 'checking', 'pending' }).Count) {
        $pill.SetState("Checking$ellipsis", $P::Soft, $P::GreyBg, $P::Soft)
    } elseif ($ok -eq $active.Count) {
        $pill.SetState('All sites working', $P::Green, $P::GreenBg, $P::GreenTxt)
    } else {
        $t = if ($active.Count -gt 1) { "$($active.Count) sites active" } else { '1 site active' }
        $pill.SetState($t, $P::Dim, $P::GreyBg, $P::Soft)
    }
}

function Update-StatusBar {
    Trace-Step '  status: proxy process'
    $script:ProxyUp = [bool](Get-CaddyProcess)
    Trace-Step '  status: autostart task'
    $script:TaskUp = [bool](Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue)
    Trace-Step '  status: hosts file'
    $script:HostsNames = @(Get-HostsNames)
    $active = @($script:Sites | Where-Object { $_.Enabled })

    Trace-Step '  status: port 443'
    $owner = Get-PortOwner 443
    Trace-Step '  status: certificate'
    if ($script:ProxyUp) {
        $c = $P::Green
        $d = if ($script:TaskUp) { 'Running as a Windows task. Port 443 is served by QuickCert.' } else { 'Running. Port 443 is served by QuickCert.' }
    } elseif ($owner) { $c = $P::Red; $d = "Not running. Port 443 is used by $owner, so give your sites another port, like 8443." }
    elseif ($active.Count) { $c = $P::Red; $d = 'Not running. Press Secure to start it.' }
    else { $c = $P::Dim; $d = 'Not running: there is nothing to serve yet.' }
    $sbar.SetSegment('proxy', 'Proxy', $c); $script:SegDetail['proxy'] = $d

    if (Test-RootTrusted) {
        $sbar.SetSegment('cert', 'Certificate', $P::Green)
        $script:SegDetail['cert'] = "QuickCert's local certificate authority is trusted by Windows and every browser."
    } else {
        $sbar.SetSegment('cert', 'Certificate', $P::Amber)
        $script:SegDetail['cert'] = 'Not trusted yet. This happens the first time you secure a site.'
    }

    $n = $script:HostsNames.Count
    $label = if ($n -eq 1) { '1 name' } else { "$n names" }
    if ($n) {
        $sbar.SetSegment('names', $label, $P::Green)
        $script:SegDetail['names'] = "Pointing to this PC in the hosts file: $($script:HostsNames -join ', ')."
    } else {
        $sbar.SetSegment('names', $label, $P::Dim)
        $script:SegDetail['names'] = 'No names point to this PC yet.'
    }

    if ($script:TaskUp) {
        $sbar.SetSegment('auto', 'Autostart', $P::Green)
        $script:SegDetail['auto'] = 'Starts with Windows. Change it under Settings.'
    } elseif ($script:AutoStart) {
        $sbar.SetSegment('auto', 'Autostart', $P::Dim)
        $script:SegDetail['auto'] = 'Starts with Windows as soon as a site is switched on.'
    } else {
        $sbar.SetSegment('auto', 'Autostart', $P::Dim)
        $script:SegDetail['auto'] = 'Runs until the next reboot. Turn on Start with Windows under Settings.'
    }
}

function Update-All { Update-StatusBar; Update-List; Update-Pill }

# ---- the editor
function Set-EditorMode {
    $editing = $script:Sel -ge 0
    $lblEditor.Text = if ($editing) { 'Edit site' } else { 'New site' }
    $btnSecure.Text = if ($editing) { 'Save and secure' } else { 'Secure' }
    # the main buttons of both panels stay on one line
    $y = if ($editing) { 300 } else { 336 }
    $btnSecure.Top = S $y; $btnNew.Top = S $y; $btnFind.Top = S $y
    $siteList.Height = (S $y) - (S 13)
    $btnOpen.Visible = $editing; $btnRemove.Visible = $editing
}

function Update-NameNote {
    $note = Get-SuffixNote $txtName.Text
    $noteName.Text = $note[0]; $noteName.ForeColor = $P::($note[1])
}

function Clear-Errors {
    $errAddr.Text = ''; $errMore.Text = ''
    foreach ($f in $txtAddr, $txtName, $txtPath, $txtPort) { $f.Error = $false }
    Update-NameNote
    Update-Preview
}

# the line under the fields: the address the site opens as, and the device behind it; or a warning
# when the device's port seems to be in Name port instead of in the address
function Update-Preview {
    $a = ConvertFrom-Address $txtAddr.Text
    $name = $txtName.Text.Trim().ToLower()
    if (-not $a -or -not $name) { $errMore.Text = ''; return }
    $port = 0
    [void][int]::TryParse($txtPort.Text.Trim(), [ref]$port)
    $path = $txtPath.Text.Trim()
    if (-not $path) { $path = '/' }
    if (-not $path.StartsWith('/')) { $path = "/$path" }
    if ($port -and $port -ne 443 -and $a.Target -notmatch ':\d+$') {
        $errMore.ForeColor = $P::Amber
        $errMore.Text = "Device port? Put it in the address: $($a.Target):$port"
        return
    }
    $open = "https://$name"
    if ($port -and $port -ne 443) { $open += ":$port" }
    if ($path -ne '/') { $open += $path }
    $errMore.ForeColor = $P::Soft
    $errMore.Text = "Opens $open  $([char]0x2192)  $($a.Target -replace '^https?://', '')"
}

function Show-Editor($s) {
    $script:Loading = $true
    if ($s) {
        $txtAddr.Text = $s.Target; $txtName.Text = $s.Name; $txtPath.Text = $s.Path
        $txtPort.Text = [string]$s.Port; $chkSkip.Checked = [bool]$s.SkipVerify
        $script:Touched = $true
    } else {
        $txtAddr.Text = ''; $txtName.Text = ''; $txtPath.Text = '/'; $txtPort.Text = '443'; $chkSkip.Checked = $true
        $script:Touched = $false
    }
    $script:Loading = $false
    Clear-Errors
    Set-EditorMode
}

# "192.168.1.100:8443", "https://nas:5001/admin/" ... -> scheme://host[:port] and the path, if any
function ConvertFrom-Address([string]$Text) {
    $t = $Text.Trim()
    if ($t -match '^(?:(?<s>https?)://)?(?<h>\[[0-9a-fA-F:]+\]|[A-Za-z0-9](?:[A-Za-z0-9.-]*[A-Za-z0-9])?)(?::(?<p>\d{1,5}))?(?<path>/\S*)?$') {
        $scheme = if ($Matches['s']) { $Matches['s'].ToLower() } else { 'https' }
        $port = if ($Matches['p']) { [int]$Matches['p'] } else { 0 }
        if ($port -gt 65535) { return $null }
        $target = "${scheme}://$($Matches['h'])"
        if ($port) { $target += ":$port" }
        return [pscustomobject]@{ Target = $target; Host = $Matches['h']; Path = $Matches['path'] }
    }
    return $null
}

function Get-SuggestedName([string]$Text) {
    $a = ConvertFrom-Address $Text
    if (-not $a) { return '' }
    $h = $a.Host.ToLower()
    if ($h -match '^\d{1,3}(\.\d{1,3}){3}$' -or $h.StartsWith('[')) { return '' }
    $first = (($h -split '\.')[0]) -replace '[^a-z0-9-]', ''
    if ($first) { return Get-UniqueName "$first.home.arpa" }
    return ''
}

function Get-UniqueName([string]$Name) {
    $n = $Name; $i = 2
    while (@($script:Sites | Where-Object { $_.Name -eq $n }).Count) {
        $n = $Name -replace '^([^.]+)', "`${1}-$i"; $i++
    }
    $n
}

function Invoke-Safely([scriptblock]$Action, [string]$Done) {
    if ($Preview) {
        foreach ($k in @($script:State.Keys)) { if ($script:State[$k] -eq 'pending') { $script:State.Remove($k) } }
        Write-Log 'WARN  Preview mode: start QuickCert.exe to make real changes.'
        Update-All
        Set-Activity 'Preview mode: nothing was changed on this PC'
        return
    }
    Set-Busy $true
    $failed = $null
    try   { & $Action }
    catch { $failed = $_.Exception.Message; Write-Log "ERROR $failed" }
    finally {
        foreach ($k in @($script:State.Keys)) { if ($script:State[$k] -in 'pending', 'checking') { $script:State.Remove($k) } }
        Set-Busy $false
        Update-All
    }
    if ($failed) { Set-Activity ('Failed: ' + ($failed -split "`r?`n")[0]); Show-Warning $failed }
    elseif ($Done) { Set-Activity ($Done + (Get-Stamp)) }
}

function Set-Busy([bool]$On) {
    $script:Busy = $On
    $form.UseWaitCursor = $On
    foreach ($c in $btnSecure, $btnOpen, $btnRemove, $btnNew, $btnFind, $btnSet, $btnClear) { $c.Enabled = -not $On }
    $siteList.Enabled = -not $On
    $sbar.Busy = $On
    [System.Windows.Forms.Application]::DoEvents()
}

# test the sites that are switched on, one by one, showing each result as it comes in
function Test-ActiveSites([int]$TimeoutMs = 10000) {
    foreach ($s in @($script:Sites | Where-Object { $_.Enabled })) {
        $script:State[$s.Name] = 'checking'
        Update-List; Update-Pill
        Set-Activity "Testing $(Get-SiteUrl $s)$ellipsis" $true
        $script:State[$s.Name] = Test-Site $s $TimeoutMs
        Update-List; Update-Pill
    }
}

function Invoke-Secure {
    Clear-Errors
    $ok = $true
    $a = ConvertFrom-Address $txtAddr.Text
    if (-not $txtAddr.Text.Trim()) {
        $errAddr.Text = "Enter the device's address, like https://192.168.1.100:8443"; $txtAddr.Error = $true; $ok = $false
    } elseif (-not $a) {
        $errAddr.Text = "That doesn't look like an address. Try https://192.168.1.100:8443"; $txtAddr.Error = $true; $ok = $false
    }
    $name = $txtName.Text.Trim().ToLower()
    $nameErr = $null
    if (-not $name) { $nameErr = 'Enter a name, like mydevice.home.arpa' }
    elseif (-not (Test-HostName $name)) { $nameErr = 'Use letters, digits and hyphens, with at least one dot' }
    else {
        for ($i = 0; $i -lt $script:Sites.Count; $i++) {
            if ($i -ne $script:Sel -and $script:Sites[$i].Name -eq $name) { $nameErr = "$name is already in the list" }
        }
    }
    if ($nameErr) { $noteName.Text = $nameErr; $noteName.ForeColor = $P::RedLight; $txtName.Error = $true; $ok = $false }

    $path = $txtPath.Text.Trim()
    if ($a -and $a.Path -and ($path -eq '' -or $path -eq '/')) { $path = $a.Path; $script:Loading = $true; $txtPath.Text = $path; $script:Loading = $false }
    if (-not $path) { $path = '/' }
    if (-not $path.StartsWith('/')) { $path = "/$path" }
    $port = 0
    if ($path -notmatch '^/[^\s{}"]*$') {
        $errMore.ForeColor = $P::RedLight; $errMore.Text = "'Open at' must be a path, like /admin/"; $txtPath.Error = $true; $ok = $false
    } elseif (-not [int]::TryParse($txtPort.Text.Trim(), [ref]$port) -or $port -lt 1 -or $port -gt 65535) {
        $errMore.ForeColor = $P::RedLight; $errMore.Text = 'Name port must be a number from 1 to 65535 (443 keeps it out of the name)'; $txtPort.Error = $true; $ok = $false
    }
    if (-not $ok) { Set-Activity 'Check the fields marked in red'; return }

    $site = New-Site $name $a.Target $path $port $chkSkip.Checked $true
    if ($script:Sel -ge 0) {
        $script:State.Remove($script:Sites[$script:Sel].Name)
        $script:Sites[$script:Sel] = $site
    } else {
        $script:Sel = $script:Sites.Add($site)
    }
    $script:Touched = $true
    Save-Sites
    $script:State[$name] = 'pending'
    Update-List; Set-EditorMode
    Write-Log "Saved $(Get-SiteUrl $site) -> $($site.Target)"
    Invoke-Safely { Invoke-Apply } "Secured $name"
}

# ---- Find devices
function Get-LocalPrefixes {
    $ips = @()
    try {
        $ips = @(Get-NetIPConfiguration -ErrorAction Stop |
            Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up' } |
            ForEach-Object { $_.IPv4Address.IPAddress })
    } catch { }
    if (-not $ips.Count) {
        $ips = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
            Where-Object { $_.IPAddress -notmatch '^(127\.|169\.254\.)' } | ForEach-Object IPAddress)
    }
    $script:SelfIps = $ips
    @($ips | ForEach-Object { $_ -replace '\d+$', '' } | Select-Object -Unique)
}

function Wait-Task($Task, [int]$Seconds) {
    $end = (Get-Date).AddSeconds($Seconds)
    while (-not $Task.IsCompleted -and (Get-Date) -lt $end) {
        Start-Sleep -Milliseconds 40
        [System.Windows.Forms.Application]::DoEvents()
    }
    $Task.IsCompleted
}

function Find-Devices {
    $prefixes = @(Get-LocalPrefixes)
    if (-not $prefixes.Count) { throw 'This PC is not connected to a local network.' }
    Set-Activity "Scanning $(($prefixes | ForEach-Object { $_ + '0/24' }) -join ', ')$ellipsis" $true
    $t = [QuickCertUI.Scanner]::PingSweep([string[]]$prefixes)
    $up = if (Wait-Task $t 10) { @($t.Result) } else { @() }
    # devices that ignore ping still answered the network lookup, so the neighbour table has them
    $arp = @(Get-NetNeighbor -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object { $_.State -in 'Reachable', 'Stale', 'Delay', 'Probe' } | ForEach-Object IPAddress |
        Where-Object { $ip = $_; @($prefixes | Where-Object { $ip.StartsWith($_) }).Count -and $ip -notmatch '\.(0|255)$' })
    $ips = @(@($up) + $arp | Select-Object -Unique | Where-Object { $script:SelfIps -notcontains $_ })
    Set-Activity "Checking which of $($ips.Count) devices serve a web page$ellipsis" $true
    $https = [int[]]@(443, 8443, 5001, 9443)
    $t2 = [QuickCertUI.Scanner]::Probe([string[]]$ips, [int[]]@(443, 8443, 5001, 9443, 80, 8080, 5000, 8000), $https, 1500)
    $found = if (Wait-Task $t2 20) { @($t2.Result) } else { @() }
    $known = @($script:Sites | ForEach-Object { (ConvertFrom-Address $_.Target).Host })
    @($found | Where-Object { $known -notcontains $_.Ip } | Sort-Object { [version]$_.Ip })
}

function Get-DeviceLabel($f) {
    if ($f.Name) {
        $n = ((($f.Name -split '\.')[0]).ToLower()) -replace '[^a-z0-9-]', ''
        if ($n) { return $n }
    }
    'device-' + ($f.Ip -split '\.')[-1]
}

function Use-Found($f) {
    $script:Sel = -1; $siteList.SelectedIndex = -1; $siteList.Invalidate()
    Show-Editor $null
    $scheme = if ($f.Https) { 'https' } else { 'http' }
    $addr = "${scheme}://$($f.Ip)"
    if (($f.Https -and $f.Port -ne 443) -or (-not $f.Https -and $f.Port -ne 80)) { $addr += ":$($f.Port)" }
    $script:Loading = $true
    $txtAddr.Text = $addr
    $txtName.Text = Get-UniqueName "$(Get-DeviceLabel $f).home.arpa"
    $script:Loading = $false
    $script:Touched = $true
    Update-NameNote
    Update-Preview
    Set-Activity "Picked $(Get-DeviceLabel $f): check the name, then press Secure"
}

function Show-Chips {
    $chips.Controls.Clear()
    $foundMenu.Items.Clear()
    if (-not $script:Found.Count) {
        $chips.Visible = $false; $lblHint.Visible = $true
        $lblHint.Text = 'No devices with a web page found. Type the address instead.'
        return
    }
    $lbl = New-Label 'Found:' $P::Soft $P::Band
    $lbl.AutoSize = $true
    $lbl.Margin = New-Object System.Windows.Forms.Padding(0, (S 7), (S 6), 0)
    $chips.Controls.Add($lbl)
    $room = $chips.Width - $lbl.PreferredWidth - (S 70)
    $used = 0; $rest = @()
    foreach ($f in $script:Found) {
        $text = Get-DeviceLabel $f
        $w = [System.Windows.Forms.TextRenderer]::MeasureText($text, $fontSmall).Width + (S 22)
        if ($used + $w -gt $room) { $rest += $f; continue }
        $b = New-Button $text '' $P::Band
        $b.Font = $fontSmall; $b.Tag = $f
        $b.Size = New-Object System.Drawing.Size($w, (S 28))
        $b.Margin = New-Object System.Windows.Forms.Padding(0, 1, (S 6), 0)
        $b.Add_Click({ param($sender, $e) Use-Found $sender.Tag })
        $tip.SetToolTip($b, "$($f.Ip), port $($f.Port)")
        $chips.Controls.Add($b)
        $used += $w + (S 6)
    }
    if ($rest.Count) {
        foreach ($f in $rest) {
            $mi = New-Object System.Windows.Forms.ToolStripMenuItem ("$(Get-DeviceLabel $f)   $($f.Ip):$($f.Port)")
            $mi.Tag = $f
            $mi.Add_Click({ param($sender, $e) Use-Found $sender.Tag })
            [void]$foundMenu.Items.Add($mi)
        }
        $more = New-Button "+$($rest.Count) more" '' $P::Band -Ghost
        $more.Font = $fontSmall
        $more.Size = New-Object System.Drawing.Size((S 64), (S 28))
        $more.Margin = New-Object System.Windows.Forms.Padding(0, 1, 0, 0)
        $more.Add_Click({ param($sender, $e) $foundMenu.Show($sender, 0, $sender.Height) })
        $chips.Controls.Add($more)
    }
    $chips.Visible = $true; $lblHint.Visible = $false
}

# ---- events
$txtAddr.Box.Add_TextChanged({
    if ($script:Loading) { return }
    $errAddr.Text = ''; $txtAddr.Error = $false
    if (-not $script:Touched) {
        $script:Loading = $true
        $txtName.Text = Get-SuggestedName $txtAddr.Text
        $script:Loading = $false
        Update-NameNote
    }
    Update-Preview
})
$txtName.Box.Add_TextChanged({
    $txtName.Error = $false
    Update-NameNote
    if (-not $script:Loading) { $script:Touched = [bool]$txtName.Text; Update-Preview }
})
foreach ($f in $txtPath, $txtPort) { $f.Box.Add_TextChanged({ if (-not $script:Loading) { $txtPath.Error = $false; $txtPort.Error = $false; Update-Preview } }) }
foreach ($f in $txtAddr, $txtName, $txtPath, $txtPort) {
    $f.Box.Add_KeyDown({ param($sender, $e) if ($e.KeyCode -eq 'Enter') { $e.SuppressKeyPress = $true; if (-not $script:Busy) { Invoke-Secure } } })
}

$siteList.add_SelectionChanged({
    $script:Sel = $siteList.SelectedIndex
    if ($script:Sel -ge 0) { Show-Editor $script:Sites[$script:Sel] }
})
$siteList.add_ToggleClicked([Action[int]]{
    param($i)
    if ($script:Busy) { return }
    $s = $script:Sites[$i]
    $s.Enabled = -not $s.Enabled
    Save-Sites
    if ($s.Enabled) { $script:State[$s.Name] = 'pending' } else { $script:State.Remove($s.Name) }
    Update-List
    $what = if ($s.Enabled) { "Switched on $($s.Name)" } else { "Switched off $($s.Name)" }
    Write-Log $what
    Invoke-Safely { Invoke-Apply } $what
})

$btnSecure.Add_Click({ if (-not $script:Busy) { Invoke-Secure } })
$btnNew.Add_Click({
    $script:Sel = -1; $siteList.SelectedIndex = -1; $siteList.Invalidate()
    Show-Editor $null
    [void]$txtAddr.Box.Focus()
})
$btnOpen.Add_Click({
    if ($script:Sel -lt 0) { return }
    $url = Get-SiteUrl $script:Sites[$script:Sel]
    # opened as the normal user, not as administrator
    if ($Preview -or -not [QuickCertUI.Browsers]::RunAsUser($url, '')) { Start-Process $url }
    Write-Log "Opened $url"
    Set-Activity ("Opened $url" + (Get-Stamp))
})
$btnRemove.Add_Click({
    if ($script:Sel -lt 0) { return }
    $s = $script:Sites[$script:Sel]
    $answer = [QuickCertUI.RcDialog]::Ask($form, "Remove $($s.Name)?",
        'It leaves the list and the name stops working on this PC. The device itself is not touched.',
        [string[]]@('Remove', 'Cancel'), -1, 0)
    if ($answer -ne 0) { return }
    $wasOn = $s.Enabled
    $script:Sites.RemoveAt($script:Sel); $script:State.Remove($s.Name); $script:Sel = -1
    Save-Sites
    Update-List; Show-Editor $null
    Write-Log "Removed $($s.Name)"
    if ($wasOn) { Invoke-Safely { Invoke-Apply } "Removed $($s.Name)" }
    else { Set-Activity ("Removed $($s.Name)" + (Get-Stamp)) }
})
$btnFind.Add_Click({
    if ($script:Busy) { return }
    Set-Busy $true
    try {
        $script:Found = @(Find-Devices)
        $n = $script:Found.Count
        if ($n) { Write-Log ("Found $n device(s) with a web page: " + (($script:Found | ForEach-Object { "$(Get-DeviceLabel $_) ($($_.Ip):$($_.Port))" }) -join ', ')) }
        else { Write-Log 'Found no new devices with a web page.' }
    } catch {
        $script:Found = @(); Write-Log "ERROR $($_.Exception.Message)"
    } finally { Set-Busy $false }
    if ($script:Sel -ge 0) { $script:Sel = -1; $siteList.SelectedIndex = -1; $siteList.Invalidate(); Show-Editor $null }
    Show-Chips
    $n = $script:Found.Count
    if ($n) { Set-Activity ("Found $n device$(if ($n -gt 1) { 's' }): pick one above the address" + (Get-Stamp)) }
    else { Set-Activity ('No new devices found' + (Get-Stamp)) }
})
$btnClear.Add_Click({ $txtLog.Clear() })

$btnSet.Add_Click({
    $pt = New-Object System.Drawing.Point(($btnAbout.Right - $menu.PreferredSize.Width), ($btnSet.Bottom + (S 4)))
    $menu.Show($header, $pt)
})
$menu.add_Opening({ $script:Loading = $true; $miAuto.Checked = [bool]$script:AutoStart; $script:Loading = $false })
$miAuto.add_CheckedChanged({
    if ($script:Loading) { return }
    $script:AutoStart = $miAuto.Checked
    Save-Settings
    $what = if ($script:AutoStart) { 'Start with Windows: on' } else { 'Start with Windows: off' }
    Write-Log $what
    if (Get-CaddyProcess) {
        Invoke-Safely {
            Stop-Proxy
            Start-Proxy $script:AutoStart
            if (-not (Wait-Until { Test-ProxyReady @($script:Sites | Where-Object { $_.Enabled }) } 20)) {
                throw "The proxy did not start again.`r`n`r`n$(Get-ProxyProblem)`r`n`r`nPress Secure to try again."
            }
        } $what
    } else { Update-All; Set-Activity ($what + (Get-Stamp)) }
})
$miUndo.add_Click({
    $answer = [QuickCertUI.RcDialog]::Ask($form, 'Undo everything?',
        'This removes the names from the hosts file, stops the proxy, and removes the certificate and its authority from Windows and the browsers. Your site list is kept.',
        [string[]]@('Undo everything', 'Cancel'), -1, 0)
    if ($answer -eq 0) { Invoke-Safely { Invoke-Undo } 'Everything undone' }
})
$btnAbout.Add_Click({
    $title = if ($script:LogoImage) { '' } else { 'QuickCert' }
    [void][QuickCertUI.RcDialog]::Ask($form, $title, "Version 1.0`r`n$Copyright", [string[]]@('Close'), -1, -1, $script:LogoImage,
        'Certified in a snap', 'Built with Caddy (Apache 2.0) and Go (BSD). Logo font: Chakra Petch (SIL Open Font License).')
})
$sbar.add_SegmentClicked([Action[string, System.Drawing.Rectangle]]{
    param($key, $r)
    $tip.ShowAt($script:SegDetail[$key], $sbar, (New-Object System.Drawing.Point($r.X, -(S 40))), 6000)
})

# ------------------------------------------------------------------ start
Trace-Step 'window built; reading the sites'
Read-Sites
Trace-Step 'reading the settings'
$script:AutoStart = Read-Settings
Trace-Step 'reading the status'
Update-All
Trace-Step 'status read'
Show-Editor $null
Write-Log "Ready. Data folder: $Root"
if ($script:Sites.Count) { Set-Activity 'Ready' } else { Set-Activity 'Add your first site to get started' }

# check the sites that are on once the window is showing
$startTimer = New-Object System.Windows.Forms.Timer
$startTimer.Interval = 400
$startTimer.Add_Tick({
    $startTimer.Stop()
    $active = @($script:Sites | Where-Object { $_.Enabled })
    if ($script:ProxyUp -and $active.Count) {
        Set-Busy $true
        try { Test-ActiveSites 4000 } catch { }
        finally { Set-Busy $false }
        Update-All
        $ok = @($active | Where-Object { $script:State[$_.Name] -eq 'ok' }).Count
        Set-Activity ("Checked $($active.Count) site$(if ($active.Count -gt 1) { 's' }): $ok working" + (Get-Stamp))
    }
})
$form.Add_Shown({ [QuickCertUI.Native]::Reveal($form.Handle); Trace-Step 'window shown'; $script:Shown = $true; $startTimer.Start(); [void]$txtAddr.Box.Focus() })
Trace-Step 'showing the window'

[void]$form.ShowDialog()
