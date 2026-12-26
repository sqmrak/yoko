#include "yk_url.h"

#include <ctype.h>
#include <string.h>
#include <strings.h>

#define YK_URL_SCHEME_MAX 16

static int yk_lower_ascii(char c) {
    return (c >= 'A' && c <= 'Z') ? c + ('a' - 'A') : c;
}

static int yk_host_character(unsigned char c) {
    return isalnum(c) || c == '-' || c == '.' || c == '_';
}

static int yk_copy_host(const char *start, size_t length, char *host, size_t capacity) {
    size_t out = 0;
    size_t index;

    if (!length || !capacity || length >= YK_HOST_MAX)
        return -1;
    if (length && start[length - 1] == '.')
        --length;
    if (!length)
        return -1;
    if (start[0] == '[') {
        if (length < 3 || start[length - 1] != ']')
            return -1;
        for (index = 1; index + 1 < length; ++index) {
            unsigned char c = (unsigned char)start[index];
            if (!isxdigit(c) && c != ':' && c != '.')
                return -1;
        }
        if (length + 1 > capacity)
            return -1;
        memcpy(host, start, length);
        out = length;
    } else {
        for (index = 0; index < length; ++index) {
            unsigned char c = (unsigned char)start[index];
            if (!yk_host_character(c))
                return -1;
        }
        if (length + 1 > capacity)
            return -1;
        for (index = 0; index < length; ++index)
            host[out++] = (char)yk_lower_ascii(start[index]);
    }
    host[out] = '\0';
    return 0;
}

int yk_url_host(const char *url, size_t length, char *host, size_t capacity) {
    size_t scheme = 0;
    size_t authority;
    size_t end;
    size_t start;
    size_t colon;

    if (!url || !host || !capacity)
        return -1;
    if (length == 0)
        length = strlen(url);
    while (scheme < length && scheme < YK_URL_SCHEME_MAX) {
        unsigned char c = (unsigned char)url[scheme];
        if (c == ':')
            break;
        if (!(isalnum(c) || c == '+' || c == '-' || c == '.')) {
            if (c == ':' && scheme == 0)
                return -1;
            return -1;
        }
        ++scheme;
    }
    if (scheme == 0 || scheme >= YK_URL_SCHEME_MAX || scheme + 2 > length ||
        url[scheme] != ':' || url[scheme + 1] != '/' || url[scheme + 2] != '/')
        return -1;

    authority = scheme + 3;
    end = authority;
    for (size_t index = authority; index < length; ++index) {
        if (url[index] == '\\')
            return -1;
        if (url[index] == '/' || url[index] == '?' || url[index] == '#')
            break;
    }
    while (end < length && url[end] != '/' && url[end] != '?' && url[end] != '#')
        ++end;
    if (end == authority)
        return -1;
    start = authority;
    for (size_t index = authority; index < end; ++index) {
        if (url[index] == '@')
            start = index + 1;
    }
    if (start >= end)
        return -1;

    if (url[start] == '[') {
        colon = start;
        while (colon < end && url[colon] != ']')
            ++colon;
        if (colon >= end)
            return -1;
        ++colon;
    } else {
        colon = start;
        while (colon < end && url[colon] != ':')
            ++colon;
    }
    if (colon == start)
        return -1;
    if (colon < end) {
        if (url[colon] != ':')
            return -1;
        for (size_t index = colon + 1; index < end; ++index) {
            if (!isdigit((unsigned char)url[index]))
                return -1;
        }
    }
    return yk_copy_host(url + start, colon - start, host, capacity);
}

int yk_host_key(const char *host, size_t length, char *key, size_t capacity) {
    char lower[YK_HOST_MAX];
    size_t index;

    if (!host || !key || !capacity)
        return -1;
    if (length == 0)
        length = strlen(host);
    if (length >= sizeof(lower))
        return -1;
    for (index = 0; index < length; ++index) {
        unsigned char c = (unsigned char)host[index];
        if (isspace(c) || iscntrl(c))
            return -1;
        lower[index] = (char)yk_lower_ascii((char)c);
    }
    if (length && lower[length - 1] == '.')
        --length;
    if (length > 4 && memcmp(lower, "www.", 4) == 0) {
        memmove(lower, lower + 4, length - 4);
        length -= 4;
    }
    if (!length || length + 1 > capacity)
        return -1;
    memcpy(key, lower, length);
    key[length] = '\0';
    return 0;
}

int yk_host_in_domain(const char *host, size_t host_length,
                      const char *domain, size_t domain_length) {
    size_t offset;

    if (!host || !domain)
        return 0;
    if (host_length == 0)
        host_length = strlen(host);
    if (domain_length == 0)
        domain_length = strlen(domain);
    if (!domain_length || host_length < domain_length)
        return 0;
    offset = host_length - domain_length;
    for (size_t index = 0; index < domain_length; ++index) {
        if (yk_lower_ascii(host[offset + index]) != yk_lower_ascii(domain[index]))
            return 0;
    }
    if (offset == 0)
        return 1;
    return host[offset - 1] == '.';
}

int yk_url_is_web(const char *url, size_t length) {
    char host[YK_HOST_MAX];

    if (!url)
        return 0;
    if (length == 0)
        length = strlen(url);
    if (length >= 8 && strncasecmp(url, "http://", 7) == 0)
        return yk_url_host(url, length, host, sizeof(host)) == 0;
    if (length >= 9 && strncasecmp(url, "https://", 8) == 0)
        return yk_url_host(url, length, host, sizeof(host)) == 0;
    return 0;
}
