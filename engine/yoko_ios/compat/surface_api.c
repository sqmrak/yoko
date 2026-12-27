/* IOSurface lives only in the private framework before iOS 11. the public
   framework is weak-linked and absent there, so the engine's references
   would be null. each wrapper finds the function in the loaded image, the
   public implementation first, and reports failure when neither exists */

#include <CoreFoundation/CoreFoundation.h>
#include <mach/mach.h>
#include <stdint.h>

#include "compat.h"

typedef struct __IOSurface *yk_iosurface;
typedef uint32_t yk_iosurface_id;
typedef int32_t yk_iosurface_result;

#define YK_IO_UNSUPPORTED ((yk_iosurface_result)0xE00002C7)

#define YK_SURFACE_KEY(field) \
    YK_HIDDEN const CFStringRef kIOSurface##field = CFSTR("IOSurface" #field)

YK_SURFACE_KEY(AllocSize);
YK_SURFACE_KEY(Width);
YK_SURFACE_KEY(Height);
YK_SURFACE_KEY(BytesPerRow);
YK_SURFACE_KEY(BytesPerElement);
YK_SURFACE_KEY(PixelFormat);
YK_SURFACE_KEY(PlaneInfo);
YK_SURFACE_KEY(PlaneWidth);
YK_SURFACE_KEY(PlaneHeight);
YK_SURFACE_KEY(PlaneBytesPerRow);
YK_SURFACE_KEY(PlaneOffset);
YK_SURFACE_KEY(PlaneSize);
YK_SURFACE_KEY(PlaneBytesPerElement);

#define YK_IO_FORWARD(type, name, params, args, fallback) \
    YK_HIDDEN type name params;                           \
    YK_HIDDEN type name params {                          \
        YK_SYSTEM(name);                                  \
        if (yk_system)                                    \
            return yk_system args;                        \
        return fallback;                                  \
    }

#define YK_IO_FORWARD_VOID(name, params, args) \
    YK_HIDDEN void name params;                \
    YK_HIDDEN void name params {               \
        YK_SYSTEM(name);                       \
        if (yk_system)                         \
            yk_system args;                    \
    }

YK_IO_FORWARD(yk_iosurface, IOSurfaceCreate, (CFDictionaryRef properties),
              (properties), NULL)
YK_IO_FORWARD(yk_iosurface_id, IOSurfaceGetID, (yk_iosurface surface),
              (surface), 0)
YK_IO_FORWARD(mach_port_t, IOSurfaceCreateMachPort, (yk_iosurface surface),
              (surface), MACH_PORT_NULL)
YK_IO_FORWARD(yk_iosurface, IOSurfaceLookupFromMachPort, (mach_port_t port),
              (port), NULL)

#define YK_SURFACE_FIELD(type, field) \
    YK_IO_FORWARD(type, IOSurfaceGet##field, (yk_iosurface surface), (surface), 0)
#define YK_PLANE_FIELD(type, field) \
    YK_IO_FORWARD(type, IOSurfaceGet##field##OfPlane, \
                  (yk_iosurface surface, size_t index), (surface, index), 0)

YK_SURFACE_FIELD(size_t, AllocSize)
YK_SURFACE_FIELD(uint32_t, PixelFormat)
YK_SURFACE_FIELD(size_t, PlaneCount)

#define YK_SHARED_FIELD(type, field) \
    YK_SURFACE_FIELD(type, field) \
    YK_PLANE_FIELD(type, field)

YK_SHARED_FIELD(void *, BaseAddress)
YK_SHARED_FIELD(size_t, Width)
YK_SHARED_FIELD(size_t, Height)
YK_SHARED_FIELD(size_t, BytesPerElement)
YK_PLANE_FIELD(size_t, BytesPerRow)

YK_IO_FORWARD(yk_iosurface_result, IOSurfaceLock,
              (yk_iosurface surface, uint32_t options, uint32_t *seed),
              (surface, options, seed), YK_IO_UNSUPPORTED)
YK_IO_FORWARD(yk_iosurface_result, IOSurfaceUnlock,
              (yk_iosurface surface, uint32_t options, uint32_t *seed),
              (surface, options, seed), YK_IO_UNSUPPORTED)
YK_IO_FORWARD_VOID(IOSurfaceIncrementUseCount, (yk_iosurface surface), (surface))
YK_IO_FORWARD_VOID(IOSurfaceDecrementUseCount, (yk_iosurface surface), (surface))
YK_IO_FORWARD(Boolean, IOSurfaceIsInUse, (yk_iosurface surface), (surface),
              false)
YK_IO_FORWARD_VOID(IOSurfaceSetValue,
                   (yk_iosurface surface, CFStringRef key, CFTypeRef value),
                   (surface, key, value))
YK_IO_FORWARD(kern_return_t, IOSurfaceSetPurgeable,
              (yk_iosurface surface, uint32_t state, uint32_t *old_state),
              (surface, state, old_state), YK_IO_UNSUPPORTED)

YK_HIDDEN size_t IOSurfaceAlignProperty(CFStringRef property, size_t value);
YK_HIDDEN size_t IOSurfaceAlignProperty(CFStringRef property, size_t value) {
    YK_SYSTEM(IOSurfaceAlignProperty);
    if (yk_system)
        return yk_system(property, value);
    typedef size_t (*alignment_fn)(CFStringRef);
    static yk_symbol alignment;
    alignment_fn query = (alignment_fn)yk_lookup(&alignment, "IOSurfaceGetPropertyAlignment");
    size_t unit = query ? query(property) : 0;
    if (unit < 2)
        return value;
    size_t padding = (unit - value % unit) % unit;
    return padding > SIZE_MAX - value ? SIZE_MAX : value + padding;
}
