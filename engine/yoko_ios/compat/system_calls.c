/* libSystem entries absent from iOS 5. the engine is compiled for iOS 9 and
   linked for iOS 5, so older missing entries would be unbound or send the
   program to a null function. each definition is hidden, looks for the
   system's own at most once, and otherwise uses an older primitive */

#include <errno.h>
#include <mach/mach.h>
#include <pthread.h>
#include <pthread/qos.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

#include "compat.h"

YK_HIDDEN void *aligned_alloc(size_t alignment, size_t size) {
    if (!alignment || (alignment & (alignment - 1))) {
        errno = EINVAL;
        return NULL;
    }
    /* POSIX requires at least pointer alignment even for byte arrays */
    if (alignment <= sizeof(void *))
        return malloc(size);
    void *result;
    int status = posix_memalign(&result, alignment, size);
    if (!status)
        return result;
    errno = status;
    return NULL;
}

YK_HIDDEN int CCRandomGenerateBytes(void *bytes, size_t count) {
    if (!count)
        return 0;
    if (!bytes)
        return -1;
    arc4random_buf(bytes, count);
    return 0;
}

YK_HIDDEN int pthread_set_qos_class_self_np(qos_class_t qos, int priority) {
    YK_SYSTEM(pthread_set_qos_class_self_np);
    if (yk_system)
        return yk_system(qos, priority);
    return ENOTSUP;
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
    /* Chromium skips removal for a null override */
    errno = ENOTSUP;
    return NULL;
}

YK_HIDDEN int pthread_override_qos_class_end_np(pthread_override_t override) {
    YK_SYSTEM(pthread_override_qos_class_end_np);
    if (yk_system)
        return yk_system(override);
    return ENOTSUP;
}

YK_HIDDEN void abort_report_np(const char *format, ...) {
    if (format) {
        va_list arguments;
        va_start(arguments, format);
        vfprintf(stderr, format, arguments);
        va_end(arguments);
    } else {
        fputs("abort", stderr);
    }
    fputc('\n', stderr);
    abort();
}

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
    if (!address || (vm_address_t)*address != *address ||
        (vm_size_t)size != size || (vm_address_t)mask != mask ||
        (vm_offset_t)offset != offset)
        return KERN_INVALID_ARGUMENT;

    vm_address_t mapped = (vm_address_t)*address;
    kern_return_t status = vm_map(task, &mapped, (vm_size_t)size, (vm_address_t)mask,
                                  flags, object, (vm_offset_t)offset, copy,
                                  protection, maximum_protection, inheritance);
    if (status != KERN_SUCCESS)
        return status;
    *address = mapped;
    return KERN_SUCCESS;
}

YK_HIDDEN vm_size_t vm_kernel_page_size = 4096;

__attribute__((constructor)) static void yk_set_kernel_page_size(void) {
    const vm_size_t *kernel = dlsym(RTLD_DEFAULT, "vm_kernel_page_size");
    /* before iOS 7 kernel and task pages have the same size */
    vm_size_t bytes = kernel ? *kernel : vm_page_size;
    if (bytes && !(bytes & (bytes - 1)))
        vm_kernel_page_size = bytes;
}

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

/* OS_LOG_DEFAULT is the address of an opaque object, even on iOS 5
   where libSystem exports no logging objects */
YK_HIDDEN char _os_log_default;

static void *yk_native_log(void *log) {
    if (log != &_os_log_default)
        return log;
    static yk_symbol system_default;
    return yk_lookup(&system_default, "_os_log_default");
}

YK_HIDDEN void *_os_log_create(void *dso, const char *subsystem, const char *category) {
    YK_SYSTEM(_os_log_create);
    return yk_system ? yk_system(dso, subsystem, category) : &_os_log_default;
}

YK_HIDDEN void _os_log_internal(void *dso, void *log, uint8_t type,
                                const char *format, ...) {
    if (!format)
        return;
    /* printf cannot parse os_log privacy annotations. keep values private */
    void *destination = yk_native_log(log);
    YK_SYSTEM(_os_log_internal);
    if (destination && yk_system)
        yk_system(dso, destination, type, "%s", format);
    else
        fprintf(stderr, "os_log[%u] %s\n", (unsigned)type, format);
}

YK_HIDDEN void os_release(void *object) {
    if (object && object != &_os_log_default) {
        YK_SYSTEM(os_release);
        if (yk_system)
            yk_system(object);
    }
}

static kern_return_t yk_configure_port(ipc_space_t task, mach_port_name_t port,
                                        const mach_port_options_t *options) {
    if (options->flags & MPO_QLIMIT) {
        mach_port_limits_t limits = { .mpl_qlimit = options->mpl.mpl_qlimit };
        kern_return_t status = mach_port_set_attributes(
            task, port, MACH_PORT_LIMITS_INFO, (mach_port_info_t)&limits,
            MACH_PORT_LIMITS_INFO_COUNT);
        if (status != KERN_SUCCESS)
            return status;
    }
    if (!(options->flags & MPO_INSERT_SEND_RIGHT))
        return KERN_SUCCESS;
    return mach_port_insert_right(task, port, port, MACH_MSG_TYPE_MAKE_SEND);
}

YK_HIDDEN kern_return_t mach_port_construct(ipc_space_t task,
                                            mach_port_options_ptr_t options,
                                            mach_port_context_t context,
                                            mach_port_name_t *name) {
    if (!name || !options)
        return KERN_INVALID_ARGUMENT;
    YK_SYSTEM(mach_port_construct);
    if (yk_system)
        return yk_system(task, options, context, name);

    /* iOS 5 cannot enforce port guards. never publish a partially set up right */
    *name = MACH_PORT_NULL;
    mach_port_name_t port;
    kern_return_t status = mach_port_allocate(task, MACH_PORT_RIGHT_RECEIVE, &port);
    if (status != KERN_SUCCESS)
        return status;
    status = yk_configure_port(task, port, options);
    if (status == KERN_SUCCESS)
        *name = port;
    else
        mach_port_mod_refs(task, port, MACH_PORT_RIGHT_RECEIVE, -1);
    return status;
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

YK_HIDDEN bool os_signpost_enabled(void *log) {
    YK_SYSTEM(os_signpost_enabled);
    void *destination = yk_native_log(log);
    return destination && yk_system && yk_system(destination);
}

YK_HIDDEN uint64_t os_signpost_id_generate(void *log) {
    YK_SYSTEM(os_signpost_id_generate);
    void *destination = yk_native_log(log);
    return destination && yk_system ? yk_system(destination) : 0;
}

YK_HIDDEN void _os_signpost_emit_with_name_impl(
    void *dso, void *log, uint8_t type, uint64_t identifier, const char *name,
    const char *format, uint8_t *buffer, uint32_t size) {
    YK_SYSTEM(_os_signpost_emit_with_name_impl);
    void *destination = yk_native_log(log);
    if (destination && yk_system)
        yk_system(dso, destination, type, identifier, name, format, buffer, size);
}
