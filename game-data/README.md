# game-data

Optional: a Margin Tools saved file (`MarginScanner.lua`) committed here is read by every hourly update and trusted
directly (Suln's own scan). Players' scans don't go here: they upload on margintools.app/upload.html, and a value from
uploads is used once two players agree on it.

Only worth refreshing after a Forever patch (in game: `/margin scan`, then `/reload`). The file is written by WoW to
`C:\World of Warcraft\_forever_\WTF\Account\<ACCOUNT>\SavedVariables\MarginScanner.lua`.
Uploading the same file on the upload page does the same job without a commit.
