// Earth Now for Windows (issue 10): the same renderer as on the Mac (web/index.html), shown in a
// WebView2 that sits behind the desktop icons.
//
// PROTOTYPE. What it does: one window on the primary screen, placed behind the icons; a tray icon
// with Quit. What it does not do yet: settings, several screens, start at sign-in, updates,
// today's images of the Sun and the Ultra detail pack.
using System.Runtime.InteropServices;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace EarthNow;

static class Program
{
    [STAThread]
    static void Main()
    {
        using var single = new Mutex(true, "io.github.hensobo.earthnow", out bool first);
        if (!first) return;   // already running
        ApplicationConfiguration.Initialize();
        Application.Run(new Wallpaper());
    }
}

/// One line per event in %LOCALAPPDATA%\Earth Now\log.txt, to see afterwards what happened on a PC
/// nobody was watching. Nothing of the user's settings goes in here.
static class Log
{
    static readonly string Dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Earth Now");
    public static string DataDir { get { Directory.CreateDirectory(Dir); return Dir; } }
    public static void Line(string text)
    {
        try { File.AppendAllText(Path.Combine(DataDir, "log.txt"), $"{DateTime.Now:yyyy-MM-dd HH:mm:ss.fff} {text}{Environment.NewLine}"); }
        catch { /* a log that cannot be written must not stop the wallpaper */ }
    }
}

/// The window with the renderer. Borderless, not in the taskbar, never activated.
sealed class Wallpaper : Form
{
    readonly WebView2 web = new() { Dock = DockStyle.Fill, DefaultBackgroundColor = Color.Black };
    readonly NotifyIcon tray = new();

    public Wallpaper()
    {
        Text = "Earth Now";
        FormBorderStyle = FormBorderStyle.None;
        ShowInTaskbar = false;
        StartPosition = FormStartPosition.Manual;
        BackColor = Color.Black;
        Bounds = Screen.PrimaryScreen!.Bounds;
        Controls.Add(web);

        var menu = new ContextMenuStrip();
        menu.Items.Add("Quit Earth Now", null, (_, _) => Close());
        tray.Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath) ?? SystemIcons.Application;
        tray.Text = "Earth Now";
        tray.ContextMenuStrip = menu;
        tray.Visible = true;

        Log.Line($"start, version {Application.ProductVersion}, Windows {Environment.OSVersion.Version}, screen {Bounds.Width}x{Bounds.Height}");
    }

    // Never take the focus, never show up in Alt+Tab.
    protected override bool ShowWithoutActivation => true;
    protected override CreateParams CreateParams
    {
        get { var p = base.CreateParams; p.ExStyle |= Native.WS_EX_NOACTIVATE | Native.WS_EX_TOOLWINDOW; return p; }
    }

    protected override async void OnShown(EventArgs e)
    {
        base.OnShown(e);
        Log.Line(Desktop.PutBehindIcons(this) ? "behind the icons" : "no desktop layer found, staying a normal window at the bottom");
        try { await LoadRenderer(); }
        catch (Exception ex) { Log.Line("renderer failed: " + ex.GetType().Name + ": " + ex.Message); }
    }

    async Task LoadRenderer()
    {
        var root = Path.Combine(AppContext.BaseDirectory, "web");
        if (!File.Exists(Path.Combine(root, "index.html"))) { Log.Line("renderer not found next to the program"); return; }
        var env = await CoreWebView2Environment.CreateAsync(null, Path.Combine(Log.DataDir, "WebView2"));
        await web.EnsureCoreWebView2Async(env);
        var core = web.CoreWebView2;
        Log.Line("WebView2 " + env.BrowserVersionString);
        // The renderer's folder as a web address of its own (file:// does not allow ES modules).
        core.SetVirtualHostNameToFolderMapping("app.earthnow", root, CoreWebView2HostResourceAccessKind.Allow);
        core.Settings.AreDefaultContextMenusEnabled = false;
        core.Settings.AreDevToolsEnabled = false;
        core.Settings.IsStatusBarEnabled = false;
        core.Settings.IsZoomControlEnabled = false;
        await core.AddScriptToExecuteOnDocumentCreatedAsync("window.__initialConfig = {};");
        core.NavigationCompleted += (_, a) => Log.Line(a.IsSuccess ? "page loaded" : "page failed: " + a.WebErrorStatus);
        core.ProcessFailed += (_, a) => Log.Line("web process ended: " + a.ProcessFailedKind);
        core.Navigate("https://app.earthnow/index.html");
        _ = ReportFrames();
    }

    /// After ten seconds: how many frames the page drew in two seconds (same check as the Mac screen saver).
    async Task ReportFrames()
    {
        await Task.Delay(10000);
        try
        {
            // ExecuteScriptAsync does not wait for promises: start a counter in the page, read it two seconds later.
            await web.CoreWebView2.ExecuteScriptAsync(
                "window.__frames = 0; (function f() { window.__frames++; requestAnimationFrame(f); })();");
            await Task.Delay(2000);
            var n = await web.CoreWebView2.ExecuteScriptAsync("window.__frames");
            var gl = await web.CoreWebView2.ExecuteScriptAsync(
                "(() => { try { const c = document.createElement('canvas').getContext('webgl2'); const e = c.getExtension('WEBGL_debug_renderer_info'); return e ? c.getParameter(e.UNMASKED_RENDERER_WEBGL) : 'webgl2 without renderer name'; } catch (x) { return 'no webgl2'; } })()");
            Log.Line("graphics: " + gl);
            Log.Line($"after 10 s: {n} frames in 2 s");
        }
        catch (Exception ex) { Log.Line("frame count failed: " + ex.Message); }
    }

    protected override void OnFormClosed(FormClosedEventArgs e)
    {
        tray.Visible = false;
        tray.Dispose();
        Log.Line("quit");
        base.OnFormClosed(e);
    }
}

/// Puts a window between the desktop picture and the desktop icons.
/// Windows has no public call for this. The known way: ask Progman (the desktop's owner) with the
/// message 0x052C to create the layer it uses for animated backgrounds, a window of class WorkerW,
/// and make our window a child of it. Where that layer sits changed with Windows 11 24H2:
///  - before: a top-level WorkerW right after the WorkerW that holds the icons (SHELLDLL_DefView)
///  - since:  a WorkerW that is a child of Progman itself
/// Both are tried. Without either the window simply stays at the bottom of the window stack.
static class Desktop
{
    public static bool PutBehindIcons(Form form)
    {
        var progman = Native.FindWindow("Progman", null);
        if (progman == IntPtr.Zero) { Log.Line("Progman not found"); return SendToBottom(form); }
        Native.SendMessageTimeout(progman, 0x052C, (IntPtr)0xD, (IntPtr)1, 0, 1000, out _);

        IntPtr layer = IntPtr.Zero;
        Native.EnumWindows((top, _) =>
        {
            if (Native.FindWindowEx(top, IntPtr.Zero, "SHELLDLL_DefView", null) != IntPtr.Zero)
                layer = Native.FindWindowEx(IntPtr.Zero, top, "WorkerW", null);
            return true;
        }, IntPtr.Zero);
        string how = "top-level WorkerW";
        if (layer == IntPtr.Zero) { layer = Native.FindWindowEx(progman, IntPtr.Zero, "WorkerW", null); how = "WorkerW inside Progman"; }
        if (layer == IntPtr.Zero) { Log.Line("no WorkerW layer"); return SendToBottom(form); }
        Log.Line("desktop layer: " + how);

        Native.SetParent(form.Handle, layer);
        // As a child the window is placed in the layer's coordinates, which start at the top left of all screens.
        var all = SystemInformation.VirtualScreen;
        var b = Screen.PrimaryScreen!.Bounds;
        Native.SetWindowPos(form.Handle, IntPtr.Zero, b.X - all.X, b.Y - all.Y, b.Width, b.Height, Native.SWP_NOACTIVATE | Native.SWP_SHOWWINDOW);
        return true;
    }

    static bool SendToBottom(Form form)
    {
        Native.SetWindowPos(form.Handle, Native.HWND_BOTTOM, 0, 0, 0, 0, Native.SWP_NOMOVE | Native.SWP_NOSIZE | Native.SWP_NOACTIVATE);
        return false;
    }
}

static class Native
{
    public const int WS_EX_TOOLWINDOW = 0x80, WS_EX_NOACTIVATE = 0x08000000;
    public const uint SWP_NOSIZE = 0x1, SWP_NOMOVE = 0x2, SWP_NOACTIVATE = 0x10, SWP_SHOWWINDOW = 0x40;
    public static readonly IntPtr HWND_BOTTOM = new(1);
    public delegate bool EnumWindowsProc(IntPtr hwnd, IntPtr lParam);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string? cls, string? title);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string? cls, string? title);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc proc, IntPtr lParam);
    [DllImport("user32.dll")] public static extern IntPtr SetParent(IntPtr child, IntPtr parent);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hwnd, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] public static extern IntPtr SendMessageTimeout(IntPtr hwnd, uint msg, IntPtr wParam, IntPtr lParam, uint flags, uint timeout, out IntPtr result);
}
