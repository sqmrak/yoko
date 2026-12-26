/* CoreFoundation calls absent from iOS 5. the hidden definition forwards
   to the running system's own function when it has one */

#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>

#include "compat.h"

YK_HIDDEN void CFRunLoopTimerSetTolerance(CFRunLoopTimerRef timer,
                                           CFTimeInterval tolerance) {
    YK_SYSTEM(CFRunLoopTimerSetTolerance);
    if (yk_system)
        yk_system(timer, tolerance);
}
