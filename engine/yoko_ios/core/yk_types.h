#ifndef YOKO_CORE_YK_TYPES_H
#define YOKO_CORE_YK_TYPES_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    YK_OK = 0,
    YK_ERR_INVALID,
    YK_ERR_NOMEM,
    YK_ERR_IO,
    YK_ERR_CORRUPT,
    YK_ERR_LIMIT,
    YK_ERR_BUSY
} yk_status;

const char *yk_status_name(yk_status status);

typedef struct {
    char *data;
    size_t length;
    size_t capacity;
} yk_string;

void yk_string_init(yk_string *string);
void yk_string_clear(yk_string *string);
int yk_string_reserve(yk_string *string, size_t extra);
int yk_string_append(yk_string *string, const char *bytes, size_t length);
int yk_string_append_cstr(yk_string *string, const char *text);

/* writes at most capacity bytes and always terminates when capacity is not zero */
size_t yk_copy_string(char *out, size_t capacity, const char *text);
/* copies as much text as fits on a utf-8 boundary, then terminates */
size_t yk_copy_utf8(char *out, size_t capacity, const char *text, size_t length);

#ifdef __cplusplus
}
#endif

#endif
