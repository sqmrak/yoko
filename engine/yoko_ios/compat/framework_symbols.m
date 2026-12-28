/* data keys and functions from newer frameworks. keys carry the system's
   values because CFString keys compare by value; functions forward to the
   running system and otherwise use the older API */

#if __has_feature(objc_arc)
#error The compatibility layer is built without ARC
#endif

#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CGFont.h>
#include <CoreGraphics/CGGeometry.h>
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

typedef const struct __CTFont *CTFontRef;
typedef const struct __CTFontDescriptor *CTFontDescriptorRef;

bool CTFontManagerRegisterGraphicsFont(CGFontRef font, CFErrorRef *error);
CTFontRef CTFontCreateWithGraphicsFont(CGFontRef font, CGFloat size,
                                       const void *matrix,
                                       CTFontDescriptorRef attributes);
CTFontDescriptorRef CTFontCopyFontDescriptor(CTFontRef font);
CTFontRef CTFontCreateForString(CTFontRef font, CFStringRef string,
                                CFRange range);

static CGFontRef yk_font_from_data(CFDataRef data) {
    CGDataProviderRef provider = CGDataProviderCreateWithCFData(data);
    if (!provider)
        return NULL;
    CGFontRef graphics = CGFontCreateWithDataProvider(provider);
    CGDataProviderRelease(provider);
    return graphics;
}

YK_HIDDEN CTFontDescriptorRef
CTFontManagerCreateFontDescriptorFromData(CFDataRef data) {
    if (!data || CFDataGetLength(data) == 0)
        return NULL;
    YK_SYSTEM(CTFontManagerCreateFontDescriptorFromData);
    /* iOS 7 can crash when CoreText builds a descriptor from web font data */
    if (yk_system && kCFCoreFoundationVersionNumber >= kCFCoreFoundationVersionNumber_iOS_8_0)
        return yk_system(data);
    CGFontRef graphics = yk_font_from_data(data);
    if (!graphics)
        return NULL;
    /* registration can fail for a font already known to the process */
    CTFontManagerRegisterGraphicsFont(graphics, NULL);
    CTFontRef font = CTFontCreateWithGraphicsFont(graphics, 0, NULL, NULL);
    CGFontRelease(graphics);
    if (!font)
        return NULL;
    CTFontDescriptorRef descriptor = CTFontCopyFontDescriptor(font);
    CFRelease(font);
    return descriptor;
}

YK_HIDDEN CTFontRef CTFontCreateForStringWithLanguage(CTFontRef current,
                                                       CFStringRef string,
                                                       CFRange range,
                                                       CFStringRef language) {
    YK_SYSTEM(CTFontCreateForStringWithLanguage);
    if (yk_system)
        return yk_system(current, string, range, language);
    return CTFontCreateForString(current, string, range);
}

typedef struct __SecTrust *SecTrustRef;
typedef struct __SecCertificate *SecCertificateRef;
typedef uint32_t SecTrustResultType;

CFIndex SecTrustGetCertificateCount(SecTrustRef trust);
SecCertificateRef SecTrustGetCertificateAtIndex(SecTrustRef trust, CFIndex index);
OSStatus SecTrustEvaluate(SecTrustRef trust, SecTrustResultType *result);

YK_HIDDEN CFArrayRef SecTrustCopyCertificateChain(SecTrustRef trust) {
    YK_SYSTEM(SecTrustCopyCertificateChain);
    if (yk_system)
        return yk_system(trust);
    if (!trust)
        return NULL;
    CFIndex count = SecTrustGetCertificateCount(trust);
    if (count < 0)
        return NULL;
    CFMutableArrayRef chain =
        CFArrayCreateMutable(kCFAllocatorDefault, count, &kCFTypeArrayCallBacks);
    if (!chain)
        return NULL;
    for (CFIndex index = 0; index < count; ++index) {
        SecCertificateRef certificate =
            SecTrustGetCertificateAtIndex(trust, index);
        if (!certificate) {
            CFRelease(chain);
            return NULL;
        }
        CFArrayAppendValue(chain, certificate);
    }
    return chain;
}

YK_HIDDEN OSStatus SecTrustGetTrustResult(SecTrustRef trust,
                                           SecTrustResultType *result) {
    YK_SYSTEM(SecTrustGetTrustResult);
    if (yk_system)
        return yk_system(trust, result);
    return SecTrustEvaluate(trust, result);
}

YK_HIDDEN OSStatus SecTrustSetOCSPResponse(SecTrustRef trust,
                                            CFTypeRef response) {
    YK_SYSTEM(SecTrustSetOCSPResponse);
    if (yk_system)
        return yk_system(trust, response);
    (void)trust;
    (void)response;
    /* iOS 5 cannot retain a stapled response, evaluation remains authoritative */
    return 0;
}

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
