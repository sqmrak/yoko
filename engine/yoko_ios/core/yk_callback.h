#ifndef YOKO_IOS_CORE_YK_CALLBACK_H_
#define YOKO_IOS_CORE_YK_CALLBACK_H_

#include <stddef.h>
#include <string.h>

static inline int yk_callback_valid(const char *url) {
    if (!url || strlen(url) > 256)
        return 0;
    const char *p = url;
    int dots = 0;
    for (;;) {
        if (*p < 'a' || *p > 'z')
            return 0;
        p += strspn(p, "abcdefghijklmnopqrstuvwxyz0123456789-");
        if (p[-1] == '-')
            return 0;
        if (*p != '.')
            break;
        ++dots;
        ++p;
    }
    if (!dots || *p != ':' || p[1] != '/')
        return 0;
    p += 2;
    if (*p == '/')
        ++p;
    return *p && *p != '/' && p[strspn(p,
        "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~/")] == 0;
}

static inline int yk_auth_path_matches(const char *path, const char *prefix) {
    if (!path || !prefix || prefix[0] != '/')
        return 0;
    size_t n = strlen(prefix);
    return !strncmp(path, prefix, n) &&
           (prefix[n - 1] == '/' || !path[n] || path[n] == '/');
}

#endif
