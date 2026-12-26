# yoko sign-in

the caller registers a private callback scheme and starts an OAuth authorization code
request with PKCE S256. keep the verifier in the calling app. generate a fresh random
state for each request and verify it before exchanging the code.

```
yoko-auth://start?url=<authorization-url>&callback=<redirect-uri>&state=<state>
```

percent-encode each value separately. the link accepts exactly these three fields
and allows up to 8192 characters. the HTTPS authorization URL must include
`client_id`, `response_type=code`, `code_challenge_method=S256`, a 43-character
base64url `code_challenge`, and the same `redirect_uri` and `state` as the outer link.
use 16 to 128 unpadded base64url characters for state.

use a lowercase reverse DNS scheme such as `org.example.reader:/oauth`.
the callback must have a path or host and cannot include a query or fragment.
the reply appends `?code=<code>&state=<state>` on success or
`?error=access_denied&state=<state>` on cancellation or provider error.

the sign-in tab skips browsing history and shares site cookies with other tabs.
the reply does not contain cookies or tokens. a custom scheme cannot prove which
app receives the reply. only the calling app should have the PKCE verifier.
