#include <pthread.h>
#include <sched.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>

#include "compat.h"

typedef struct {
    uint32_t owner;
} yk_unfair_lock;

struct yk_lock_api {
    void (*acquire)(yk_unfair_lock *);
    bool (*attempt)(yk_unfair_lock *);
    void (*release)(yk_unfair_lock *);
    void (*check_held)(const yk_unfair_lock *);
    void (*check_free)(const yk_unfair_lock *);
};

static uint32_t yk_thread_id(void) {
    return pthread_mach_thread_np(pthread_self());
}

static bool yk_owned(const yk_unfair_lock *lock) {
    return __atomic_load_n(&lock->owner, __ATOMIC_RELAXED) == yk_thread_id();
}

static void yk_require_owner(const yk_unfair_lock *lock) {
    if (!yk_owned(lock))
        abort();
}

static void yk_require_other(const yk_unfair_lock *lock) {
    if (yk_owned(lock))
        abort();
}

static bool yk_claim(yk_unfair_lock *lock, uint32_t thread) {
    uint32_t empty = 0;
    return __atomic_compare_exchange_n(&lock->owner, &empty, thread, false,
                                       __ATOMIC_ACQUIRE, __ATOMIC_RELAXED);
}

static bool yk_attempt(yk_unfair_lock *lock) {
    return yk_claim(lock, yk_thread_id());
}

static void yk_acquire(yk_unfair_lock *lock) {
    uint32_t thread = yk_thread_id();
    while (!yk_claim(lock, thread)) {
        unsigned spins = 0;
        for (;;) {
            uint32_t owner = __atomic_load_n(&lock->owner, __ATOMIC_RELAXED);
            if (!owner)
                break;
            if (owner == thread)
                abort();
            if (++spins == 32) {
                sched_yield();
                spins = 0;
            }
        }
    }
}

static void yk_release(yk_unfair_lock *lock) {
    yk_require_owner(lock);
    __atomic_store_n(&lock->owner, 0, __ATOMIC_RELEASE);
}

static const struct yk_lock_api yk_local = {
    yk_acquire, yk_attempt, yk_release, yk_require_owner, yk_require_other
};
static const struct yk_lock_api *yk_backend;

/* dlsym can enter the allocator before lookup finishes. the first lock
   operation fixes the word format for the lifetime of the process */
static const struct yk_lock_api *yk_locks(void) {
    const struct yk_lock_api *api = __atomic_load_n(&yk_backend, __ATOMIC_ACQUIRE);
    if (api)
        return api;
    if (__atomic_compare_exchange_n(&yk_backend, &api, &yk_local, false,
                                    __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE))
        return &yk_local;
    return api;
}

__attribute__((constructor)) static void yk_bind_locks(void) {
    static struct yk_lock_api native;
    native.acquire = dlsym(RTLD_DEFAULT, "os_unfair_lock_lock");
    native.release = dlsym(RTLD_DEFAULT, "os_unfair_lock_unlock");
    native.attempt = dlsym(RTLD_DEFAULT, "os_unfair_lock_trylock");
    native.check_held = dlsym(RTLD_DEFAULT, "os_unfair_lock_assert_owner");
    native.check_free = dlsym(RTLD_DEFAULT, "os_unfair_lock_assert_not_owner");
    if (!native.acquire || !native.attempt || !native.release ||
        !native.check_held || !native.check_free)
        return;
    const struct yk_lock_api *empty = NULL;
    __atomic_compare_exchange_n(&yk_backend, &empty, &native, false,
                                __ATOMIC_RELEASE, __ATOMIC_RELAXED);
}

YK_HIDDEN void os_unfair_lock_assert_owner(const yk_unfair_lock *lock) {
    yk_locks()->check_held(lock);
}

YK_HIDDEN void os_unfair_lock_assert_not_owner(const yk_unfair_lock *lock) {
    yk_locks()->check_free(lock);
}

YK_HIDDEN bool os_unfair_lock_trylock(yk_unfair_lock *lock) {
    return lock && yk_locks()->attempt(lock);
}

YK_HIDDEN void os_unfair_lock_unlock(yk_unfair_lock *lock) {
    if (lock)
        yk_locks()->release(lock);
}

YK_HIDDEN void os_unfair_lock_lock(yk_unfair_lock *lock) {
    if (lock)
        yk_locks()->acquire(lock);
}

YK_HIDDEN void os_unfair_lock_lock_with_options(yk_unfair_lock *lock, uint32_t options) {
    /* iOS 12 traps on Chromium's adaptive spin option */
    (void)options;
    os_unfair_lock_lock(lock);
}
