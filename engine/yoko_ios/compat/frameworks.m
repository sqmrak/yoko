/* data keys and functions from newer frameworks. keys carry the system's
   values because CFString keys compare by value; functions forward to the
   running system and otherwise use the older API */

#if __has_feature(objc_arc)
#error The compatibility layer is built without ARC
#endif

#include <CoreFoundation/CoreFoundation.h>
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

typedef struct CGDataProvider *CGDataProviderRef;
typedef struct CGFont *CGFontRef;
typedef const struct __CTFont *CTFontRef;
typedef const struct __CTFontDescriptor *CTFontDescriptorRef;

CGDataProviderRef CGDataProviderCreateWithCFData(CFDataRef data);
void CGDataProviderRelease(CGDataProviderRef provider);
CGFontRef CGFontCreateWithDataProvider(CGDataProviderRef provider);
void CGFontRelease(CGFontRef font);
bool CTFontManagerRegisterGraphicsFont(CGFontRef font, CFErrorRef *error);
CTFontRef CTFontCreateWithGraphicsFont(CGFontRef font, CGFloat size,
                                       const void *matrix,
                                       CTFontDescriptorRef attributes);
CTFontDescriptorRef CTFontCopyFontDescriptor(CTFontRef font);
CTFontRef CTFontCreateForString(CTFontRef font, CFStringRef string,
                                CFRange range);

YK_HIDDEN CTFontDescriptorRef
CTFontManagerCreateFontDescriptorFromData(CFDataRef data) {
    YK_SYSTEM(CTFontManagerCreateFontDescriptorFromData);
    if (yk_system && kCFCoreFoundationVersionNumber >= 1140.1)
        return yk_system(data);
    CGDataProviderRef provider = CGDataProviderCreateWithCFData(data);
    if (!provider)
        return NULL;
    CGFontRef graphics = CGFontCreateWithDataProvider(provider);
    CGDataProviderRelease(provider);
    if (!graphics)
        return NULL;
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
    CFIndex count = SecTrustGetCertificateCount(trust);
    CFMutableArrayRef chain =
        CFArrayCreateMutable(kCFAllocatorDefault, count, &kCFTypeArrayCallBacks);
    if (!chain)
        return NULL;
    for (CFIndex index = 0; index < count; ++index) {
        SecCertificateRef certificate =
            SecTrustGetCertificateAtIndex(trust, index);
        if (certificate)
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
YK_HIDDEN const CFStringRef kCMFormatDescriptionColorPrimaries_DCI_P3 = CFSTR("DCI_P3");
YK_HIDDEN const CFStringRef kCMFormatDescriptionColorPrimaries_ITU_R_2020 = CFSTR("ITU_R_2020");
YK_HIDDEN const CFStringRef kCMFormatDescriptionColorPrimaries_P3_D65 = CFSTR("P3_D65");
YK_HIDDEN const CFStringRef kCMFormatDescriptionTransferFunction_ITU_R_2020 = CFSTR("ITU_R_2020");
YK_HIDDEN const CFStringRef kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG = CFSTR("ITU_R_2100_HLG");
YK_HIDDEN const CFStringRef kCMFormatDescriptionTransferFunction_Linear = CFSTR("Linear");
YK_HIDDEN const CFStringRef kCMFormatDescriptionTransferFunction_SMPTE_ST_2084_PQ = CFSTR("SMPTE_ST_2084_PQ");
YK_HIDDEN const CFStringRef kCMFormatDescriptionTransferFunction_SMPTE_ST_428_1 = CFSTR("SMPTE_ST_428_1");
YK_HIDDEN const CFStringRef kCMFormatDescriptionTransferFunction_sRGB = CFSTR("sRGB");
YK_HIDDEN const CFStringRef kCMFormatDescriptionYCbCrMatrix_ITU_R_2020 = CFSTR("ITU_R_2020");
YK_HIDDEN const CFStringRef kCVImageBufferColorPrimaries_DCI_P3 = CFSTR("DCI_P3");
YK_HIDDEN const CFStringRef kCVImageBufferColorPrimaries_ITU_R_2020 = CFSTR("ITU_R_2020");
YK_HIDDEN const CFStringRef kCVImageBufferColorPrimaries_P3_D65 = CFSTR("P3_D65");
YK_HIDDEN const CFStringRef kCVImageBufferTransferFunction_ITU_R_2020 = CFSTR("ITU_R_2020");
YK_HIDDEN const CFStringRef kCVImageBufferTransferFunction_ITU_R_2100_HLG = CFSTR("ITU_R_2100_HLG");
YK_HIDDEN const CFStringRef kCVImageBufferTransferFunction_Linear = CFSTR("Linear");
YK_HIDDEN const CFStringRef kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ = CFSTR("SMPTE_ST_2084_PQ");
YK_HIDDEN const CFStringRef kCVImageBufferTransferFunction_SMPTE_ST_428_1 = CFSTR("SMPTE_ST_428_1");
YK_HIDDEN const CFStringRef kCVImageBufferTransferFunction_sRGB = CFSTR("sRGB");
YK_HIDDEN const CFStringRef kCVImageBufferYCbCrMatrix_ITU_R_2020 = CFSTR("ITU_R_2020");
#endif
