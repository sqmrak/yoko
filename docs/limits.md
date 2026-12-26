# limits

these are the bounds and the gaps of this tree. the numbers are in the owning headers.

## storage

- history: 4096 pages, oldest evicted
- bookmarks: 1024, a new bookmark is refused at the limit
- recently closed tabs: 10, oldest evicted
- tab snapshots: 64, a new tab is refused at the limit
- a stored URL is at most 8191 bytes, a title 511. a title is cut on a UTF-8 boundary
- the database is one SQLite file in the application data directory. the store falls back to
  memory if it cannot open the file, and reports `storageAvailable = NO`
- the tab selection is clamped on read. an old database with more than 64 tabs is reported

## engine

- Chromium 150 and its Blink and V8 are the page engine. pages run locally
- the browser, renderer, network service and GPU process state run in one process
- arm64 tests MAP_JIT at launch. armv7 tests executable mappings and permission
  changes before trying a fixed MAP_JIT region. failed probes select `--jitless`
- an interrupted JIT startup before the main V8 isolate is ready leaves
  `jit-starting` in the data directory. the next regular launch renames it to
  `jitless`. enable JIT in settings to try again
- the page's code has no separate security sandbox
- no printing or PDF generation. downloads run in the browser process and stop when iOS
  suspends it. unfinished transfers do not resume after a restart
- no password manager, autofill, synchronization or extensions
- no service-worker disable switch. Chromium's service workers are part of the engine
- the interface has four translations: English, Russian, Japanese and Simplified Chinese. the
  settings row also offers the system language. pages still use the system language list
- tab previews live in memory. a card can lose its preview under address pressure
- the ad blocker filters network requests. its rule engine can parse hiding selectors, but the
  document filter installs no style sheet, so cosmetic rules do not hide elements. the built-in
  lists are a host list and a small pattern set; the browser does not download EasyList or
  EasyPrivacy at run time and has no filter-list update path
- the browser shows no permission dialogs. geolocation, camera, microphone and notifications are
  left to Chromium's content shell permission manager, which does not prompt through our interface
- the context menu is an action sheet for links and selections. it has no image, input or
  frame-specific items
- file upload is delegated to the content shell helper
- the address bar hides on page scroll only when the selected content view is a
  `UIScrollView`
- the browser does not expose Chromium's internal action or capture APIs

## compatibility

- the armv7 package targets iOS 5.0 to 10.x. iOS 11 and later do not run 32-bit binaries
- the arm64 package targets iOS 7.0 and later. the patches for the software and GL paths have
  not been tested on every system in that range
- the regular packages request executable memory. the two interpreter packages
  disable JIT. see [packages](packages.md) for signing and bundle paths
- the compatibility layer forwards to the system implementation when one exists. the fallbacks
  are documented at the functions that need them
