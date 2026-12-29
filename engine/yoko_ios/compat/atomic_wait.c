#include <errno.h>
#include <pthread.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <sys/time.h>
#include <time.h>

#include "compat.h"

/* libc++ atomic.cpp uses only these Darwin operations */
enum {
    yk_compare32 = 1,
    yk_compare64 = 5,
    yk_wake_all = 0x100
};

struct yk_waiter {
    void *address;
    pthread_cond_t ready;
    struct yk_waiter *next;
};

struct yk_wait_api {
    int (*wait)(uint32_t, void *, uint64_t, uint32_t);
    int (*wake)(uint32_t, void *, uint64_t);
};

static const struct yk_wait_api *yk_wait_backend;

__attribute__((constructor)) static void yk_bind_waits(void) {
    static struct yk_wait_api system;
    system.wait = dlsym(RTLD_DEFAULT, "__ulock_wait");
    system.wake = dlsym(RTLD_DEFAULT, "__ulock_wake");
    if (system.wait && system.wake) {
        const struct yk_wait_api *empty = NULL;
        __atomic_compare_exchange_n(&yk_wait_backend, &empty, &system, false,
                                    __ATOMIC_RELEASE, __ATOMIC_RELAXED);
    }
}

static const struct yk_wait_api *yk_wait_api(void) {
    /* a wait before constructors run must still receive subsequent wakes */
    static const struct yk_wait_api local = {NULL, NULL};
    const struct yk_wait_api *api = __atomic_load_n(&yk_wait_backend, __ATOMIC_ACQUIRE);
    if (!api && __atomic_compare_exchange_n(&yk_wait_backend, &api, &local, false,
                                            __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE))
        return &local;
    return api;
}

static pthread_mutex_t yk_wait_lock = PTHREAD_MUTEX_INITIALIZER;
static struct yk_waiter *yk_waiters;

static int yk_wait_result(int error) {
    if (!error)
        return 0;
    errno = error;
    return -1;
}

static bool yk_valid_word(uint32_t operation, const void *address) {
    if (!address)
        return false;
    if (operation == yk_compare32)
        return ((uintptr_t)address & 3) == 0;
    return operation == yk_compare64 && ((uintptr_t)address & 7) == 0;
}

static void yk_leave_wait(void *context) {
    struct yk_waiter *entry = context;
    struct yk_waiter **link = &yk_waiters;
    while (*link != entry)
        link = &(*link)->next;
    *link = entry->next;
    if (pthread_mutex_unlock(&yk_wait_lock) || pthread_cond_destroy(&entry->ready))
        abort();
}

YK_HIDDEN int __ulock_wait(uint32_t operation, void *address, uint64_t expected,
                           uint32_t timeout_us) {
    const struct yk_wait_api *api = yk_wait_api();
    if (api->wait)
        return api->wait(operation, address, expected, timeout_us);
    if (!yk_valid_word(operation, address))
        return yk_wait_result(EINVAL);

    struct timespec deadline = {0};
    if (timeout_us) {
        struct timeval now;
        if (gettimeofday(&now, NULL) != 0)
            return -1;
        uint64_t us = (uint64_t)now.tv_usec + timeout_us;
        if (__builtin_add_overflow(now.tv_sec, (time_t)(us / 1000000), &deadline.tv_sec))
            return yk_wait_result(EOVERFLOW);
        deadline.tv_nsec = (long)(us % 1000000) * 1000;
    }

    int error = pthread_mutex_lock(&yk_wait_lock);
    if (error)
        return yk_wait_result(error);
    /* publish the waiter under the same lock as the comparison so a notify
       between the comparison and pthread_cond_wait cannot be lost */
    struct yk_waiter entry = {.address = address, .next = yk_waiters};
    error = pthread_cond_init(&entry.ready, NULL);
    if (error) {
        if (pthread_mutex_unlock(&yk_wait_lock))
            abort();
        return yk_wait_result(error);
    }
    yk_waiters = &entry;
    pthread_cleanup_push(yk_leave_wait, &entry);
    bool unchanged = operation == yk_compare32
        ? __atomic_load_n((uint32_t *)address, __ATOMIC_RELAXED) == (uint32_t)expected
        : __atomic_load_n((uint64_t *)address, __ATOMIC_RELAXED) == expected;
    if (unchanged) {
        error = timeout_us ? pthread_cond_timedwait(&entry.ready, &yk_wait_lock, &deadline)
                           : pthread_cond_wait(&entry.ready, &yk_wait_lock);
    }
    pthread_cleanup_pop(1);
    return yk_wait_result(error);
}

YK_HIDDEN int __ulock_wake(uint32_t operation, void *address, uint64_t value) {
    const struct yk_wait_api *api = yk_wait_api();
    if (api->wake)
        return api->wake(operation, address, value);
    if (value || !yk_valid_word(operation & ~yk_wake_all, address))
        return yk_wait_result(EINVAL);
    int error = pthread_mutex_lock(&yk_wait_lock);
    if (error)
        return yk_wait_result(error);
    for (struct yk_waiter *entry = yk_waiters; entry; entry = entry->next) {
        if (entry->address != address)
            continue;
        error = pthread_cond_signal(&entry->ready);
        if (error)
            break;
        /* a second notify must select a waiter that is still asleep */
        entry->address = NULL;
        if (!(operation & yk_wake_all))
            break;
    }
    int unlock = pthread_mutex_unlock(&yk_wait_lock);
    return yk_wait_result(error ? error : unlock);
}
