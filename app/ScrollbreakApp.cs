using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Windows.Forms;

[assembly: AssemblyTitle("scrollbreak")]

public static class ConfigFile
{
    // Inside a JSON text value the quotes are escaped, so this only matches a real key.
    static readonly Regex Key = new Regex("(?<!\\\\)\"enabled\"(\\s*:\\s*)(true|false)");

    public static bool IsEnabled(string path)
    {
        var match = Key.Match(Read(path));
        return !match.Success || match.Groups[2].Value == "true";
    }

    public static void SetEnabled(string path, bool value)
    {
        var text = Read(path);
        var word = value ? "true" : "false";
        var changed = Key.IsMatch(text)
            ? Key.Replace(text, m => "\"enabled\"" + m.Groups[1].Value + word, 1)
            : new Regex("\\{").Replace(text, "{\"enabled\": " + word + ", ", 1);
        File.WriteAllText(path, changed);
    }

    static string Read(string path)
    {
        var text = File.ReadAllText(path);
        if (!IsBalanced(text)) throw new InvalidDataException("config.json is not valid JSON. Fix it, then try again.");
        return text;
    }

    // Enough to catch a half-saved or broken file before writing to it.
    static bool IsBalanced(string text)
    {
        var bare = Regex.Replace(text, "\"(\\\\.|[^\"\\\\])*\"", "").Trim();
        if (!bare.StartsWith("{") || !bare.EndsWith("}") || bare.Contains("\"")) return false;
        int braces = 0, brackets = 0;
        foreach (var c in bare)
        {
            if (c == '{') braces++; else if (c == '}') braces--;
            else if (c == '[') brackets++; else if (c == ']') brackets--;
            if (braces < 0 || brackets < 0) return false;
        }
        return braces == 0 && brackets == 0;
    }
}

public class MainForm : Form
{
    readonly string folder = AppDomain.CurrentDomain.BaseDirectory;
    readonly Button button = new Button();
    bool enabled, broken;

    string ConfigPath { get { return Path.Combine(folder, "config.json"); } }

    public MainForm()
    {
        Text = "scrollbreak";
        AutoScaleMode = AutoScaleMode.Dpi;
        ClientSize = new Size(260, 130);
        FormBorderStyle = FormBorderStyle.FixedSingle;
        MaximizeBox = false;
        StartPosition = FormStartPosition.CenterScreen;

        button.Dock = DockStyle.Fill;
        button.FlatStyle = FlatStyle.Flat;
        button.FlatAppearance.BorderSize = 0;
        button.Font = new Font("Segoe UI", 28, FontStyle.Bold);
        button.ForeColor = Color.White;
        button.Click += (s, e) => Toggle();
        Controls.Add(button);

        // The file may have been edited by hand since the last look.
        Activated += (s, e) => Reload();
        Reload();
    }

    void Reload()
    {
        try { enabled = ConfigFile.IsEnabled(ConfigPath); broken = false; }
        catch (Exception) { broken = true; button.Text = "Hide"; button.BackColor = Color.Firebrick; return; }
        button.Text = enabled ? "ON" : "OFF";
        button.AccessibleName = enabled ? "scrollbreak is on. Press to turn off." : "scrollbreak is off. Press to turn on.";
        button.BackColor = enabled ? Color.FromArgb(22, 130, 70) : Color.FromArgb(95, 95, 100);
    }

    void Toggle()
    {
        try
        {
            if (broken) HideWindow();   // the window must never be stuck on screen
            ConfigFile.SetEnabled(ConfigPath, !enabled);
            Reload();
            if (!enabled) HideWindow();
        }
        catch (Exception e)
        {
            Reload();
            MessageBox.Show(this, e.Message, Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
        }
    }

    void HideWindow()
    {
        var script = Path.Combine(folder, "window.ps1");
        Process.Start(new ProcessStartInfo("powershell.exe",
            "-NoProfile -ExecutionPolicy Bypass -File \"" + script + "\" -Action hide -Force")
            { UseShellExecute = false, CreateNoWindow = true });
    }
}

public static class Program
{
    [DllImport("user32.dll")] static extern bool SetProcessDPIAware();

    [STAThread]
    public static void Main()
    {
        SetProcessDPIAware();   // sharp text on scaled displays
        Application.EnableVisualStyles();
        Application.Run(new MainForm());
    }
}
