/* iOS 5 has no clock_gettime. wall time can jump while Chromium measures a deadline */
#include <errno.h>
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <mach/thread_act.h>
#include <pthread.h>
#include <stdint.h>
#include <sys/resource.h>
#include <sys/time.h>
#include <time.h>

#include "compat.h"

static mach_timebase_info_data_t yk_timebase;
static pthread_once_t yk_timebase_once = PTHREAD_ONCE_INIT;

static void yk_read_timebase(void) {
    if (mach_timebase_info(&yk_timebase) != KERN_SUCCESS)
        yk_timebase.denom = 0;
}

static int yk_uptime_clock(clockid_t clock) {
    return clock == CLOCK_MONOTONIC || clock == CLOCK_MONOTONIC_RAW ||
           clock == CLOCK_MONOTONIC_RAW_APPROX || clock == CLOCK_UPTIME_RAW ||
           clock == CLOCK_UPTIME_RAW_APPROX;
}

static uint64_t yk_uptime_ns(void) {
    pthread_once(&yk_timebase_once, yk_read_timebase);
    uint32_t divisor = yk_timebase.denom;
    uint32_t factor = yk_timebase.numer;
    if (!divisor || !factor) {
        errno = EIO;
        return 0;
    }
    uint64_t ticks = mach_absolute_time();
    if (factor == divisor)
        return ticks;
    /* split the conversion only if the product overflows on a long uptime */
    uint64_t product;
    if (!__builtin_mul_overflow(ticks, (uint64_t)factor, &product))
        return divisor == 3 ? product / 3 : product / divisor;
    uint64_t tail = (ticks % divisor) * factor / divisor;
    if (__builtin_mul_overflow(ticks / divisor, (uint64_t)factor, &product) ||
        product > UINT64_MAX - tail)
        return UINT64_MAX;
    return product + tail;
}

static int yk_cpu_time(clockid_t clock, struct timespec *result) {
    int64_t seconds;
    long micros;
    if (clock == CLOCK_PROCESS_CPUTIME_ID) {
        struct rusage usage;
        if (getrusage(RUSAGE_SELF, &usage) < 0)
            return -1;
        seconds = (int64_t)usage.ru_utime.tv_sec + usage.ru_stime.tv_sec;
        micros = usage.ru_utime.tv_usec + usage.ru_stime.tv_usec;
    } else if (clock == CLOCK_THREAD_CPUTIME_ID) {
        thread_basic_info_data_t info;
        mach_msg_type_number_t count = THREAD_BASIC_INFO_COUNT;
        thread_t thread = pthread_mach_thread_np(pthread_self());
        if (thread_info(thread, THREAD_BASIC_INFO, (thread_info_t)&info, &count) != KERN_SUCCESS) {
            errno = EINVAL;
            return -1;
        }
        seconds = (int64_t)info.user_time.seconds + info.system_time.seconds;
        micros = info.user_time.microseconds + info.system_time.microseconds;
    } else {
        errno = EINVAL;
        return -1;
    }
    result->tv_sec = (time_t)(seconds + micros / 1000000);
    result->tv_nsec = (micros % 1000000) * 1000;
    return 0;
}

YK_HIDDEN int clock_gettime(clockid_t clock, struct timespec *result) {
    YK_SYSTEM(clock_gettime);
    if (yk_system)
        return yk_system(clock, result);
    if (!result) {
        errno = EINVAL;
        return -1;
    }
    if (yk_uptime_clock(clock)) {
        uint64_t ns = yk_uptime_ns();
        if (!yk_timebase.denom || !yk_timebase.numer)
            return -1;
        result->tv_sec = (time_t)(ns / 1000000000);
        result->tv_nsec = (long)(ns % 1000000000);
        return 0;
    }
    if (clock != CLOCK_REALTIME)
        return yk_cpu_time(clock, result);
    struct timeval now;
    if (gettimeofday(&now, NULL) < 0)
        return -1;
    result->tv_sec = now.tv_sec;
    result->tv_nsec = now.tv_usec * 1000;
    return 0;
}

YK_HIDDEN unsigned long long clock_gettime_nsec_np(clockid_t clock) {
    YK_SYSTEM(clock_gettime_nsec_np);
    if (yk_system)
        return yk_system(clock);
    if (yk_uptime_clock(clock))
        return yk_uptime_ns();
    struct timespec value;
    if (clock_gettime(clock, &value) < 0)
        return 0;
    return (uint64_t)value.tv_sec * 1000000000 + value.tv_nsec;
}
