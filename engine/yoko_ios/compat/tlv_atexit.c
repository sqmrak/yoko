#include <pthread.h>
#include <stdlib.h>

#include "compat.h"

struct yk_cleanup {
    struct yk_cleanup *previous;
    void *context;
    void (*run)(void *);
};

static pthread_key_t yk_cleanups;

static void yk_set_top(struct yk_cleanup *top) {
    if (pthread_setspecific(yk_cleanups, top) != 0)
        abort();
}

static void yk_finish_thread(void *value) {
    struct yk_cleanup *top = value;
    while (top) {
        /* pthreads clears the key before calling us. a destructor can push
           another callback which must run before the rest of the stack */
        yk_set_top(top->previous);
        top->run(top->context);
        free(top);
        top = pthread_getspecific(yk_cleanups);
    }
}

static void yk_create_cleanup_stack(void) {
    if (pthread_key_create(&yk_cleanups, yk_finish_thread) != 0)
        abort();
}

YK_HIDDEN void _tlv_atexit(void (*function)(void *), void *object) {
    static pthread_once_t once = PTHREAD_ONCE_INIT;
    if (!function)
        return;
    if (pthread_once(&once, yk_create_cleanup_stack) != 0)
        abort();
    struct yk_cleanup *entry = malloc(sizeof(*entry));
    if (!entry)
        abort();
    *entry = (struct yk_cleanup){pthread_getspecific(yk_cleanups), object, function};
    yk_set_top(entry);
}
