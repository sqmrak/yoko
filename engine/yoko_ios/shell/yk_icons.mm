#include "yoko_ios/shell/yk_icons.h"

static UIImage *YKImage(NSString *name, UIColor *color) {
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
    UIImage *glyph = [UIImage imageNamed:name];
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

UIImage *YKIcon(NSString *name, UIColor *color) {
    return name.length ? YKImage([@"glyph-" stringByAppendingString:name], color) : nil;
}

UIImage *YKClassicIcon(NSString *name, UIColor *color, BOOL dark) {
    if (!name.length)
        return nil;
    NSString *asset = [@"classic-" stringByAppendingString:name];
    if (dark) {
        UIImage *night = [UIImage imageNamed:[asset stringByAppendingString:@"-dark"]];
        if (night)
            return night;
    }
    BOOL tint = dark ? ![name isEqualToString:@"star-filled"] && ![name isEqualToString:@"plus"]
                     : [name isEqualToString:@"plus"] || [name isEqualToString:@"close"];
    return YKImage(asset, tint ? color : nil) ?: YKIcon(name, color);
}

UIImage *YKProviderLogo(NSString *name, BOOL classic) {
    if (!classic)
        return YKLogo(name);
    // keep only the small badge in memory on iOS 5
    NSString *file = [@"classic-" stringByAppendingString:name];
    UIImage *logo = [UIImage imageWithContentsOfFile:[[NSBundle mainBundle] pathForResource:file ofType:@"png"]];
    if (!logo)
        return YKLogo(name);
    CGRect badge = CGRectMake(0, 0, 24, 24);
    UIGraphicsBeginImageContextWithOptions(badge.size, NO, 0);
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (!context) {
        UIGraphicsEndImageContext();
        return YKLogo(name);
    }
    CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
    CGContextAddEllipseInRect(context, badge);
    CGContextClip(context);
    // the supplied Bing artwork has white margins on both sides
    CGFloat width = 24 * logo.size.width / logo.size.height;
    [logo drawInRect:CGRectMake((24 - width) / 2, 0, width, 24)];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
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
