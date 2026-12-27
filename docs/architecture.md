# architecture

the app, renderer, network service and GPU share a process. UIKit owns
the browser window. Chromium owns the page and the work behind it. the
shared address space matters most on [armv7](memory.md).

## the tree

- `engine/yoko_ios/core` contains the rule parser, the host list, the SQLite
  store, the URL host parser and the string helpers. the host tests compile it without UIKit.
- `engine/yoko_ios/compat` supplies what iOS 5 lacks: symbols that libSystem,
  CoreFoundation, CoreText, Security and UIKit added later, the emulated thread-local
  destructor order, and the checked compiler helpers. the definitions are hidden and forward
  to a newer system's own implementation when it exists.
- `engine/yoko_ios/shell` is the iOS application. it has the Chromium content client glue,
  the browser controller, the UIKit views, the store bridge and the ad blocker.
- `app` is the bundle metadata, the localization tables and the artwork.
- `patches/ios` is the Chromium port. the series is described in
  [patches/README.md](../patches/README.md).
- `art` holds the icon master and the Material Symbols sources.

## content layer

the engine uses Chromium's content shell in one process. `yk_startup.cc` prepares the data
directory, logs, the JIT probe and the switches before Chromium starts. `yk_application.mm`
starts the content main runner from a `UIApplicationDelegate`. the platform delegate creates
the browser window, attaches each `content::Shell` contents view, reports fullscreen, and forwards
find results.

the browser controller owns the tabs. a tab holds its `content::Shell`, address, title, history
flags, loading state and page progress. under memory pressure a background tab can give up its page
and keep its address and title. the new-tab page, tab grid, menu and
settings are native UIKit, not WebUI.

## state

`YKStore` is the Objective-C face of the C store. it keeps history, bookmarks, closed tabs, tab
snapshots, site choices and the start marker in one SQLite file. the database is created in the
application data directory with mode 0600 and is opened with a mutex. the store returns a
defined error and the interface says when a write failed.

settings that pages ask for (JavaScript, images, pop-ups, the default site version) are read by
the Chromium browser client. per-host choices (ads, desktop version, certificate exceptions)
are rows in the same database. the ad blocker keeps its enable flag and allowed sites in
process memory and uses the same immutable rule set for every request.

## page code

Blink and V8 run in the same process. the built-in blocker installs a subresource filter in each
new document and a navigation throttle for subframes. the error page is generated in the
renderer and its certificate buttons report to the browser through a console message on an
error document only.

the mobile user agent and client hints describe the same platform. a per-site desktop choice changes the navigation override. the system language
list becomes `Accept-Language` and the renderer's language list.

## old systems

the armv7 slice compiles against a current set of headers, links for iOS 5 and runs on iOS 5 to
10. the arm64 slice links for iOS 7. calls that arrived after the link floor are either provided
by `compat` or guarded by a class, selector, function address or measured behavior. version
numbers are not used for capabilities that can be tested.

the data path, the window layout, the address field and the text drawing use frames and
autoresizing masks. the interface uses no UIStackView, UIScene, UIAlertController, SF Symbols or
constraint anchors.

## security

certificate chains are checked against Chromium's root store, not the system's old trust store.
a certificate exception is an explicit, narrow bypass for a host or its registrable domain; it
does not apply to a strict enforcement failure. the browser is one process, so a page and the
browser share an address space. that is a real reduction against a multi-process browser, and
the renderer has no separate process sandbox.
