#include <assert.h>
#include <errno.h>
#include <pthread.h>
#include <sched.h>
#include <stdint.h>
#include <stddef.h>
#include <unistd.h>

int __ulock_wait(uint32_t operation, void *address, uint64_t value, uint32_t timeout_us);
int __ulock_wake(uint32_t operation, void *address, uint64_t value);

static uint32_t published;
static uint32_t ready;

static void *reader(void *unused) {
    (void)unused;
    __atomic_add_fetch(&ready, 1, __ATOMIC_RELEASE);
    while (!__atomic_load_n(&published, __ATOMIC_ACQUIRE))
        assert(__ulock_wait(1, &published, 0, 2000000) == 0);
    return NULL;
}

int main(void) {
    _Alignas(8) uint64_t wide = UINT64_C(1) << 32;
    assert(__ulock_wait(5, &wide, 0, 1000) == 0);
    assert(__ulock_wait(5, &wide, wide, 1000) == -1 && errno == ETIMEDOUT);
    assert(__ulock_wait(1, NULL, 0, 1000) == -1 && errno == EINVAL);
    assert(__ulock_wake(2, &published, 0) == -1 && errno == EINVAL);

    alarm(10);
    pthread_t workers[3];
    for (int i = 0; i < 3; ++i)
        assert(!pthread_create(&workers[i], NULL, reader, NULL));
    while (__atomic_load_n(&ready, __ATOMIC_ACQUIRE) < 3)
        sched_yield();
    __atomic_store_n(&published, 1, __ATOMIC_RELEASE);
    assert(!__ulock_wake(0x101, &published, 0));
    for (int i = 0; i < 3; ++i)
        assert(!pthread_join(workers[i], NULL));
    alarm(0);
    return 0;
}
