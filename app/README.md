# Margin Tools app (early, 12/20/2026)

A tray icon for Windows that does the work outside the game, for Zach's PC and a few friends for now:

- **Prices:** every 30 minutes it checks margintools.app/addon-prices.lua (the addon's Prices.lua, published by the
  hourly update from `addon/prices_lua.py`) and puts a newer one in `Interface\AddOns\MarginScanner\Prices.lua`.
  The game reads it on the next /reload. A file that isn't whole, is over 3 days old or is for 1.9 when the addon
  is 1.8 is never written.
- **Uploads:** it watches each account's `WTF\Account\*\SavedVariables\MarginScanner.lua` and, when the game saves
  it, sends it trimmed exactly as the site's auto sync does (`trim.go` is a port of `trimFile` in `site/sync.js`;
  `trim_test.go` checks the two give the same bytes). At most once an hour per account; "too soon" or no connection
  tries again in 10 minutes.
- One window (WebView2, `ui.html`), built when opened and destroyed when closed. Mockups: `mockups/`.

- **A newer version:** at start and every 6 hours it reads margintools.app/app.json
  (`{"version":"0.1.7","url":"https://...","note":"one short line"}`) and, when that version is newer, shows one line at
  the bottom of the window with a link. The link opens only https pages on margintools.app, drive.google.com or
  github.com. Nothing is downloaded or run. No file there: no line.
- When it can't start (no WebView2, a refused window, a folder it can't write in, a crash), a message box says why
  (`fatal.go`).

It reads nothing but Margin's own saved file and writes nothing but Prices.lua, its own state in
`%APPDATA%\Margin Tools` (the window's browser files go to `%LOCALAPPDATA%\Margin Tools` when that one can't be
written) and, with Start with Windows on, its line in the registry's Run list.

It needs 64-bit Windows 10 or 11 and Microsoft Edge WebView2 Runtime (part of Windows 11).

## Build and test

```
cd app
go vet ./...
go test ./...
go build -trimpath -ldflags "-H windowsgui" -o MarginTools.exe .   # (not -s -w: stripped Go programs set off more antivirus)
```

`MARGIN_REAL_FILE=<a saved MarginScanner.lua>` adds a real file to the trim comparison; `MARGIN_REAL_PRICES=<an
addon-prices.lua>` checks a real price file. Tests never touch the real site, upload service or app state, and never open a real window or message box.

The exe's icon (`assets/app.ico`) and version details come from the `rsrc_windows_*.syso` files, which any `go build`
picks up. After changing `appVersion` or the icon, run `go run ./winres/make` and commit them; a test fails until then.
Their words are in `winres/winres.go`.

The window's fonts (Cinzel, and Inter from `addon/MarginScanner/Fonts`) are inside `ui.html`.

## Not done yet

Signing, an installer, installing updates by itself, Mac.
