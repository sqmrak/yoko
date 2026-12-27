# contributors

start with the smallest part that owns the change. editing a button needs
the shell and a bundle. changing how a URL is stored usually needs only a
host compiler and SQLite. the two paths meet in the same executable.

## the tree

- `engine/yoko_ios/core` holds the store, URL and filter parsers, sign-in
  callback checks, release comparison and startup rules
- `engine/yoko_ios/shell` connects UIKit to content. start at
  `yk_application.mm` for launch, `yk_shell_window.mm` for a page and
  `yk_browser_controller.mm` for a tab
- `engine/yoko_ios/compat` supplies missing runtime entry points.
  `engine/yoko_ios/BUILD.gn` decides which objects reach the executable
- `args` holds the GN inputs for each slice. `patches/ios` holds changes to
  files that come with the source archive
- `app` holds bundle metadata, signing rights, translations and launch resources.
  `art` holds the icon, glyphs, provider marks and branding
- `tools/engine` prepares the tree and the bundles. `tools/checks` checks
  the inputs. `packaging/DEBIAN` holds the control files and install scripts
- `tests` holds host programs and pages to open in the app. `meow.toml`
  names the inputs, outputs and commands

## first build

read [build](docs/build.md) before fetching the engine. SQLite development
headers, a C and C++ compiler and Python cover the host checks. the app
needs the cross toolchain, link SDKs, signing tools and space for both
the extracted source and the object tree.

```bash
meow list
meow test
meow plan yoko-armv7
meow build yoko-armv7 yoko-armv7-ipa
```

one slice is enough to work on a screen. before changing an ABI, a weak
import or a signing rule, check the other slice too. the [package guide](docs/packages.md)
covers the two deployment targets and the universal executable.

## libyoko

[YKWebView](docs/webview.md) enters Chromium from the host app. keep
`main` and the app delegate in the executable. `yk_startup.cc` prepares
the switches for both entry points. build `web-armv7` and `web-arm64`
when changing the view or its link inputs. check that the host keeps its
own key window and that removing one view leaves the other page alive.

`meow build libyoko` archives the C files in `engine/yoko_ios/core`.
the browser compiles the same files through the `core` source set in
`engine/yoko_ios/BUILD.gn`. list new sources there too. keep the public C
headers in `core/yoko.h` usable without Chromium or UIKit.

run `meow test` for host coverage. link a caller against both slices of
[libyoko](docs/core.md) when changing the public interface. the store
test includes the public header and needs SQLite.

## follow one change

### a setting

start at the row in `yk_settings.mm`. decide whether the value belongs to
a site, the profile or the next process. a per-site exception goes through
`YKStore`. a startup switch belongs in `yk_startup.cc`. a live change needs to
reach the open page. check the old value, a change, a reload and a fresh
launch. an unchecked write can make a switch lie after relaunch.

### a string or a picture

use an existing key where it means the same thing. change all four tables
under `app/l10n` together. keep format arguments in step with the call.
the staging script writes the tables with a byte order mark for ios 5 and 6.
check the longest label in the narrow layout and after rotation.

the icon master, toolbar vectors and launch artwork have separate consumers.
a new bundled file needs a meow input, a staging rule and a check in
`tests/test_ui_resources.py`. check the staged name at each scale. keep local
fonts and generated bundles out of git.

### a page feature

follow the navigation into the selected shell and back through the page
observer. a callback can arrive after a tab changed, closed or gave up its
page. match the original request before applying the result. keep UIKit on
the main thread. the shell uses manual reference counting. pair each
observer, copied block, retained view and timer with its teardown.

### an engine change

keep embedder code in the overlay. for a change inside Chromium follow
[the patch workflow](docs/chromium.md). explain the old runtime failure,
the condition that selects the fallback and what happens on newer systems.
a header in the engine can reach thousands of objects. inspect the Ninja
plan before widening a shared interface.

## before sending a change

- give a portable rule a host case at the failing boundary and one on each
  side. for saved data, close the store and read it back from disk
- run `meow test`. for page behavior use the relevant [test page](docs/testing.md).
  include the OS, slice, package type and steps to reproduce a regression
- check `git diff --check` and `git status --short`. keep logs, profiles,
  signing material, device data and build products local
- use a short lowercase subject. keep a fix, its regression case and the
  explanation of the behavior together

a crash report needs the matching executable UUID, the image load address
and the failing thread. remove private URLs, account data and sign-in
parameters before sharing a log. see [debugging](docs/debug.md).
