/* _tlv_atexit for systems older than iOS 9. thread_local storage here is
   emulated by compiler-rt, but clang still registers object destructors with
   dyld's entry point. each thread owns a list, run newest first by a pthread
   key; a destructor may add another entry while the list is running */

#include <pthread.h>
#include <stdlib.h>

#include "compat.h"

typedef struct yk_dtor {
    void (*function)(void *);
    void *object;
    struct yk_dtor *next;
} yk_dtor;

typedef struct yk_dtor_list {
    yk_dtor *head;
} yk_dtor_list;

static pthread_key_t yk_dtor_key;
static pthread_once_t yk_dtor_once = PTHREAD_ONCE_INIT;

static void yk_run_dtors(void *value) {
    yk_dtor_list *list = value;

    for (;;) {
        yk_dtor *entry = list->head;
        if (!entry) {
            pthread_setspecific(yk_dtor_key, NULL);
            free(list);
            return;
        }
        list->head = entry->next;
        entry->function(entry->object);
        free(entry);
    }
}

static void yk_make_dtor_key(void) {
    if (pthread_key_create(&yk_dtor_key, yk_run_dtors) != 0)
        abort();
}

YK_HIDDEN void _tlv_atexit(void (*function)(void *), void *object) {
    yk_dtor *entry;
    yk_dtor_list *list;

    if (!function)
        return;
    pthread_once(&yk_dtor_once, yk_make_dtor_key);
    list = pthread_getspecific(yk_dtor_key);
    if (!list) {
        list = calloc(1, sizeof(*list));
        if (!list || pthread_setspecific(yk_dtor_key, list) != 0)
            abort();
    }
    entry = malloc(sizeof(*entry));
    if (!entry)
        abort();
    entry->function = function;
    entry->object = object;
    entry->next = list->head;
    list->head = entry;
}
