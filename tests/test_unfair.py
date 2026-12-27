#!/usr/bin/env python3
"""run the libSystem lock shim against host and simulated iOS symbols"""

from pathlib import Path
import subprocess
import tempfile

source = Path("engine/yoko_ios/compat/system_calls.c").read_text()
locks = source[source.index("/* a spin lock"):source.index("YK_HIDDEN int CCRandomGenerateBytes")]
prefix = """
#define _DEFAULT_SOURCE
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <sched.h>
#include <pthread.h>
#include <unistd.h>
#include <dlfcn.h>
#define YK_HIDDEN
"""
checks = """
static void system_lock(yk_unfair_lock *lock) {
    lock->word = 42;
}

static void system_unlock(yk_unfair_lock *lock) {
    assert(lock->word == 42);
    lock->word = 0;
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
    yk_unfair.lock = system_lock;
    yk_unfair.unlock = system_unlock;
    yk_unfair_state = 2;
    os_unfair_lock_lock_with_options(&lock, 0x50000);
    assert(lock.word == 42);
    os_unfair_lock_unlock(&lock);

    yk_unfair_state = 1;
    os_unfair_lock_lock_with_options(&lock, 0x50000);
    assert(yk_unfair_state == 3 && lock.word == 1);
    assert(!os_unfair_lock_trylock(&lock));
    os_unfair_lock_unlock(&lock);
    assert(os_unfair_lock_trylock(&lock));
    os_unfair_lock_unlock(&lock);
    assert(lock.word == 0);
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
                    "-", "-ldl", "-pthread", "-o", binary], input=prefix + locks + checks,
                   text=True, check=True)
    subprocess.run([binary], check=True, timeout=5)
