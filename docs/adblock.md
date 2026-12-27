# ad blocking

the built-in host list lives in `yk_blocklist.c`. `yk_filter.c` parses
the pattern rules. `yk_request_filter.cc` publishes the filter once and holds
the enabled flag and site exceptions under a lock. the rule set stays
readable after the lock is released.

## which site owns a choice

the exception follows the page. a resource can come from another host.
the filter receives the resource URL, its host, the page host and the
request type. without a valid HTTP or HTTPS page or a resource host the
request passes this check.

equal hosts settle the first-party question immediately. different hosts
can still belong to the same site. the first match leaves that question
open until a rule returns `YK_FILTER_NEEDS_PARTY`. the second pass asks
the registry list, including private registries, and supplies the result.

## the two paths

the document filter handles resources and socket checks. a navigation
throttle covers subframes. an allowed top-level page and a resource on
that page are different inputs. exercise both paths when adding a rule.

the parser also understands hiding selectors. yoko installs no cosmetic
style sheet. removing a request can leave an empty space in the page.
the built-in lists ship with the application and have no background
subscription service.

## tests

keep host suffix cases in `tests/test_blocklist.c`. put pattern,
exception, resource type and party cases in `tests/test_filter.c`.
include a host with the same final letters but no label boundary.
