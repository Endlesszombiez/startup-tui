using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;

internal static class Program
{
    private static int Main(string[] args)
    {
        string mode = "";
        if (args.Length > 1)
        {
            Console.Error.WriteLine("Use startup-tui --help for available options.");
            return 2;
        }
        if (args.Length == 1)
        {
            switch (args[0].ToLowerInvariant())
            {
                case "--version":
                    Console.WriteLine(Assembly.GetExecutingAssembly().GetName().Version.ToString(3));
                    return 0;
                case "--help":
                case "-h":
                    Console.WriteLine("startup-tui - Windows startup program manager");
                    Console.WriteLine("Usage: startup-tui [--list | --json | --version | --help]");
                    Console.WriteLine("No arguments opens the interactive TUI. All-user changes require administrator access.");
                    return 0;
                case "--list":
                case "-list":
                    mode = " -List";
                    break;
                case "--json":
                case "-json":
                    mode = " -Json";
                    break;
                default:
                    Console.Error.WriteLine("Unknown option. Use startup-tui --help.");
                    return 2;
            }
        }

        string root = AppDomain.CurrentDomain.BaseDirectory;
        string script = Path.Combine(root, "StartupManager.ps1");
        if (!File.Exists(script) || !File.Exists(Path.Combine(root, "StartupManager.psm1")))
        {
            Console.Error.WriteLine("Application files are missing. Extract the complete release ZIP or reinstall startup-tui.");
            return 1;
        }

        // Use the Windows-supplied executable, never a powershell.exe found on PATH.
        string powershell = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
        var start = new ProcessStartInfo
        {
            FileName = powershell,
            // The policy applies only to this child process. Machine policy still takes precedence.
            // Only fixed options are forwarded. A Windows filename cannot contain a double quote.
            Arguments = "-NoLogo -NoProfile -ExecutionPolicy Bypass -File \"" + script + "\"" + mode,
            UseShellExecute = false,
            WorkingDirectory = root
        };
        try
        {
            // The child shares the console and receives Ctrl+C itself.
            Console.CancelKeyPress += delegate(object sender, ConsoleCancelEventArgs e) { e.Cancel = true; };
            using (Process child = Process.Start(start))
            {
                child.WaitForExit();
                return child.ExitCode;
            }
        }
        catch (Exception error)
        {
            Console.Error.WriteLine("Unable to start Windows PowerShell: " + error.Message);
            return 1;
        }
    }
}
