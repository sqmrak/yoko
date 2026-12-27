# the portable core

`engine/yoko_ios/core` contains the rules that have to give the same answer
on the build host and in the app. the C headers use lengths and status
values. the shell converts between these values, Objective-C objects and
Chromium types.

## link libyoko

use `core/libyoko.a` and the headers in `core/` from the [prebuilt SDK](webview.md)
or build the archive from source.

run `meow build libyoko` with the iOS toolchain and both SDKs installed.
the universal archive is `build/lib/libyoko.a`. for one architecture run
`meow build yoko-core --slice armv7` or `meow build yoko-core --slice arm64`.
the thin archives live under `build/lib/armv7/` and `build/lib/arm64/`.

add `engine/yoko_ios/core` to the header search path. link the archive after
the caller's objects and add `-lsqlite3` for the store. the C headers also
work in Objective-C and C++. the archive has no UIKit or Chromium objects.

```c
#include <string.h>
#include <yoko.h>

int blocked(const char *url, size_t length) {
    char host[YK_HOST_MAX];
    if (yk_url_host(url, length, host, sizeof(host)) != 0)
        return -1;
    return yk_blocklist_matches(host, strlen(host));
}
```

pass the URL length in bytes without the terminator. this checks the
built-in host list only. use `yk_filter` for custom rules.

## store

`yk_store_open` returns a handle through its output argument. close it with
`yk_store_close`. check the status before using a result. an empty result
and a failed query have different meanings in the interface.

| result | contents | release |
| --- | --- | --- |
| pages | URL, title, time in milliseconds and visit count | `yk_pages_free` |
| tabs | ordered pages, group ids and selection | `yk_tabs_free` |
| site entries | stored decisions by host | `yk_site_entries_free` |

a list owns its strings. copy anything that has to live longer than the list.
the two headers named `yk_store.h` serve different callers. the one in
`core` declares the C API. the one in `shell` declares `YKStore` and the
objects used by the interface.

## other entry points

- `yk_address.h` chooses between a search, an explicit URL and an HTTP
  address. the suggestion and the address field use the same decision
- `yk_url` extracts hosts for the portable rules. the browser uses GURL
  for navigation
- `yk_blocklist` supplies built-in hosts. `yk_filter` matches requests.
  [ad blocking](adblock.md) describes the second pass for third-party rules
- `yk_callback.h` checks sign-in callbacks. keep the caller's state and
  redirect URI together through [sign-in](signin.md)
- `yk_release_newer` returns 1 for a newer tag, 0 for an equal or older
  release and -1 on invalid input
- `yk_jit_start.h` and `yk_performance.h` are C++ headers shared with
  engine code. the host tests exercise them without starting UIKit

## changing a boundary

add the case to the corresponding program in `tests`. for a string limit
count bytes including the terminator and try a multibyte character at the
cut. for the database keep an older file in the test, reopen it and check
both the rows and their order. run `meow test` from the repository root.
