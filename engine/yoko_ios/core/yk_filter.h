#ifndef YK_FILTER_H
#define YK_FILTER_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/* the rules of the ad blocker: a subset of the syntax of Adblock Plus lists, read from text, matched against the address of a request, and element hiding rules that
   come out as a style sheet for a page.

   network rules:
       ||example.com^        the host and its subdomains (|| starts at a label of the host)
       |https://a/path       the address starts with the text, a trailing | ends it
       /ads/ban*er^          text with * for any run and ^ for a separator (not a letter, digit, _ - . %) or the end
       @@rule                an exception: a request that one matches is let through, whatever blocks it
       options after $       third-party, ~third-party, script, image, stylesheet, font, media, xmlhttprequest, subdocument, ping, websocket, other,
                             any of them with ~ in front, domain=a.com|~b.com. important and match-case are accepted and ignored
   element hiding rules:
       ##selector            hides the elements on every page
       a.com,b.com##selector the same on those sites and their subdomains, ~a.com leaves a site out
       a.com#@#selector      lets a selector that was hidden stay on that site
   a line that starts with ! or [ is a comment, a rule of another kind (regular expressions, scriptlets, $redirect, $csp, #?#) is counted as unsupported and not used.
   the sets are bounded: YK_FILTER_MAX_RULES network rules and YK_FILTER_MAX_HIDING hiding rules, a line of at most YK_FILTER_LINE_MAX bytes */

#define YK_FILTER_MAX_RULES 4000
#define YK_FILTER_MAX_HIDING 1000
#define YK_FILTER_LINE_MAX 1024
/* the longest address that is matched, the rest of a longer one is not looked at */
#define YK_FILTER_URL_MAX 2048

typedef enum {
    YK_FILTER_OTHER = 0,
    YK_FILTER_DOCUMENT,
    YK_FILTER_SUBDOCUMENT,
    YK_FILTER_SCRIPT,
    YK_FILTER_IMAGE,
    YK_FILTER_STYLESHEET,
    YK_FILTER_FONT,
    YK_FILTER_MEDIA,
    YK_FILTER_XHR,
    YK_FILTER_PING,
    YK_FILTER_WEBSOCKET
} yk_filter_type;

typedef enum {
    YK_FILTER_ADDED = 0,
    /* a blank line or a comment */
    YK_FILTER_SKIPPED,
    YK_FILTER_UNSUPPORTED,
    YK_FILTER_INVALID,
    /* the set is at its limit */
    YK_FILTER_FULL,
    YK_FILTER_NOMEM
} yk_filter_status;

typedef struct {
    size_t added;
    size_t skipped;
    size_t unsupported;
    size_t invalid;
    size_t dropped;
} yk_filter_report;

typedef struct {
    const char *url;
    size_t url_length;
    /* the host of the request and the host of the page that makes it, canonical ASCII without a port */
    const char *host;
    size_t host_length;
    const char *page_host;
    size_t page_host_length;
    yk_filter_type type;
    /* 1 when the request goes to another site than the page, 0 when it stays on it */
    int third_party;
} yk_filter_request;

typedef struct yk_filter yk_filter;

yk_filter *yk_filter_create(void);
void yk_filter_destroy(yk_filter *filter);

/* the rules that ship with the browser: ad and tracker hosts (yk_blocklist), a few address patterns and
   ad slot markers */
int yk_filter_add_builtin(yk_filter *filter);

/* one line, with or without its line break */
yk_filter_status yk_filter_add_line(yk_filter *filter, const char *line, size_t length);
/* a text of lines. the report says what became of them */
void yk_filter_add_text(yk_filter *filter, const char *text, size_t length, yk_filter_report *report);
/* sorts the host rules for lookup: call it once after the last rule is added */
void yk_filter_finish(yk_filter *filter);

size_t yk_filter_rule_count(const yk_filter *filter);
size_t yk_filter_hiding_count(const yk_filter *filter);

/* defer the registry lookup until a matching rule needs the party */
#define YK_FILTER_UNKNOWN_PARTY (-1)
#define YK_FILTER_NEEDS_PARTY (-1)

/* 1 blocks, 0 allows, YK_FILTER_NEEDS_PARTY asks for a known third_party value */
int yk_filter_blocks(const yk_filter *filter, const yk_filter_request *request);

/* the style sheet that hides elements for a page of that host, into out of capacity bytes with the
   terminator. returns the length, 0 when nothing is hidden. a sheet that does not fit is cut after the last
   whole rule */
size_t yk_filter_hiding_css(const yk_filter *filter, const char *host, size_t host_length, char *out, size_t capacity);

/* 1 when the host is the domain or a subdomain of it, ignoring case. both are canonical host names */
int yk_filter_host_in_domain(const char *host, size_t host_length, const char *domain, size_t domain_length);

#ifdef __cplusplus
}
#endif
#endif
