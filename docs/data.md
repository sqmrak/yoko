# data on disk

`yk_startup.cc` chooses the directory before starting content and exports it
as `YOKO_DATA`. use the executable path and the process home to find it.

| executable path begins with | data directory |
| --- | --- |
| `/Applications/`, `/var/jb/Applications/` or `/var/stash/Applications/` | `$HOME/Library/Yoko` |
| other paths with a home | `$HOME/Documents/Yoko` |
| no home | `/tmp/yoko` |

the shell reads the exported path. the separate cache root is
`$HOME/Library/Caches/com.sqmrak.yoko`, or `/tmp/yoko/cache` without a home.
[downloads](downloads.md) have their own directory.

## what survives a launch

- `yoko.sqlite3` holds history, bookmarks, recently closed pages, tabs,
  metadata and site choices. `yk_store.c` owns the schema and migrations
- `profile/` is the Chromium user data directory. cookies and page storage
  follow the profile. removing a history row leaves those stores alone
- `jitless`, `jit-starting` and `nogpu` affect the [next launch](javascript.md)
- `yoko.log` and three older logs rotate at startup. see [debugging](debug.md)

the shell can keep working with an in-memory store after a disk open
failure. check `storageAvailable` before relying on changes across launches.
a list drawn from memory only tells you what this process can see.

## looking at a session

use a consistent SQLite backup or close the app before copying the database.
a copy of the main file taken during a write can miss the last transaction.
on a local copy, inspect the counts without printing anyone's addresses.

```bash
sqlite3 -readonly yoko.sqlite3 'pragma quick_check'
sqlite3 -readonly yoko.sqlite3 'select count(*) from tabs'
sqlite3 -readonly yoko.sqlite3 'select count(*) from history'
```

the selected position belongs to the saved list. see [tabs](tabs.md) for
what happens when some open tabs are left out.
