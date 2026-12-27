#ifndef YOKO_IOS_COMPAT_H
#define YOKO_IOS_COMPAT_H

#include <dlfcn.h>
#include <stddef.h>

#define YK_HIDDEN __attribute__((visibility("hidden")))

/* on iOS 5 dlsym can allocate through the shim it is resolving. a recursive
   call must take the fallback without waiting for the outer lookup */
typedef struct {
    int started;
    void *address;
} yk_symbol;

static inline void *yk_lookup(yk_symbol *symbol, const char *name) {
    if (!__atomic_load_n(&symbol->started, __ATOMIC_RELAXED) &&
        !__atomic_exchange_n(&symbol->started, 1, __ATOMIC_RELAXED)) {
        void *address = dlsym(RTLD_DEFAULT, name);
        __atomic_store_n(&symbol->address, address, __ATOMIC_RELEASE);
        return address;
    }
    return __atomic_load_n(&symbol->address, __ATOMIC_ACQUIRE);
}

#define YK_SYSTEM_NAMED(function, symbol_name) \
    static yk_symbol yk_entry; \
    __typeof__(&function) yk_system = (__typeof__(&function))yk_lookup(&yk_entry, symbol_name)

#define YK_SYSTEM(function) YK_SYSTEM_NAMED(function, #function)

#endif
