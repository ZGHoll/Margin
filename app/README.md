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

It reads nothing but Margin's own saved file and writes nothing but Prices.lua and its own state in
`%APPDATA%\Margin Tools`.

## Build and test

```
cd app
go test ./...
go build -trimpath -ldflags "-H windowsgui" -o MarginTools.exe .   # (not -s -w: stripped Go programs set off more antivirus)
```

`MARGIN_REAL_FILE=<a saved MarginScanner.lua>` adds a real file to the trim comparison; `MARGIN_REAL_PRICES=<an
addon-prices.lua>` checks a real price file. Tests never touch the real site, upload service or app state.

## Not done yet

The exe's own icon (go-winres), signing, an installer and auto-update, Mac.
