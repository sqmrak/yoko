#!/usr/bin/env python3
"""run the libSystem lock shim against host and simulated iOS symbols"""

from pathlib import Path
import subprocess
import tempfile

prefix = """
#define _DEFAULT_SOURCE
#include <assert.h>
#include <pthread.h>
#include <stdint.h>
#include <unistd.h>
#include <sys/syscall.h>
static uint32_t pthread_mach_thread_np(pthread_t thread) {
    assert(pthread_equal(thread, pthread_self()));
    return (uint32_t)syscall(SYS_gettid);
}
#include "engine/yoko_ios/compat/unfair.c"
"""
checks = """
static void system_lock(yk_unfair_lock *lock) {
    lock->owner = 42;
}

static void system_unlock(yk_unfair_lock *lock) {
    assert(lock->owner == 42);
    lock->owner = 0;
}

static yk_unfair_lock shared;
static unsigned counter;

static void *increment(void *unused) {
    (void)unused;
    for (unsigned i = 0; i < 50000; ++i) {
        os_unfair_lock_lock_with_options(&shared, 0x50000);
        ++counter;
        os_unfair_lock_unlock(&shared);
    }
    return NULL;
}

int main(void) {
    yk_unfair_lock lock = {0};
    const struct yk_lock_api simulated = {
        .acquire = system_lock, .release = system_unlock
    };
    yk_backend = &simulated;
    os_unfair_lock_lock_with_options(&lock, 0x50000);
    assert(lock.owner == 42);
    os_unfair_lock_unlock(&lock);

    yk_backend = NULL;
    os_unfair_lock_assert_not_owner(&lock);
    os_unfair_lock_lock_with_options(&lock, 0x50000);
    assert(yk_backend == &yk_local && lock.owner == yk_thread_id());
    os_unfair_lock_assert_owner(&lock);
    assert(!os_unfair_lock_trylock(&lock));
    os_unfair_lock_unlock(&lock);
    assert(os_unfair_lock_trylock(&lock));
    os_unfair_lock_unlock(&lock);
    assert(lock.owner == 0);
    pthread_t worker;
    assert(pthread_create(&worker, NULL, increment, NULL) == 0);
    increment(NULL);
    assert(pthread_join(worker, NULL) == 0);
    assert(counter == 100000);
    return 0;
}
"""
with tempfile.TemporaryDirectory() as directory:
    binary = Path(directory) / "locks"
    subprocess.run(["cc", "-std=c99", "-Wall", "-Wextra", "-Werror", "-x", "c",
                    "-", "-ldl", "-pthread", "-o", binary], input=prefix + checks,
                   text=True, check=True)
    subprocess.run([binary], check=True, timeout=5)
