# YKWebView

`libyoko.dylib` runs Chromium, Blink and V8 in a UIKit app. the host owns
the window and the application delegate. each view owns one WebContents.
the views share a browser context, cookies and site data. the renderer has
the same access to the process as the host. see [limits](limits.md).

## build and link

use the [engine toolchain](build.md) and build each architecture you ship.

```bash
meow build web-armv7
meow build web-arm64
```

each target writes to `build/lib/web/<arch>/`. add that directory to the
header and library search paths and link with `-lyoko -framework UIKit`.
put `libyoko.dylib` in the host's `Frameworks/`, add
`-Wl,-rpath,@executable_path/Frameworks` and sign the library with the app.
the host must allow embedded dynamic libraries. copy `icudtl.dat`,
`content_shell.pak` and any `snapshot_blob.bin` to the root of the app
bundle. keep the library and its data from the same build.

the [C archive](core.md) is a separate target for callers that only need
the portable rules and storage.

## open a page

call `[YKWebView startEngine]` on the main thread after UIKit launches.
it returns `NO` if either data file is missing or startup fails. the
engine runs until process exit. use the main thread for all view methods.

```objc
#import "YKWebView.h"

static BOOL OpenPage(UIView *parent, NSURL *url) {
    if (![YKWebView startEngine])
        return NO;
    YKWebView *page = [[YKWebView alloc] initWithFrame:parent.bounds];
    page.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                            UIViewAutoresizingFlexibleHeight;
    BOOL started = [page loadURL:url];
    if (started)
        [parent addSubview:page];
    [page release];
    return started;
}
```

this example uses manual reference counting. `loadURL:` accepts HTTP and
HTTPS. a true result means the navigation started. use `canGoBack`,
`goBack`, `canGoForward`, `goForward`, `reload` and `stopLoading` for
navigation. removing the view and releasing the last reference closes the
page. the embedded engine uses the interpreter and opens no browser window.
it shares the process command line and uses the host's [data paths](data.md).
