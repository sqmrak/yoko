#include "yk_url.h"

#include <stdio.h>
#include <string.h>

static int failures;

static void expect(int condition, const char *what) {
    if (condition)
        return;
    fprintf(stderr, "fail: %s\n", what);
    ++failures;
}

int main(void) {
    char host[YK_HOST_MAX];
    char key[YK_HOST_MAX];

    expect(yk_url_host("https://user:pass@WWW.Example.COM:8443/a?b#c", 0,
                       host, sizeof(host)) == 0, "host of an https url");
    expect(strcmp(host, "www.example.com") == 0, "host is lower-case and has no port");
    expect(yk_host_key(host, 0, key, sizeof(key)) == 0, "site key");
    expect(strcmp(key, "example.com") == 0, "one www label is removed");

    expect(yk_url_host("http://[2001:DB8::1]:8080/x", 0, host, sizeof(host)) == 0,
           "ipv6 host");
    expect(strcmp(host, "[2001:DB8::1]") == 0, "ipv6 host keeps brackets");
    expect(yk_url_host("http://example.com./", 0, host, sizeof(host)) == 0,
           "trailing dot");
    expect(strcmp(host, "example.com") == 0, "trailing dot removed");
    expect(yk_url_host("file:///etc/passwd", 0, host, sizeof(host)) != 0,
           "empty authority is rejected");
    expect(yk_url_host("http://example.com:abc/", 0, host, sizeof(host)) != 0,
           "bad port is rejected");
    expect(yk_url_host("http://exa mple.com/", 0, host, sizeof(host)) != 0,
           "space in host is rejected");
    expect(yk_url_host("http://example.com\\@evil/", 0, host, sizeof(host)) != 0,
           "backslash in host is rejected");
    expect(yk_url_host("about:blank", 0, host, sizeof(host)) != 0,
           "about has no host");
    expect(yk_url_host("http://example.com", 0, host, 255) == 0,
           "a 256 byte host buffer is enough");
    expect(yk_url_host("http://example.com", 0, host, 4) != 0,
           "small buffer fails rather than truncating");

    expect(yk_host_in_domain("a.b.example.com", 0, "example.com", 0) == 1,
           "subdomain matches");
    expect(yk_host_in_domain("notexample.com", 0, "example.com", 0) == 0,
           "suffix without a label boundary does not match");
    expect(yk_host_in_domain("EXAMPLE.com", 0, "example.com", 0) == 1,
           "comparison ignores case");

    expect(yk_url_is_web("https://example.com/", 0) == 1, "https is web");
    expect(yk_url_is_web("HTTP://example.com/", 0) == 1, "scheme is case-insensitive");
    expect(yk_url_is_web("ftp://example.com/", 0) == 0, "ftp is not web");
    expect(yk_url_is_web("https://", 0) == 0, "web url needs a host");

    return failures ? 1 : 0;
}
