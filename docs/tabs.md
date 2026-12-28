# tabs

a tab and its live page have different lifetimes. `YKBrowserController`
owns the ordered list and the selection. a tab can keep a title and an
address while its shell is gone. opening the grid needs the list. showing
the page needs the shell.

## from the start page to a document

the start page is a native view. selecting a site or entering an address
hands a navigation to the selected tab. the page observer follows commits,
title changes and loading progress. a redirect can change the address
between the first request and the history entry.

the grid groups regular tabs, anonymous tabs and local groups. searching
filters the visible cards. drag to reorder the unfiltered list. closing a
regular page can put it in Recent tabs. reopening it starts a new navigation.

## previews and discarded pages

a preview request belongs to the tab that asked for it. navigation or a
memory warning can invalidate the request before the image comes back.
regular tabs save a JPEG of up to 64 KiB with their address. opening the grid
restores up to 12 images without loading the pages. anonymous previews stay
in memory. clearing history or cache removes the saved previews.

under [address pressure](memory.md) the controller can discard background
pages. a return to such a tab can load the address again. form contents,
scroll position and script state cannot be recovered from the saved title
and URL alone.

## restore

the session transaction writes the regular tabs, group membership and
selection together. [anonymous tabs](anonymous.md) stay out of the saved
list. selection must refer to the filtered list when the app comes back.
the store clamps an out-of-range selection on read.

to check a change, group two regular pages, select an anonymous one between
them and relaunch. check the regular order, group and selection. then close
a regular tab, reopen it from Recent tabs and repeat after a memory warning.
