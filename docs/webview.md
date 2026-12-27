# YKWebView

`libyoko.dylib` runs Chromium, Blink and V8 in a UIKit app. the host owns
the window and the application delegate. each view owns one WebContents.
the views share a browser context, cookies and site data. the renderer has
the same access to the process as the host. see [limits](limits.md).

## use the prebuilt SDK

[download the 1.2.0 SDK](https://github.com/sqmrak/yoko/releases/download/v1.2.0-stable/Yoko-v1.2.0-stable-sdk.zip) and unzip it.
`Yoko/libyoko.dylib` contains armv7 and arm64. use the `Yoko` directory
for the header and library search paths and link with `-lyoko -framework UIKit`.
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

## build from source

to change the engine, use the [engine toolchain](build.md) and run
`meow build web-armv7 web-arm64`. each target writes the header, library
and data to `build/lib/web/<arch>/`.
