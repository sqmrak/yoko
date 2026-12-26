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

YK_HIDDEN const CFStringRef kIOSurfaceAllocSize = CFSTR("IOSurfaceAllocSize");
YK_HIDDEN const CFStringRef kIOSurfaceWidth = CFSTR("IOSurfaceWidth");
YK_HIDDEN const CFStringRef kIOSurfaceHeight = CFSTR("IOSurfaceHeight");
YK_HIDDEN const CFStringRef kIOSurfaceBytesPerRow =
    CFSTR("IOSurfaceBytesPerRow");
YK_HIDDEN const CFStringRef kIOSurfaceBytesPerElement =
    CFSTR("IOSurfaceBytesPerElement");
YK_HIDDEN const CFStringRef kIOSurfacePixelFormat =
    CFSTR("IOSurfacePixelFormat");
YK_HIDDEN const CFStringRef kIOSurfacePlaneInfo = CFSTR("IOSurfacePlaneInfo");
YK_HIDDEN const CFStringRef kIOSurfacePlaneWidth = CFSTR("IOSurfacePlaneWidth");
YK_HIDDEN const CFStringRef kIOSurfacePlaneHeight =
    CFSTR("IOSurfacePlaneHeight");
YK_HIDDEN const CFStringRef kIOSurfacePlaneBytesPerRow =
    CFSTR("IOSurfacePlaneBytesPerRow");
YK_HIDDEN const CFStringRef kIOSurfacePlaneOffset =
    CFSTR("IOSurfacePlaneOffset");
YK_HIDDEN const CFStringRef kIOSurfacePlaneSize = CFSTR("IOSurfacePlaneSize");
YK_HIDDEN const CFStringRef kIOSurfacePlaneBytesPerElement =
    CFSTR("IOSurfacePlaneBytesPerElement");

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
YK_IO_FORWARD(size_t, IOSurfaceGetAllocSize, (yk_iosurface surface),
              (surface), 0)
YK_IO_FORWARD(size_t, IOSurfaceGetWidth, (yk_iosurface surface), (surface), 0)
YK_IO_FORWARD(size_t, IOSurfaceGetHeight, (yk_iosurface surface), (surface), 0)
YK_IO_FORWARD(size_t, IOSurfaceGetBytesPerElement, (yk_iosurface surface),
              (surface), 0)
YK_IO_FORWARD(uint32_t, IOSurfaceGetPixelFormat, (yk_iosurface surface),
              (surface), 0)
YK_IO_FORWARD(void *, IOSurfaceGetBaseAddress, (yk_iosurface surface),
              (surface), NULL)
YK_IO_FORWARD(size_t, IOSurfaceGetPlaneCount, (yk_iosurface surface),
              (surface), 0)
YK_IO_FORWARD(size_t, IOSurfaceGetWidthOfPlane,
              (yk_iosurface surface, size_t plane), (surface, plane), 0)
YK_IO_FORWARD(size_t, IOSurfaceGetHeightOfPlane,
              (yk_iosurface surface, size_t plane), (surface, plane), 0)
YK_IO_FORWARD(size_t, IOSurfaceGetBytesPerElementOfPlane,
              (yk_iosurface surface, size_t plane), (surface, plane), 0)
YK_IO_FORWARD(size_t, IOSurfaceGetBytesPerRowOfPlane,
              (yk_iosurface surface, size_t plane), (surface, plane), 0)
YK_IO_FORWARD(void *, IOSurfaceGetBaseAddressOfPlane,
              (yk_iosurface surface, size_t plane), (surface, plane), NULL)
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
    size_t (*alignment_of)(CFStringRef) =
        (size_t (*)(CFStringRef))dlsym(RTLD_DEFAULT,
                                        "IOSurfaceGetPropertyAlignment");
    size_t alignment = alignment_of ? alignment_of(property) : 1;
    if (alignment <= 1)
        return value;
    size_t remainder = value % alignment;
    if (!remainder)
        return value;
    if (value > SIZE_MAX - (alignment - remainder))
        return SIZE_MAX;
    return value + alignment - remainder;
}
