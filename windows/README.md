# Earth Now for Windows (prototype)

The same renderer as the Mac app (`../web`), shown in a WebView2 behind the desktop icons.
This is a first prototype for [issue 10](https://github.com/Hensobo/earth-now/issues/10), not a release.

What it does: one window on the primary screen behind the icons, and a tray icon with *Quit Earth Now*.
Not yet: settings, several screens, start at sign-in, updates, today's images of the Sun, the Ultra detail pack.

## Build

On Windows with the .NET 8 SDK:

    dotnet publish windows/EarthNow.csproj -c Release -r win-x64 --self-contained -p:PublishSingleFile=true -o build/windows
    xcopy /E /I web build\windows\web

GitHub builds it on every push that touches `windows/` (workflow *Windows*), the result is the artifact
`EarthNow-windows`.

It needs the WebView2 runtime, which comes with Windows 11 and with current Windows 10.
It writes a short log to `%LOCALAPPDATA%\Earth Now\log.txt`.
