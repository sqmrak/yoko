/* data keys and functions from newer frameworks. keys carry the system's
   values because CFString keys compare by value; functions forward to the
   running system and otherwise use the older API */

#if __has_feature(objc_arc)
#error The compatibility layer is built without ARC
#endif

#include <CoreFoundation/CoreFoundation.h>
#include <stdbool.h>
#include <stdint.h>

#include "compat.h"

/* iOS 6 dyld aborts on a lazy call into the missing Metal framework */
YK_HIDDEN id MTLCreateSystemDefaultDevice(void) {
    YK_SYSTEM(MTLCreateSystemDefaultDevice);
    return yk_system ? yk_system() : nil;
}

YK_HIDDEN const CFStringRef NSFontAttributeName = CFSTR("NSFont");
YK_HIDDEN const CFStringRef NSURLIsExcludedFromBackupKey =
    CFSTR("NSURLIsExcludedFromBackupKey");
YK_HIDDEN const CFStringRef kCGColorSpaceSRGB = CFSTR("kCGColorSpaceSRGB");

#if defined(__arm__)
/* the 5.1 SDK lacks the attributed text key and the wide colour strings
   that Chromium reads even when comparing a standard video profile */
YK_HIDDEN const CFStringRef NSForegroundColorAttributeName = CFSTR("NSColor");
#define YK_VIDEO_KEY(key, value) \
    YK_HIDDEN const CFStringRef kCMFormatDescription##key = CFSTR(value); \
    YK_HIDDEN const CFStringRef kCVImageBuffer##key = CFSTR(value)

YK_VIDEO_KEY(ColorPrimaries_DCI_P3, "DCI_P3");
YK_VIDEO_KEY(ColorPrimaries_ITU_R_2020, "ITU_R_2020");
YK_VIDEO_KEY(ColorPrimaries_P3_D65, "P3_D65");
YK_VIDEO_KEY(TransferFunction_ITU_R_2020, "ITU_R_2020");
YK_VIDEO_KEY(TransferFunction_ITU_R_2100_HLG, "ITU_R_2100_HLG");
YK_VIDEO_KEY(TransferFunction_Linear, "Linear");
YK_VIDEO_KEY(TransferFunction_SMPTE_ST_2084_PQ, "SMPTE_ST_2084_PQ");
YK_VIDEO_KEY(TransferFunction_SMPTE_ST_428_1, "SMPTE_ST_428_1");
YK_VIDEO_KEY(TransferFunction_sRGB, "sRGB");
YK_VIDEO_KEY(YCbCrMatrix_ITU_R_2020, "ITU_R_2020");
#endif

/* iOS 14 has only the borrowed attachment, Chromium releases the copy */
extern CFTypeRef CVBufferGetAttachment(const void *buffer, CFStringRef key, uint32_t *mode);

YK_HIDDEN CFTypeRef CVBufferCopyAttachment(const void *buffer, CFStringRef key, uint32_t *mode) {
    YK_SYSTEM(CVBufferCopyAttachment);
    if (yk_system)
        return yk_system(buffer, key, mode);
    CFTypeRef value = CVBufferGetAttachment(buffer, key, mode);
    return value ? CFRetain(value) : NULL;
}
