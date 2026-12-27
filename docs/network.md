# navigation and certificates

the network service runs in the app process. the profile selected at launch
owns site data. switching tabs or using a different interface language
leaves the profile in place.

## a request

the address field resolves text to a navigation or a search. a site can
have its own desktop preference. the identity code in `yk_user_agent.cc`
keeps the user agent and client hints together. page language preferences
come from the system list. the interface language setting only changes
the app's strings.

a subframe navigation passes through the navigation throttle. requests
from the document go through its [resource filter](adblock.md). a blocked
request, a failed connection and a certificate error take different paths.
look at the final URL and the frame that made the request before changing
a site rule.

## certificate errors

the engine uses the Chromium root store. the renderer builds the error
document in `yk_error_page.mm`. the browser handles the page's certificate
actions and asks `YKStore` for the host decision. strict enforcement
prevents an exception even when a matching decision exists.

an exception bypasses a trust failure for its scope. inspect the host,
clock and certificate first. a saved exception can affect later visits.
remove it in site settings when it is no longer needed. a redirect to
another site needs its own trust decision.

## response buffers

on armv7 the producer and reader can wrap a shared buffer several times
during one response. a final byte beyond a buffer boundary catches errors
that a round number hides. the [response test](testing.md#armv7-response-buffers)
checks each byte across concurrent requests.
