#if __has_feature(objc_arc)
#error The compatibility layer is built without ARC
#endif

#import <UIKit/UIKit.h>
#import "methods.h"
#include <pthread.h>

CFArrayRef yk_copy_font_family_names(void) {
    /* CoreText loads all font descriptors on iOS 6 even for a list of names */
    NSArray *names = [UIFont familyNames];
    return (CFArrayRef)[[names sortedArrayUsingSelector:@selector(compare:)] copy];
}

static NSOperatingSystemVersion yk_version = {5, 0, 0};

static void yk_load_version(void) {
    @autoreleasepool {
        /* NSProcessInfo can be queried off the main thread before UIKit starts */
        NSString *path = @"/System/Library/CoreServices/SystemVersion.plist";
        NSDictionary *system = [NSDictionary dictionaryWithContentsOfFile:path];
        id value = [system objectForKey:@"ProductVersion"];
        if (![value isKindOfClass:[NSString class]])
            return;
        NSScanner *scanner = [NSScanner scannerWithString:value];
        NSInteger major, minor = 0, patch = 0;
        if (![scanner scanInteger:&major] || major < 5)
            return;
        if ([scanner scanString:@"." intoString:NULL] && [scanner scanInteger:&minor] &&
            [scanner scanString:@"." intoString:NULL])
            [scanner scanInteger:&patch];
        yk_version = (NSOperatingSystemVersion){major, minor, patch};
    }
}

static UIFont *yk_text_font(NSDictionary *attributes) {
    UIFont *font = [attributes objectForKey:@"NSFont"];
    return [font isKindOfClass:[UIFont class]] ? font : [UIFont systemFontOfSize:17];
}

@interface YKPlatformMethods : NSObject
@end

@implementation YKPlatformMethods

- (CGSize)sizeWithAttributes:(NSDictionary *)attributes {
    NSString *text = (id)self;
    return [text sizeWithFont:yk_text_font(attributes)];
}

- (void)drawInRect:(CGRect)bounds withAttributes:(NSDictionary *)attributes {
    NSString *text = (id)self;
    [text drawInRect:bounds withFont:yk_text_font(attributes)];
}

- (CGRect)boundingRectWithSize:(CGSize)limit options:(NSStringDrawingOptions)options
                    attributes:(NSDictionary *)attributes context:(NSStringDrawingContext *)context {
    NSString *text = (id)self;
    CGRect bounds = CGRectZero;
    bounds.size = [text sizeWithFont:yk_text_font(attributes)
                   constrainedToSize:limit lineBreakMode:NSLineBreakByWordWrapping];
    return bounds;
}

- (UIBackgroundTaskIdentifier)beginBackgroundTaskWithName:(NSString *)name
                                       expirationHandler:(void (^)(void))handler {
    UIApplication *application = (id)self;
    return [application beginBackgroundTaskWithExpirationHandler:handler];
}

- (NSUUID *)identifierForVendor {
    /* iOS 5 has no vendor id, don't substitute the hardware id */
    return nil;
}

+ (UIImage *)imageWithData:(NSData *)data scale:(CGFloat)scale {
    UIImage *image = [(UIImage *)[self alloc] initWithData:data scale:scale];
    return [image autorelease];
}

- (id)initWithData:(NSData *)data scale:(CGFloat)scale {
    UIImage *decoded = [(UIImage *)(id)self initWithData:data];
    if (!decoded || scale == decoded.scale || !decoded.CGImage)
        return (id)decoded;
    UIImage *result = [[UIImage alloc] initWithCGImage:decoded.CGImage
                                                        scale:scale
                                                  orientation:decoded.imageOrientation];
    [decoded release];
    return (id)result;
}

- (NSOperatingSystemVersion)operatingSystemVersion {
    static pthread_once_t once = PTHREAD_ONCE_INIT;
    pthread_once(&once, yk_load_version);
    return yk_version;
}

- (BOOL)isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion)minimum {
    NSOperatingSystemVersion current = [(NSProcessInfo *)(id)self operatingSystemVersion];
    if (current.majorVersion == minimum.majorVersion) {
        if (current.minorVersion == minimum.minorVersion)
            return current.patchVersion >= minimum.patchVersion;
        return current.minorVersion > minimum.minorVersion;
    }
    return current.majorVersion > minimum.majorVersion;
}

/* Chromium expects a contact radius in points even without pressure data */
- (CGFloat)majorRadius { return 10; }
- (CGFloat)majorRadiusTolerance { return 0; }
- (CGFloat)force { return 0; }
- (CGFloat)maximumPossibleForce { return 0; }

+ (void)load {
    Class text = [NSString class];
    yk_supply_method(text, self, @selector(sizeWithAttributes:));
    yk_supply_method(text, self, @selector(drawInRect:withAttributes:));
    yk_supply_method(text, self, @selector(boundingRectWithSize:options:attributes:context:));
    yk_supply_method([UIApplication class], self, @selector(beginBackgroundTaskWithName:expirationHandler:));
    yk_supply_method([UIDevice class], self, @selector(identifierForVendor));
    yk_supply_method([UIImage class], self, @selector(initWithData:scale:));
    yk_supply_method(object_getClass([UIImage class]), object_getClass(self),
                     @selector(imageWithData:scale:));
    Class process = [NSProcessInfo class];
    yk_supply_method(process, self, @selector(operatingSystemVersion));
    yk_supply_method(process, self, @selector(isOperatingSystemAtLeastVersion:));
    Class touch = [UITouch class];
    yk_supply_method(touch, self, @selector(majorRadius));
    yk_supply_method(touch, self, @selector(majorRadiusTolerance));
    yk_supply_method(touch, self, @selector(force));
    yk_supply_method(touch, self, @selector(maximumPossibleForce));
}

@end
