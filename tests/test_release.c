#include "yk_release.h"
#include <assert.h>

int main(void) {
    assert(yk_release_newer("1.0.0-nightly", "v1.0.0") == 0);
    assert(yk_release_newer("1.9", "v1.10.0") == 1);
    assert(yk_release_newer("1.1.1", "v1.1.1.1") == 1);
    assert(yk_release_newer("1.2", "v1.1.99") == 0);
    assert(yk_release_newer("1", "v2.0/../x") == -1);
    assert(yk_release_newer("1", "v2.0-") == -1);
    assert(yk_release_newer("1", "v2..1") == -1);
    assert(yk_release_newer("1", "4294967296") == -1);
    assert(yk_release_newer("1", "2.0.0.0.1") == -1);
    assert(yk_release_newer("", "v1.0") == -1);
    return 0;
}
