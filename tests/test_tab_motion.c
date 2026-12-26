#include "yk_tab_motion.h"

#include <assert.h>

int main(void) {
    for (int sign = -1; sign <= 1; sign += 2) {
        assert(!yk_tab_dismiss(0, sign * 100, 0));
        assert(!yk_tab_dismiss(200, sign * 83, 0));
        assert(yk_tab_dismiss(200, sign * 84, 0));
        assert(!yk_tab_dismiss(200, sign * 15, sign * 900));
        assert(yk_tab_dismiss(200, sign * 16, sign * 750));
        assert(!yk_tab_dismiss(200, sign * 20, sign * 749));
        assert(!yk_tab_dismiss(200, sign * 90, -sign * 400));
    }
    return 0;
}
