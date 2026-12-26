# anonymous tabs

the tab flag is `withoutHistory`. it controls what the browser writes about
a visit. the grid separates these tabs and the interface uses the dark theme.

| action | what remains |
| --- | --- |
| visit a page | no new entry in the history list |
| close the tab | no entry in Recent tabs |
| save the session | the tab is left out |
| add a bookmark | the saved bookmark |
| finish a download | the file in Downloads |
| sign in to a site | the site's cookies in the shared profile |

## what the site sees

both kinds of tab use the same browser context. a site can recognize an
existing session. closing an anonymous tab does not log the regular tabs
out. DNS, requests, local files and diagnostic logs also fall outside the
history flag. the [sign-in tab](signin.md) uses the same cookie store.

## check the boundary

use two fresh addresses and record the final URL of each after redirects.
leave the regular page open. check a database backup with the anonymous
page open, then close it and check a second backup.

```bash
python3 tests/check_tab_history.py yoko.sqlite3 REGULAR_URL ANONYMOUS_URL
```

the second pass catches writes made on close. the script checks browser
records. check cookie sharing separately with a site you control.
