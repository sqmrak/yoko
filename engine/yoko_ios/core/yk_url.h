#ifndef YOKO_CORE_YK_URL_H
#define YOKO_CORE_YK_URL_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

#define YK_HOST_MAX 256

/* returns the lower-case host of an absolute URL, without user information,
   port or a trailing dot; 0 on success, -1 when it has none or is malformed */
int yk_url_host(const char *url, size_t length, char *host, size_t capacity);

/* the key used for decisions about a site: a lower-case host with one leading
   "www." removed and no trailing dot; 0 on success */
int yk_host_key(const char *host, size_t length, char *key, size_t capacity);

/* 1 when host is domain or a subdomain of it, comparing labels below ASCII case */
int yk_host_in_domain(const char *host, size_t host_length,
                      const char *domain, size_t domain_length);

/* 1 for an http or https URL with a host */
int yk_url_is_web(const char *url, size_t length);

#ifdef __cplusplus
}
#endif

#endif
