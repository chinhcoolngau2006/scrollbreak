using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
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

// The logo: a pause sign made of two tall video cards, one scrolling past the other.
public static class Mark
{
    public static readonly Color Tile = Color.FromArgb(13, 59, 46);
    public static readonly Color Cream = Color.FromArgb(250, 244, 230);
    public static readonly Color Mint = Color.FromArgb(94, 222, 153);

    // Draws the two cards inside a square. stagger 1 = scrolling, 0 = level.
    public static void DrawCards(Graphics g, RectangleF box, Color left, Color right, float stagger)
    {
        // Whole pixels keep the cards crisp in a 16-pixel icon.
        float s = box.Width;
        float width = Snap(s * 0.22f), gap = Math.Max(1, Snap(s * 0.10f)), height = Snap(s * 0.50f), shift = Snap(s * 0.07f) * stagger;
        float x = box.X + (float)Math.Floor((s - 2 * width - gap) / 2), y = box.Y + (float)Math.Floor((s - height) / 2);
        FillCard(g, left, new RectangleF(x, y + shift, width, height), s * 0.055f);
        FillCard(g, right, new RectangleF(x + width + gap, y - shift, width, height), s * 0.055f);
    }

    public static Bitmap Icon(int size)
    {
        var bitmap = new Bitmap(size, size);
        using (var g = Graphics.FromImage(bitmap))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.PixelOffsetMode = PixelOffsetMode.Half;
            FillCard(g, Tile, new RectangleF(0, 0, size, size), size * 0.22f);
            DrawCards(g, new RectangleF(0, 0, size, size), Cream, Mint, 1);
        }
        return bitmap;
    }

    static float Snap(float value) { return (float)Math.Round(value); }

    static void FillCard(Graphics g, Color color, RectangleF r, float radius)
    {
        float d = Math.Max(1, radius * 2);
        using (var path = new GraphicsPath())
        using (var brush = new SolidBrush(color))
        {
            path.AddArc(r.X, r.Y, d, d, 180, 90);
            path.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            path.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            path.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            path.CloseFigure();
            g.FillPath(brush, path);
        }
    }
}

public enum Look { On, Off, Broken }

public class ToggleButton : Button
{
    Look look;
    bool hover, pressed;

    public ToggleButton()
    {
        SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
        Cursor = Cursors.Hand;
    }

    public Look Look { set { look = value; Invalidate(); } }

    protected override void OnMouseEnter(EventArgs e) { hover = true; Invalidate(); base.OnMouseEnter(e); }
    protected override void OnMouseLeave(EventArgs e) { hover = false; Invalidate(); base.OnMouseLeave(e); }
    protected override void OnMouseDown(MouseEventArgs e) { pressed = true; Invalidate(); base.OnMouseDown(e); }
    protected override void OnMouseUp(MouseEventArgs e) { pressed = false; Invalidate(); base.OnMouseUp(e); }

    public static Color Ground(Look look)
    {
        return look == Look.On ? Mark.Tile : look == Look.Off ? Color.FromArgb(43, 46, 45) : Color.FromArgb(122, 40, 32);
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        var g = e.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.PixelOffsetMode = PixelOffsetMode.Half;
        g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
        var ground = Ground(look);
        g.Clear(pressed ? ControlPaint.Dark(ground, 0.05f) : hover ? Lighten(ground, 10) : ground);

        bool on = look == Look.On;
        var muted = Color.FromArgb(142, 148, 145);
        float mark = Height * 0.94f, centre = Height / 2f;
        var ink = look == Look.Off ? Color.FromArgb(205, 209, 206) : Mark.Cream;
        var size = TextRenderer.MeasureText(g, Text, Font, Size.Empty, TextFormatFlags.NoPadding);
        float cards = mark * 0.54f, space = Height * 0.13f, left = (Width - cards - space - size.Width) / 2f;
        Mark.DrawCards(g, new RectangleF((float)Math.Round(left - (mark - cards) / 2), (float)Math.Round(centre - mark / 2), (float)Math.Round(mark), (float)Math.Round(mark)),
            look == Look.Off ? muted : Mark.Cream, on ? Mark.Mint : look == Look.Off ? muted : Mark.Cream, on ? 1 : 0);
        TextRenderer.DrawText(g, Text, Font, new Point((int)(left + cards + space), (int)(centre - size.Height * 0.55f)), ink, TextFormatFlags.NoPadding);

        if (Focused && ShowFocusCues)
            using (var pen = new Pen(ink, 2)) g.DrawRectangle(pen, 7, 7, Width - 14, Height - 14);
    }

    static Color Lighten(Color c, int by) { return Color.FromArgb(c.R + by, c.G + by, c.B + by); }
}

public class MainForm : Form
{
    readonly string folder = AppDomain.CurrentDomain.BaseDirectory;
    readonly ToggleButton button = new ToggleButton();
    bool enabled, broken;

    string ConfigPath { get { return Path.Combine(folder, "config.json"); } }

    public MainForm()
    {
        Text = "scrollbreak";
        AutoScaleMode = AutoScaleMode.None;
        float scale;
        using (var g = CreateGraphics()) scale = g.DpiX / 96f;
        ClientSize = new Size((int)(300 * scale), (int)(150 * scale));
        FormBorderStyle = FormBorderStyle.FixedSingle;
        MaximizeBox = false;
        StartPosition = FormStartPosition.CenterScreen;

        button.Dock = DockStyle.Fill;
        button.Font = new Font("Segoe UI Semibold", 40);
        button.Click += (s, e) => Toggle();
        Controls.Add(button);
        using (var icon = Assembly.GetExecutingAssembly().GetManifestResourceStream("scrollbreak.ico"))
            if (icon != null) Icon = new Icon(icon);

        // The file may have been edited by hand since the last look.
        Activated += (s, e) => Reload();
        Reload();
    }

    void Reload()
    {
        try { enabled = ConfigFile.IsEnabled(ConfigPath); broken = false; }
        catch (Exception) { broken = true; ShowState("Hide", Look.Broken); return; }
        ShowState(enabled ? "ON" : "OFF", enabled ? Look.On : Look.Off);
        button.AccessibleName = enabled ? "scrollbreak is on. Press to turn off." : "scrollbreak is off. Press to turn on.";
    }

    void ShowState(string text, Look look)
    {
        button.Text = text;
        button.Look = look;
        if (!IsHandleCreated) return;
        // Windows 11 colours the title bar to match. Older versions ignore this.
        int ground = ColorTranslator.ToWin32(ToggleButton.Ground(look)), ink = ColorTranslator.ToWin32(Mark.Cream);
        DwmSetWindowAttribute(Handle, 35, ref ground, 4);
        DwmSetWindowAttribute(Handle, 36, ref ink, 4);
    }

    protected override void OnHandleCreated(EventArgs e) { base.OnHandleCreated(e); Reload(); }

    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int attribute, ref int value, int size);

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
