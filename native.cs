using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

public static class ScrollbreakNative
{
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [StructLayout(LayoutKind.Sequential)] struct LastInput { public uint Size; public uint Time; }

    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p, IntPtr l);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int command);
    [DllImport("user32.dll")] static extern void SwitchToThisWindow(IntPtr h, bool altTab);
    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LastInput info);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, uint message, IntPtr w, IntPtr l);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int max);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowTextLength(IntPtr h);

    // Browser windows of one process, hidden ones included. Helper windows have no title.
    public static IntPtr[] FindWindows(uint pid)
    {
        var found = new List<IntPtr>();
        EnumWindows((h, l) =>
        {
            if (ProcessOf(h) == pid && GetWindowTextLength(h) > 0)
            {
                var name = new StringBuilder(64);
                GetClassName(h, name, name.Capacity);
                if (name.ToString() == "Chrome_WidgetWin_1") found.Add(h);
            }
            return true;
        }, IntPtr.Zero);
        return found.ToArray();
    }

    public static uint ProcessOf(IntPtr h) { uint pid; GetWindowThreadProcessId(h, out pid); return pid; }
    public static bool IsVisible(IntPtr h) { return IsWindowVisible(h); }
    public static IntPtr Front() { return GetForegroundWindow(); }
    public static void Show(IntPtr h, int command) { ShowWindow(h, command); }
    public static void Close(IntPtr h) { PostMessage(h, 0x0010, IntPtr.Zero, IntPtr.Zero); }

    // SetForegroundWindow is refused for background processes; this call is not.
    public static void Switch(IntPtr h) { SwitchToThisWindow(h, true); }

    public static double IdleSeconds()
    {
        var info = new LastInput { Size = (uint)Marshal.SizeOf(typeof(LastInput)) };
        GetLastInputInfo(ref info);
        return unchecked((uint)Environment.TickCount - info.Time) / 1000.0;
    }
}
