#include "yk_types.h"

#include <stdlib.h>
#include <string.h>

const char *yk_status_name(yk_status status) {
    switch (status) {
    case YK_OK: return "ok";
    case YK_ERR_INVALID: return "invalid input";
    case YK_ERR_NOMEM: return "out of memory";
    case YK_ERR_IO: return "i/o error";
    case YK_ERR_CORRUPT: return "corrupt data";
    case YK_ERR_LIMIT: return "limit reached";
    case YK_ERR_BUSY: return "busy";
    }
    return "unknown error";
}

void yk_string_init(yk_string *string) {
    if (!string)
        return;
    string->data = NULL;
    string->length = 0;
    string->capacity = 0;
}

void yk_string_clear(yk_string *string) {
    if (!string)
        return;
    free(string->data);
    string->data = NULL;
    string->length = 0;
    string->capacity = 0;
}

int yk_string_reserve(yk_string *string, size_t extra) {
    size_t wanted;
    size_t capacity;
    char *grown;

    if (!string || extra > SIZE_MAX - string->length - 1)
        return 0;
    wanted = string->length + extra + 1;
    if (wanted <= string->capacity)
        return 1;
    capacity = string->capacity ? string->capacity : 32;
    while (capacity < wanted) {
        if (capacity > SIZE_MAX / 2) {
            capacity = wanted;
            break;
        }
        capacity *= 2;
    }
    grown = realloc(string->data, capacity);
    if (!grown)
        return 0;
    string->data = grown;
    string->capacity = capacity;
    if (string->length == 0)
        string->data[0] = '\0';
    return 1;
}

int yk_string_append(yk_string *string, const char *bytes, size_t length) {
    if (!string || (length && !bytes))
        return 0;
    if (!yk_string_reserve(string, length))
        return 0;
    if (length)
        memcpy(string->data + string->length, bytes, length);
    string->length += length;
    string->data[string->length] = '\0';
    return 1;
}

int yk_string_append_cstr(yk_string *string, const char *text) {
    return yk_string_append(string, text, text ? strlen(text) : 0);
}

size_t yk_copy_string(char *out, size_t capacity, const char *text) {
    size_t length;

    if (!out || capacity == 0)
        return 0;
    if (!text)
        text = "";
    length = strlen(text);
    if (length >= capacity)
        length = capacity - 1;
    memcpy(out, text, length);
    out[length] = '\0';
    return length;
}

size_t yk_copy_utf8(char *out, size_t capacity, const char *text, size_t length) {
    size_t limit;

    if (!out || capacity == 0)
        return 0;
    if (!text)
        length = 0;
    limit = capacity - 1;
    if (length > limit) {
        length = limit;
        /* do not split the byte sequence of a code point */
        while (length && ((unsigned char)text[length] & 0xc0) == 0x80)
            --length;
    }
    if (length)
        memcpy(out, text, length);
    out[length] = '\0';
    return length;
}
