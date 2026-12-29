#include <CoreFoundation/CoreFoundation.h>
#include <mach/mach.h>
#include <stdbool.h>
#include <stdint.h>

#include "compat.h"

/* iOS 5 provides IOSurface through a private image. a missing lock or
   unlock must disable both operations before Chromium maps a surface */
typedef struct __IOSurface *yk_surface;
enum { yk_surface_unsupported = (int32_t)0xe00002c7 };

#define YK_PROPERTY(name) \
    YK_HIDDEN const CFStringRef kIOSurface##name = CFSTR("IOSurface" #name)

#define YK_DIMENSION(name) \
    YK_PROPERTY(name); \
    YK_PROPERTY(Plane##name)

YK_DIMENSION(Width);
YK_DIMENSION(Height);
YK_DIMENSION(BytesPerElement);
YK_DIMENSION(BytesPerRow);
YK_PROPERTY(PixelFormat);
YK_PROPERTY(AllocSize);
YK_PROPERTY(PlaneInfo);
YK_PROPERTY(PlaneOffset);
YK_PROPERTY(PlaneSize);

YK_HIDDEN yk_surface IOSurfaceCreate(CFDictionaryRef options) {
    YK_SYSTEM(IOSurfaceCreate);
    return yk_system ? yk_system(options) : NULL;
}

YK_HIDDEN uint32_t IOSurfaceGetID(yk_surface surface) {
    YK_SYSTEM(IOSurfaceGetID);
    return yk_system ? yk_system(surface) : 0;
}

typedef kern_return_t (*yk_surface_access)(yk_surface, uint32_t, uint32_t *);

static kern_return_t yk_surface_map(yk_surface surface, uint32_t flags,
                                    uint32_t *seed, bool acquire) {
    static yk_symbol lock, unlock;
    yk_surface_access begin = (yk_surface_access)yk_lookup(&lock, "IOSurfaceLock");
    yk_surface_access end = (yk_surface_access)yk_lookup(&unlock, "IOSurfaceUnlock");
    if (!begin || !end)
        return yk_surface_unsupported;
    return (acquire ? begin : end)(surface, flags, seed);
}

YK_HIDDEN kern_return_t IOSurfaceLock(yk_surface surface, uint32_t flags, uint32_t *seed) {
    return yk_surface_map(surface, flags, seed, true);
}

YK_HIDDEN kern_return_t IOSurfaceUnlock(yk_surface surface, uint32_t flags, uint32_t *seed) {
    return yk_surface_map(surface, flags, seed, false);
}

#define YK_BUFFER_READER(type, field) \
    YK_HIDDEN type IOSurfaceGet##field(yk_surface surface) { \
        YK_SYSTEM(IOSurfaceGet##field); \
        return yk_system ? yk_system(surface) : 0; \
    }

#define YK_PLANE_READER(type, field) \
    YK_HIDDEN type IOSurfaceGet##field##OfPlane(yk_surface surface, size_t plane) { \
        YK_SYSTEM(IOSurfaceGet##field##OfPlane); \
        return yk_system ? yk_system(surface, plane) : 0; \
    }

YK_BUFFER_READER(size_t, AllocSize)
YK_BUFFER_READER(size_t, Width)
YK_BUFFER_READER(size_t, Height)
YK_BUFFER_READER(size_t, BytesPerElement)
YK_BUFFER_READER(void *, BaseAddress)
YK_BUFFER_READER(uint32_t, PixelFormat)
YK_BUFFER_READER(size_t, PlaneCount)
YK_PLANE_READER(size_t, Width)
YK_PLANE_READER(size_t, Height)
YK_PLANE_READER(size_t, BytesPerElement)
YK_PLANE_READER(size_t, BytesPerRow)
YK_PLANE_READER(void *, BaseAddress)

YK_HIDDEN void IOSurfaceSetValue(yk_surface surface, CFStringRef key, CFTypeRef value) {
    YK_SYSTEM(IOSurfaceSetValue);
    if (yk_system)
        yk_system(surface, key, value);
}

YK_HIDDEN mach_port_t IOSurfaceCreateMachPort(yk_surface surface) {
    YK_SYSTEM(IOSurfaceCreateMachPort);
    return yk_system ? yk_system(surface) : MACH_PORT_NULL;
}

YK_HIDDEN yk_surface IOSurfaceLookupFromMachPort(mach_port_t port) {
    YK_SYSTEM(IOSurfaceLookupFromMachPort);
    return yk_system ? yk_system(port) : NULL;
}

YK_HIDDEN size_t IOSurfaceAlignProperty(CFStringRef key, size_t bytes) {
    YK_SYSTEM(IOSurfaceAlignProperty);
    if (yk_system)
        return yk_system(key, bytes);
    static yk_symbol property_alignment;
    size_t (*alignment)(CFStringRef) = yk_lookup(&property_alignment, "IOSurfaceGetPropertyAlignment");
    size_t multiple = alignment ? alignment(key) : 0;
    if (!multiple || !(bytes % multiple))
        return bytes;
    size_t extra = multiple - bytes % multiple;
    return bytes <= SIZE_MAX - extra ? bytes + extra : bytes;
}

static void yk_surface_use(yk_surface surface, bool increment) {
    static yk_symbol add, remove;
    void (*retain)(yk_surface) = yk_lookup(&add, "IOSurfaceIncrementUseCount");
    void (*release)(yk_surface) = yk_lookup(&remove, "IOSurfaceDecrementUseCount");
    if (retain && release)
        (increment ? retain : release)(surface);
}

YK_HIDDEN void IOSurfaceIncrementUseCount(yk_surface surface) {
    yk_surface_use(surface, true);
}

YK_HIDDEN void IOSurfaceDecrementUseCount(yk_surface surface) {
    yk_surface_use(surface, false);
}

YK_HIDDEN Boolean IOSurfaceIsInUse(yk_surface surface) {
    YK_SYSTEM(IOSurfaceIsInUse);
    return yk_system && yk_system(surface);
}

YK_HIDDEN kern_return_t IOSurfaceSetPurgeable(yk_surface surface, uint32_t state,
                                              uint32_t *previous) {
    YK_SYSTEM(IOSurfaceSetPurgeable);
    return yk_system ? yk_system(surface, state, previous) : yk_surface_unsupported;
}
