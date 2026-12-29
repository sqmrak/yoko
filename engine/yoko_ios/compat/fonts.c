#include <CoreText/CoreText.h>
#include <CoreGraphics/CGDataProvider.h>
#include <CoreGraphics/CGFont.h>

#include "compat.h"

/* use the SDK declarations for the ABI without importing iOS 7 symbols */
YK_HIDDEN __typeof__(CTFontCreateForStringWithLanguage) yk_language_font
    __asm__("_CTFontCreateForStringWithLanguage");
YK_HIDDEN __typeof__(CTFontManagerCreateFontDescriptorFromData) yk_data_descriptor
    __asm__("_CTFontManagerCreateFontDescriptorFromData");

CTFontRef yk_language_font(CTFontRef font, CFStringRef text, CFRange range,
                           CFStringRef language) {
    YK_SYSTEM_NAMED(yk_language_font, "CTFontCreateForStringWithLanguage");
    return yk_system ? yk_system(font, text, range, language)
                     : CTFontCreateForString(font, text, range);
}

static CTFontDescriptorRef yk_graphics_descriptor(CGFontRef face) {
    /* the descriptor must resolve by name after Skia releases the font data */
    CFErrorRef error = NULL;
    if (!CTFontManagerRegisterGraphicsFont(face, &error) && error)
        CFRelease(error);
    CTFontRef text = CTFontCreateWithGraphicsFont(face, 0, NULL, NULL);
    if (!text)
        return NULL;
    CTFontDescriptorRef result = CTFontCopyFontDescriptor(text);
    CFRelease(text);
    return result;
}

CTFontDescriptorRef yk_data_descriptor(CFDataRef bytes) {
    if (!bytes || !CFDataGetLength(bytes))
        return NULL;
    /* iOS 7 crashes in the descriptor API on some downloaded fonts */
    if (kCFCoreFoundationVersionNumber >= kCFCoreFoundationVersionNumber_iOS_8_0) {
        YK_SYSTEM_NAMED(yk_data_descriptor, "CTFontManagerCreateFontDescriptorFromData");
        if (yk_system)
            return yk_system(bytes);
    }
    CGDataProviderRef source = CGDataProviderCreateWithCFData(bytes);
    if (!source)
        return NULL;
    CGFontRef face = CGFontCreateWithDataProvider(source);
    CGDataProviderRelease(source);
    if (!face)
        return NULL;
    CTFontDescriptorRef descriptor = yk_graphics_descriptor(face);
    CGFontRelease(face);
    return descriptor;
}
