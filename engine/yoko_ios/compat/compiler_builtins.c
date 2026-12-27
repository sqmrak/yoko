/* the compat target uses -fno-builtin so clang cannot fold pow and
   paired sin/cos calls back into these iOS 7 entry points */

#undef _FORTIFY_SOURCE
#define _FORTIFY_SOURCE 0

#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "compat.h"

YK_HIDDEN double __exp10(double value) {
    return pow(10.0, value);
}

YK_HIDDEN float __exp10f(float value) {
    return powf(10.0f, value);
}

YK_HIDDEN struct __double2 __sincos_stret(double value) {
    struct __double2 result;
    result.__sinval = sin(value);
    result.__cosval = cos(value);
    return result;
}

YK_HIDDEN struct __float2 __sincosf_stret(float value) {
    struct __float2 result;
    result.__sinval = sinf(value);
    result.__cosval = cosf(value);
    return result;
}

static void yk_check_size(size_t length, size_t capacity) {
    if (length > capacity)
        abort();
}

YK_HIDDEN void *__memcpy_chk(void *destination, const void *source,
                             size_t length, size_t capacity) {
    yk_check_size(length, capacity);
    return memcpy(destination, source, length);
}

YK_HIDDEN void *__memmove_chk(void *destination, const void *source,
                              size_t length, size_t capacity) {
    yk_check_size(length, capacity);
    return memmove(destination, source, length);
}

YK_HIDDEN void *__memset_chk(void *destination, int byte, size_t length,
                             size_t capacity) {
    yk_check_size(length, capacity);
    return memset(destination, byte, length);
}
