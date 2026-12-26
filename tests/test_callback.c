#include "yk_callback.h"
#include <assert.h>

int main(void) {
    assert(yk_auth_path_matches("/done", "/done"));
    assert(yk_auth_path_matches("/done/user", "/done"));
    assert(yk_auth_path_matches("/done/user", "/done/"));
    assert(!yk_auth_path_matches("/done-other", "/done"));
    assert(!yk_auth_path_matches("/login", "/done"));
    assert(!yk_auth_path_matches("/done", ""));
    assert(yk_callback_valid("org.example.reader:/oauth"));
    assert(yk_callback_valid("app.test-1://login/done"));
    const char *invalid[] = {NULL, "", "https://example.org", "foo:/oauth",
        "app..test:/oauth", ".app:/oauth", "app.test-:/oauth", "app.test://",
        "org.app://user@site", "org.app:/a?state=b", "org.app:/a#b",
        "org.app:/a%00", "org.app:/a b", "org.app:///a"};
    for (size_t i = 0; i < sizeof(invalid) / sizeof(*invalid); ++i)
        assert(!yk_callback_valid(invalid[i]));
    char limit[258] = "org.test:/";
    memset(limit + 10, 'a', 247);
    limit[257] = 0;
    assert(!yk_callback_valid(limit));
    limit[256] = 0;
    assert(yk_callback_valid(limit));
    return 0;
}
