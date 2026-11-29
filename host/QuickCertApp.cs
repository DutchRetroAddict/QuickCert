// QuickCert v1.0 - the window host. Copyright (c) 2026 DutchRetroAddict
//
// Runs QuickCert.ps1 (next to this program) inside its own process, so Windows shows the
// window as "QuickCert" with the QuickCert icon in Task Manager and on the taskbar, instead of
// as Windows PowerShell. It uses the PowerShell that is part of Windows (5.1); build.ps1
// compiles it with the C# compiler that comes with Windows' .NET Framework 4.

using System;
using System.IO;
using System.Management.Automation;
using System.Management.Automation.Runspaces;
using System.Reflection;
using System.Windows.Forms;

[assembly: AssemblyTitle("QuickCert")]
[assembly: AssemblyDescription("QuickCert - trusted local HTTPS names")]
[assembly: AssemblyProduct("QuickCert")]
[assembly: AssemblyCompany("DutchRetroAddict")]
[assembly: AssemblyCopyright("© 2026 DutchRetroAddict")]
[assembly: AssemblyVersion("1.0.0.0")]
[assembly: AssemblyFileVersion("1.0.0.0")]
[assembly: AssemblyInformationalVersion("1.0")]

static class QuickCertApp
{
    [STAThread]
    static int Main(string[] args)
    {
        string script = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "QuickCert.ps1");
        try
        {
            if (!File.Exists(script)) throw new FileNotFoundException("QuickCert.ps1 is missing next to QuickCertApp.exe. Start QuickCert.exe instead.");
            InitialSessionState state = InitialSessionState.CreateDefault();
            state.ExecutionPolicy = Microsoft.PowerShell.ExecutionPolicy.Bypass;   // for this process only
            using (Runspace runspace = RunspaceFactory.CreateRunspace(state))
            {
                // the window runs on this (STA) thread, as Windows Forms needs
                runspace.ThreadOptions = PSThreadOptions.UseCurrentThread;
                runspace.Open();
                using (PowerShell ps = PowerShell.Create())
                {
                    ps.Runspace = runspace;
                    ps.AddCommand(script);
                    // the script's switches: -Preview (no changes), -Uninstall (undo everything, no window)
                    foreach (string a in args)
                        foreach (string name in new string[] { "Preview", "Uninstall" })
                            if (string.Equals(a, "-" + name, StringComparison.OrdinalIgnoreCase)) ps.AddParameter(name);
                    ps.Invoke();
                }
            }
            return 0;
        }
        catch (Exception e)
        {
            MessageBox.Show("QuickCert could not start:\n\n" + e.Message, "QuickCert", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }
}
