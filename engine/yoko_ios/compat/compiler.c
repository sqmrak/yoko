/* compiler-rt helpers that clang emits for iOS 7 and newer, while the link
   floor is iOS 5. calls go through volatile pointers so the optimizer cannot
   turn a fallback into the helper being defined */

#undef _FORTIFY_SOURCE
#define _FORTIFY_SOURCE 0

#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "compat.h"

static double (*volatile yk_pow)(double, double) = pow;
static float (*volatile yk_powf)(float, float) = powf;
static double (*volatile yk_sin)(double) = sin;
static double (*volatile yk_cos)(double) = cos;
static float (*volatile yk_sinf)(float) = sinf;
static float (*volatile yk_cosf)(float) = cosf;

YK_HIDDEN double __exp10(double value) {
    return yk_pow(10.0, value);
}

YK_HIDDEN float __exp10f(float value) {
    return yk_powf(10.0f, value);
}

YK_HIDDEN struct __double2 __sincos_stret(double value) {
    struct __double2 result;
    result.__sinval = yk_sin(value);
    result.__cosval = yk_cos(value);
    return result;
}

YK_HIDDEN struct __float2 __sincosf_stret(float value) {
    struct __float2 result;
    result.__sinval = yk_sinf(value);
    result.__cosval = yk_cosf(value);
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
