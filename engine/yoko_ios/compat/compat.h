#ifndef YOKO_IOS_COMPAT_H
#define YOKO_IOS_COMPAT_H

#include <dlfcn.h>

#define YK_HIDDEN __attribute__((visibility("hidden")))

/* a hidden definition must forward to the system's own where one exists. a
   lookup is marked before dlsym, because iOS 5's dlsym allocates and can call
   code that is waiting for this same definition */
#define YK_SYSTEM(name)                                                      \
  static __typeof__(&name) yk_real;                                          \
  static int yk_state;                                                       \
  __typeof__(&name) yk_system = NULL;                                        \
  do {                                                                       \
    int state = __atomic_load_n(&yk_state, __ATOMIC_ACQUIRE);                \
    if (state == 0) {                                                        \
      if (__atomic_compare_exchange_n(&yk_state, &state, 1, 0,               \
                                      __ATOMIC_ACQ_REL,                      \
                                      __ATOMIC_ACQUIRE)) {                   \
        yk_real = (__typeof__(&name))dlsym(RTLD_DEFAULT, #name);             \
        state = yk_real ? 2 : 3;                                             \
        __atomic_store_n(&yk_state, state, __ATOMIC_RELEASE);                \
      }                                                                      \
    }                                                                        \
    if (state == 2)                                                          \
      yk_system = yk_real;                                                   \
  } while (0)

#endif
