/* libSystem entries absent from iOS 5. the engine is compiled for iOS 9 and
   linked for iOS 5, so older missing entries would be unbound or send the
   program to a null function. each definition is hidden, looks for the
   system's own at most once, and otherwise uses an older primitive */

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <mach/mach.h>
#include <pthread.h>
#include <pthread/qos.h>
#include <sched.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#include "compat.h"

YK_HIDDEN void *aligned_alloc(size_t alignment, size_t size) {
    void *memory = NULL;

    if (alignment < sizeof(void *) || (alignment & (alignment - 1)) != 0) {
        errno = EINVAL;
        return NULL;
    }
    int error = posix_memalign(&memory, alignment, size);
    if (error) {
        errno = error;
        return NULL;
    }
    return memory;
}

/* a spin lock over the same word. the system's own is used on iOS 10 and
   later, resolved once and never mixed with the fallback */
typedef struct {
    uint32_t word;
} yk_unfair_lock;

typedef void (*yk_unfair_lock_fn)(yk_unfair_lock *);
typedef int (*yk_unfair_trylock_fn)(yk_unfair_lock *);
typedef void (*yk_unfair_assert_fn)(const yk_unfair_lock *);

typedef struct {
    yk_unfair_lock_fn lock;
    yk_unfair_trylock_fn trylock;
    yk_unfair_lock_fn unlock;
    yk_unfair_assert_fn assert_owner;
    yk_unfair_assert_fn assert_not_owner;
} yk_unfair_impl;

static yk_unfair_impl yk_unfair;
static int yk_unfair_state;  /* 0 fresh, 1 resolving, 2 system, 3 fallback */

static void yk_resolve_unfair(void) {
    int expected = 0;
    if (!__atomic_compare_exchange_n(&yk_unfair_state, &expected, 1, 0,
                                     __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE))
        return;
    yk_unfair.lock = (yk_unfair_lock_fn)dlsym(RTLD_DEFAULT, "os_unfair_lock_lock");
    yk_unfair.trylock =
        (yk_unfair_trylock_fn)dlsym(RTLD_DEFAULT, "os_unfair_lock_trylock");
    yk_unfair.unlock =
        (yk_unfair_lock_fn)dlsym(RTLD_DEFAULT, "os_unfair_lock_unlock");
    yk_unfair.assert_owner =
        (yk_unfair_assert_fn)dlsym(RTLD_DEFAULT, "os_unfair_lock_assert_owner");
    yk_unfair.assert_not_owner = (yk_unfair_assert_fn)dlsym(
        RTLD_DEFAULT, "os_unfair_lock_assert_not_owner");
    int complete = yk_unfair.lock && yk_unfair.trylock && yk_unfair.unlock &&
                   yk_unfair.assert_owner && yk_unfair.assert_not_owner;
    expected = 1;
    __atomic_compare_exchange_n(&yk_unfair_state, &expected, complete ? 2 : 3, 0,
                                __ATOMIC_RELEASE, __ATOMIC_RELAXED);
}

static bool yk_use_system_lock(void) {
    int state = __atomic_load_n(&yk_unfair_state, __ATOMIC_ACQUIRE);
    if (state == 0) {
        yk_resolve_unfair();
        state = __atomic_load_n(&yk_unfair_state, __ATOMIC_ACQUIRE);
    }
    /* dlsym can reenter the allocator before the system lock functions are ready */
    if (state == 1)
        __atomic_compare_exchange_n(&yk_unfair_state, &state, 3, 0,
                                    __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE);
    return state == 2;
}

__attribute__((constructor)) static void yk_init_unfair(void) {
    yk_resolve_unfair();
}

static void yk_unfair_lock_slow(yk_unfair_lock *lock) {
    /* iOS 5 to 9 use this path for short allocator locks shared with V8 workers */
    unsigned attempts = 0;
    for (;;) {
        uint32_t free = 0;
        if (__atomic_load_n(&lock->word, __ATOMIC_RELAXED) == 0 &&
            __atomic_compare_exchange_n(&lock->word, &free, 1, 0,
                                        __ATOMIC_ACQUIRE, __ATOMIC_RELAXED))
            return;
        if (++attempts < 32)
            continue;
        if (attempts == 32) {
            sched_yield();
        } else if (attempts == 64) {
            usleep(20);
            attempts = 0;
        }
    }
}

YK_HIDDEN void os_unfair_lock_lock(yk_unfair_lock *lock) {
    if (!lock)
        return;
    if (yk_use_system_lock()) {
        yk_unfair.lock(lock);
        return;
    }
    if (__atomic_compare_exchange_n(&lock->word, &(uint32_t){0}, 1, 0,
                                    __ATOMIC_ACQUIRE, __ATOMIC_RELAXED))
        return;
    yk_unfair_lock_slow(lock);
}

YK_HIDDEN int os_unfair_lock_trylock(yk_unfair_lock *lock) {
    uint32_t free = 0;
    if (!lock)
        return 0;
    if (yk_use_system_lock())
        return yk_unfair.trylock(lock);
    return __atomic_compare_exchange_n(&lock->word, &free, 1, 0,
                                       __ATOMIC_ACQUIRE, __ATOMIC_RELAXED);
}

YK_HIDDEN void os_unfair_lock_lock_with_options(yk_unfair_lock *lock,
                                                 uint32_t options) {
    /* iOS 12 exports the options entry but traps on Chromium's adaptive spin flag */
    (void)options;
    os_unfair_lock_lock(lock);
}

YK_HIDDEN void os_unfair_lock_unlock(yk_unfair_lock *lock) {
    if (!lock)
        return;
    if (yk_use_system_lock()) {
        yk_unfair.unlock(lock);
        return;
    }
    __atomic_store_n(&lock->word, 0, __ATOMIC_RELEASE);
}

YK_HIDDEN void os_unfair_lock_assert_owner(const yk_unfair_lock *lock) {
    if (__atomic_load_n(&yk_unfair_state, __ATOMIC_ACQUIRE) == 2)
        yk_unfair.assert_owner(lock);
}

YK_HIDDEN void os_unfair_lock_assert_not_owner(const yk_unfair_lock *lock) {
    if (__atomic_load_n(&yk_unfair_state, __ATOMIC_ACQUIRE) == 2)
        yk_unfair.assert_not_owner(lock);
}

YK_HIDDEN int CCRandomGenerateBytes(void *bytes, size_t count) {
    if (!bytes && count)
        return -1;
    arc4random_buf(bytes, count);
    return 0;
}

YK_HIDDEN int pthread_set_qos_class_self_np(qos_class_t qos, int priority) {
    YK_SYSTEM(pthread_set_qos_class_self_np);
    if (yk_system)
        return yk_system(qos, priority);
    (void)qos;
    (void)priority;
    return 0;
}

YK_HIDDEN qos_class_t qos_class_self(void) {
    YK_SYSTEM(qos_class_self);
    if (yk_system)
        return yk_system();
    return QOS_CLASS_UNSPECIFIED;
}

YK_HIDDEN pthread_override_t pthread_override_qos_class_start_np(
    pthread_t thread, qos_class_t qos, int priority) {
    YK_SYSTEM(pthread_override_qos_class_start_np);
    if (yk_system)
        return yk_system(thread, qos, priority);
    (void)thread;
    (void)qos;
    (void)priority;
    static int yk_override_token;
    return (pthread_override_t)&yk_override_token;
}

YK_HIDDEN int pthread_override_qos_class_end_np(pthread_override_t override) {
    YK_SYSTEM(pthread_override_qos_class_end_np);
    if (yk_system)
        return yk_system(override);
    (void)override;
    return 0;
}

YK_HIDDEN void abort_report_np(const char *format, ...) {
    char message[1024];
    va_list arguments;

    if (!format)
        format = "abort";
    va_start(arguments, format);
    vsnprintf(message, sizeof(message), format, arguments);
    va_end(arguments);
    fprintf(stderr, "%s\n", message);
    abort();
}

static const char *yk_path_at(int directory, const char *path,
                              char *buffer, size_t capacity) {
    if (!path) {
        errno = EFAULT;
        return NULL;
    }
    if (!*path) {
        errno = ENOENT;
        return NULL;
    }
    if (*path == '/' || directory == AT_FDCWD)
        return path;

    /* F_GETPATH writes up to PATH_MAX bytes and takes no size argument */
    if (capacity < PATH_MAX) {
        errno = ENAMETOOLONG;
        return NULL;
    }
    if (fcntl(directory, F_GETPATH, buffer) < 0)
        return NULL;
    size_t used = strnlen(buffer, capacity);
    size_t room = used < capacity ? capacity - used - 1 : 0;
    if (!room || strlcpy(buffer + used + 1, path, room) >= room) {
        errno = ENAMETOOLONG;
        return NULL;
    }
    buffer[used] = '/';
    return buffer;
}

YK_HIDDEN int openat(int directory, const char *path, int flags, ...) {
    int mode = 0;
    if (flags & O_CREAT) {
        va_list arguments;
        va_start(arguments, flags);
        mode = va_arg(arguments, int);
        va_end(arguments);
    }
    YK_SYSTEM(openat);
    if (yk_system)
        return yk_system(directory, path, flags, mode);
    char joined[PATH_MAX];
    path = yk_path_at(directory, path, joined, sizeof(joined));
    if (!path)
        return -1;
    return open(path, flags, mode);
}

YK_HIDDEN int fstatat(int directory, const char *path, struct stat *status,
                      int flags) {
    YK_SYSTEM(fstatat);
    if (yk_system)
        return yk_system(directory, path, status, flags);
    char joined[PATH_MAX];
    path = yk_path_at(directory, path, joined, sizeof(joined));
    if (!path)
        return -1;
    if (flags & ~AT_SYMLINK_NOFOLLOW) {
        errno = EINVAL;
        return -1;
    }
    return (flags & AT_SYMLINK_NOFOLLOW) ? lstat(path, status)
                                         : stat(path, status);
}

YK_HIDDEN int unlinkat(int directory, const char *path, int flags) {
    YK_SYSTEM(unlinkat);
    if (yk_system)
        return yk_system(directory, path, flags);
    char joined[PATH_MAX];
    path = yk_path_at(directory, path, joined, sizeof(joined));
    if (!path)
        return -1;
    return (flags & AT_REMOVEDIR) ? rmdir(path) : unlink(path);
}

YK_HIDDEN int mkdirat(int directory, const char *path, mode_t mode) {
    YK_SYSTEM(mkdirat);
    if (yk_system)
        return yk_system(directory, path, mode);
    char joined[PATH_MAX];
    path = yk_path_at(directory, path, joined, sizeof(joined));
    if (!path)
        return -1;
    return mkdir(path, mode);
}

YK_HIDDEN ssize_t readlinkat(int directory, const char *path, char *buffer,
                             size_t size) {
    YK_SYSTEM(readlinkat);
    if (yk_system)
        return yk_system(directory, path, buffer, size);
    char joined[PATH_MAX];
    path = yk_path_at(directory, path, joined, sizeof(joined));
    if (!path)
        return -1;
    return readlink(path, buffer, size);
}

YK_HIDDEN DIR *fdopendir(int descriptor) {
    YK_SYSTEM(fdopendir);
    if (yk_system)
        return yk_system(descriptor);
    char path[PATH_MAX];
    if (fcntl(descriptor, F_GETPATH, path) == -1)
        return NULL;
    DIR *directory = opendir(path);
    if (directory)
        close(descriptor);
    return directory;
}

#undef dirfd
YK_HIDDEN int dirfd(DIR *directory) {
    YK_SYSTEM(dirfd);
    if (yk_system)
        return yk_system(directory);
    return directory->__dd_fd;
}

int __ulock_wait(uint32_t operation, void *address, uint64_t value,
                 uint32_t timeout_microseconds);
int __ulock_wake(uint32_t operation, void *address, uint64_t wake_value);

YK_HIDDEN int __ulock_wait(uint32_t operation, void *address, uint64_t value,
                           uint32_t timeout_microseconds) {
    YK_SYSTEM(__ulock_wait);
    if (yk_system)
        return yk_system(operation, address, value, timeout_microseconds);
    (void)operation;
    (void)address;
    (void)value;
    usleep(timeout_microseconds && timeout_microseconds < 100
               ? timeout_microseconds
               : 100);
    return 0;
}

YK_HIDDEN int __ulock_wake(uint32_t operation, void *address,
                           uint64_t wake_value) {
    YK_SYSTEM(__ulock_wake);
    if (yk_system)
        return yk_system(operation, address, wake_value);
    (void)operation;
    (void)address;
    (void)wake_value;
    return 0;
}

typedef uint64_t yk_guard_id;
int change_fdguard_np(int descriptor, const yk_guard_id *guard,
                      unsigned guard_flags, const yk_guard_id *new_guard,
                      unsigned new_guard_flags, int *descriptor_flags);
int guarded_close_np(int descriptor, const yk_guard_id *guard);

YK_HIDDEN int change_fdguard_np(int descriptor, const yk_guard_id *guard,
                                unsigned guard_flags,
                                const yk_guard_id *new_guard,
                                unsigned new_guard_flags,
                                int *descriptor_flags) {
    YK_SYSTEM(change_fdguard_np);
    if (yk_system)
        return yk_system(descriptor, guard, guard_flags, new_guard,
                         new_guard_flags, descriptor_flags);
    (void)descriptor;
    (void)guard;
    (void)guard_flags;
    (void)new_guard;
    (void)new_guard_flags;
    (void)descriptor_flags;
    return 0;
}

YK_HIDDEN int guarded_close_np(int descriptor, const yk_guard_id *guard) {
    YK_SYSTEM(guarded_close_np);
    if (yk_system)
        return yk_system(descriptor, guard);
    (void)guard;
    return close(descriptor);
}

kern_return_t mach_vm_map(vm_map_t task, mach_vm_address_t *address,
                                     mach_vm_size_t size, mach_vm_offset_t mask,
                                     int flags, mem_entry_name_port_t object,
                                     memory_object_offset_t offset,
                                     boolean_t copy, vm_prot_t protection,
                                     vm_prot_t maximum_protection,
                                     vm_inherit_t inheritance);

YK_HIDDEN kern_return_t mach_vm_map(vm_map_t task, mach_vm_address_t *address,
                                    mach_vm_size_t size, mach_vm_offset_t mask,
                                    int flags, mem_entry_name_port_t object,
                                    memory_object_offset_t offset,
                                    boolean_t copy, vm_prot_t protection,
                                    vm_prot_t maximum_protection,
                                    vm_inherit_t inheritance) {
    YK_SYSTEM(mach_vm_map);
    if (yk_system)
        return yk_system(task, address, size, mask, flags, object, offset,
                         copy, protection, maximum_protection, inheritance);
#if defined(__arm__) && !defined(__arm64__)
    if (!address || *address > UINT32_MAX || size > UINT32_MAX ||
        mask > UINT32_MAX || offset > UINT32_MAX)
        return KERN_INVALID_ARGUMENT;
    vm_address_t address32 = (vm_address_t)*address;
    kern_return_t result =
        vm_map(task, &address32, (vm_size_t)size, (vm_address_t)mask, flags,
               object, (vm_offset_t)offset, copy, protection,
               maximum_protection, inheritance);
    if (result == KERN_SUCCESS)
        *address = address32;
    return result;
#else
    (void)task;
    (void)address;
    (void)size;
    (void)mask;
    (void)flags;
    (void)object;
    (void)offset;
    (void)copy;
    (void)protection;
    (void)maximum_protection;
    (void)inheritance;
    return KERN_INVALID_ARGUMENT;
#endif
}

YK_HIDDEN vm_size_t vm_kernel_page_size = 4096;

__attribute__((constructor)) static void yk_set_kernel_page_size(void) {
    const vm_size_t *real = (const vm_size_t *)dlsym(RTLD_DEFAULT, "vm_kernel_page_size");
    vm_kernel_page_size = real ? *real : vm_page_size;
}

int proc_regionfilename(int pid, uint64_t address, void *buffer,
                        uint32_t buffer_size);

YK_HIDDEN int proc_regionfilename(int pid, uint64_t address, void *buffer,
                                  uint32_t buffer_size) {
    YK_SYSTEM(proc_regionfilename);
    if (yk_system)
        return yk_system(pid, address, buffer, buffer_size);
    /* Chromium treats a zero length as an unavailable mapping name */
    if (buffer && buffer_size)
        ((char *)buffer)[0] = 0;
    errno = ENOSYS;
    return 0;
}

static char yk_log_token;

YK_HIDDEN void *_os_log_default = &yk_log_token;

YK_HIDDEN void *_os_log_create(const char *subsystem, const char *category) {
    (void)subsystem;
    (void)category;
    return &yk_log_token;
}

YK_HIDDEN void _os_log_internal(void *dso, void *log, uint8_t type,
                                const char *format, ...) {
    (void)dso;
    (void)log;
    (void)type;
    (void)format;
}

YK_HIDDEN void os_release(void *object) {
    if (!object || object == &yk_log_token)
        return;
    YK_SYSTEM(os_release);
    if (yk_system)
        yk_system(object);
}

/* a receive right with the requested queue limit and, optionally, a send
   right. the iOS 5 fallback cannot install a context guard */
YK_HIDDEN kern_return_t mach_port_construct(ipc_space_t task,
                                            mach_port_options_ptr_t options,
                                            mach_port_context_t context,
                                            mach_port_name_t *name) {
    YK_SYSTEM(mach_port_construct);
    if (yk_system)
        return yk_system(task, options, context, name);
    kern_return_t result =
        mach_port_allocate(task, MACH_PORT_RIGHT_RECEIVE, name);
    if (result != KERN_SUCCESS)
        return result;
    if (options->flags & MPO_QLIMIT) {
        mach_port_limits_t limits;
        limits.mpl_qlimit = options->mpl.mpl_qlimit;
        result = mach_port_set_attributes(task, *name, MACH_PORT_LIMITS_INFO,
                                          (mach_port_info_t)&limits,
                                          MACH_PORT_LIMITS_INFO_COUNT);
    }
    if (result == KERN_SUCCESS && (options->flags & MPO_INSERT_SEND_RIGHT)) {
        result = mach_port_insert_right(task, *name, *name,
                                        MACH_MSG_TYPE_MAKE_SEND);
    }
    if (result != KERN_SUCCESS) {
        mach_port_mod_refs(task, *name, MACH_PORT_RIGHT_RECEIVE, -1);
        *name = MACH_PORT_NULL;
    }
    return result;
}

void *dispatch_queue_create(const char *label, void *attributes);
void dispatch_set_target_queue(void *queue, void *target);

void *yk_dispatch_queue_create_with_target(const char *label, void *attributes,
                                           void *target)
    __asm__("_dispatch_queue_create_with_target$V2");

YK_HIDDEN void *yk_dispatch_queue_create_with_target(const char *label,
                                                     void *attributes,
                                                     void *target) {
    YK_SYSTEM_NAMED(yk_dispatch_queue_create_with_target, "dispatch_queue_create_with_target$V2");
    if (yk_system)
        return yk_system(label, attributes, target);
    void *queue = dispatch_queue_create(label, attributes);
    if (queue && target)
        dispatch_set_target_queue(queue, target);
    return queue;
}

typedef uint64_t yk_signpost_id;
bool os_signpost_enabled(void *log);
yk_signpost_id os_signpost_id_generate(void *log);
void _os_signpost_emit_with_name_impl(void *dso, void *log, uint8_t type,
                                      yk_signpost_id identifier,
                                      const char *name, const char *format,
                                      uint8_t *buffer, uint32_t size);

YK_HIDDEN bool os_signpost_enabled(void *log) {
    (void)log;
    return false;
}

YK_HIDDEN yk_signpost_id os_signpost_id_generate(void *log) {
    (void)log;
    return 0;
}

YK_HIDDEN void _os_signpost_emit_with_name_impl(void *dso, void *log,
                                                uint8_t type,
                                                yk_signpost_id identifier,
                                                const char *name,
                                                const char *format,
                                                uint8_t *buffer,
                                                uint32_t size) {
    (void)dso;
    (void)log;
    (void)type;
    (void)identifier;
    (void)name;
    (void)format;
    (void)buffer;
    (void)size;
}
