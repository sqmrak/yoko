#include "yk_release.h"

#include <stdint.h>
#include <string.h>

static int read_version(const char *text, uint32_t parts[4]) {
    if (!text || strlen(text) > 96)
        return 0;
    if (*text == 'v')
        ++text;
    for (unsigned i = 0; i < 4; ++i) {
        if (*text < '0' || *text > '9')
            return 0;
        do {
            unsigned digit = (unsigned)(*text++ - '0');
            if (parts[i] > (UINT32_MAX - digit) / 10)
                return 0;
            parts[i] = parts[i] * 10 + digit;
        } while (*text >= '0' && *text <= '9');
        if (!*text)
            return 1;
        if (*text == '-' || *text == '+') {
            ++text;
            return *text && !text[strspn(text, "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._+-")];
        }
        if (*text++ != '.')
            return 0;
    }
    return 0;
}

int yk_release_newer(const char *installed, const char *tag) {
    uint32_t current[4] = {0}, latest[4] = {0};
    if (!read_version(installed, current) || !read_version(tag, latest))
        return -1;
    for (unsigned i = 0; i < 4; ++i) {
        if (latest[i] != current[i])
            return latest[i] > current[i];
    }
    return 0;
}
