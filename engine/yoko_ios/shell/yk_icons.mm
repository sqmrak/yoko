#include "yoko_ios/shell/yk_icons.h"

UIImage *YKIcon(NSString *name, UIColor *color) {
    if (![name length])
        return nil;
    // tab strip updates reuse the same tinted glyph for every close button
    // one x to close them all, if you ever get around to it
    static NSCache *tinted;
    NSArray *key = nil;
    if (color) {
        if (!tinted) {
            tinted = [[NSCache alloc] init];
            tinted.countLimit = 48;
            tinted.totalCostLimit = 512 * 1024;
        }
        key = @[name, color];
        UIImage *cached = [tinted objectForKey:key];
        if (cached)
            return cached;
    }
    // if you came looking for the chrome icons, NOTICE has the build numbers. saved you a shitload of scrolling :3
    UIImage *glyph = [UIImage imageNamed:[@"glyph-" stringByAppendingString:name]];
    if (!glyph)
        return nil;
    if (!color)
        return glyph;
    CGSize size = glyph.size;
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (!context) {
        UIGraphicsEndImageContext();
        return glyph;
    }
    CGRect rect = CGRectMake(0, 0, size.width, size.height);
    // UIKit draws the glyph upright, unlike a raw CGImage mask
    [glyph drawInRect:rect];
    CGContextSetBlendMode(context, kCGBlendModeSourceIn);
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextFillRect(context, rect);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (image.CGImage) {
        size_t bytes = CGImageGetBytesPerRow(image.CGImage) * CGImageGetHeight(image.CGImage);
        [tinted setObject:image forKey:key cost:bytes];
    }
    return image ? image : glyph;
}

UIImage *YKLogo(NSString *name) {
    UIImage *logo = [UIImage imageNamed:[@"logo-" stringByAppendingString:name]];
    if (!logo)
        return nil;
    if (![name isEqualToString:@"bing"])
        return [UIImage imageWithCGImage:logo.CGImage scale:CGImageGetWidth(logo.CGImage) / 24.0
                            orientation:UIImageOrientationUp];
    // the Bing mark fills a square source, its original aspect ratio is 3:4
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(24, 24), NO, 0);
    if (!UIGraphicsGetCurrentContext()) {
        UIGraphicsEndImageContext();
        return nil;
    }
    [logo drawInRect:CGRectMake(3, 0, 18, 24)];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}
