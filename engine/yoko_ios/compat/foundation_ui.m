/* methods of Foundation and UIKit added after iOS 5 that the engine sends
   without checking. each is installed only on a class that lacks it, and
   only uses APIs iOS 5 has */

#if __has_feature(objc_arc)
#error The compatibility layer is built without ARC
#endif

#include <Foundation/Foundation.h>
#include <UIKit/UIKit.h>
#include <objc/runtime.h>
#include <pthread.h>
#include <stdio.h>

/* enumerating CoreText descriptors maps every system font on iOS 6
   asked for the family names, got the entire family reunion */
CFArrayRef yk_copy_font_family_names(void) {
    return (CFArrayRef)[[[UIFont familyNames] sortedArrayUsingSelector:@selector(compare:)] copy];
}

static void yk_add_instance_method(Class cls, SEL selector, IMP implementation,
                                   const char *types) {
    if (cls != Nil && ![cls instancesRespondToSelector:selector])
        class_addMethod(cls, selector, implementation, types);
}

static void yk_add_class_method(Class cls, SEL selector, IMP implementation,
                                const char *types) {
    if (cls != Nil && !class_getClassMethod(cls, selector)) {
        Class meta = object_getClass(cls);
        if (meta)
            class_addMethod(meta, selector, implementation, types);
    }
}

static NSOperatingSystemVersion yk_system_version;
static pthread_once_t yk_system_version_once = PTHREAD_ONCE_INIT;

static void yk_read_system_version(void) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSDictionary *plist = [NSDictionary
        dictionaryWithContentsOfFile:@"/System/Library/CoreServices/SystemVersion.plist"];
    NSString *text = [plist objectForKey:@"ProductVersion"];
    NSArray *parts = text ? [text componentsSeparatedByString:@"."] : nil;

    yk_system_version.majorVersion = 5;
    yk_system_version.minorVersion = 0;
    yk_system_version.patchVersion = 0;
    if ([parts count] > 0)
        yk_system_version.majorVersion = [[parts objectAtIndex:0] integerValue];
    if ([parts count] > 1)
        yk_system_version.minorVersion = [[parts objectAtIndex:1] integerValue];
    if ([parts count] > 2)
        yk_system_version.patchVersion = [[parts objectAtIndex:2] integerValue];
    [pool drain];
}

static NSOperatingSystemVersion yk_operating_system_version(id self, SEL selector) {
    (void)self;
    (void)selector;
    pthread_once(&yk_system_version_once, yk_read_system_version);
    return yk_system_version;
}

static BOOL yk_is_operating_system_at_least(id self, SEL selector,
                                            NSOperatingSystemVersion wanted) {
    NSOperatingSystemVersion have =
        yk_operating_system_version(self, selector);
    if (have.majorVersion != wanted.majorVersion)
        return have.majorVersion > wanted.majorVersion;
    if (have.minorVersion != wanted.minorVersion)
        return have.minorVersion > wanted.minorVersion;
    return have.patchVersion >= wanted.patchVersion;
}

static CGFloat yk_touch_force(id self, SEL selector) {
    (void)self;
    (void)selector;
    return 0;
}

static CGFloat yk_touch_maximum_force(id self, SEL selector) {
    (void)self;
    (void)selector;
    return 0;
}

static CGFloat yk_touch_radius(id self, SEL selector) {
    (void)self;
    (void)selector;
    return 10;
}

static CGFloat yk_touch_radius_tolerance(id self, SEL selector) {
    (void)self;
    (void)selector;
    return 0;
}

static id yk_image_init_with_data_scale(UIImage *self, SEL selector,
                                        NSData *data, CGFloat scale) {
    (void)selector;
    UIImage *image = [self initWithData:data];
    if (!image || scale == 1.0)
        return image;
    UIImage *scaled = [[UIImage alloc] initWithCGImage:image.CGImage
                                                 scale:scale
                                           orientation:image.imageOrientation];
    [image release];
    return scaled;
}

static id yk_image_with_data_scale(Class self, SEL selector, NSData *data,
                                   CGFloat scale) {
    (void)selector;
    return [[[UIImage alloc] initWithData:data scale:scale] autorelease];
}

static id yk_identifier_for_vendor(id self, SEL selector) {
    (void)self;
    (void)selector;
    return nil;
}

static UIBackgroundTaskIdentifier yk_begin_background_task(
    UIApplication *self, SEL selector, NSString *name,
    void (^handler)(void)) {
    (void)selector;
    (void)name;
    return [self beginBackgroundTaskWithExpirationHandler:handler];
}

static UIFont *yk_font_from_attributes(NSDictionary *attributes) {
    id font = [attributes objectForKey:@"NSFont"];
    if ([font isKindOfClass:[UIFont class]])
        return font;
    return [UIFont systemFontOfSize:17];
}

static CGSize yk_size_with_attributes(NSString *self, SEL selector,
                                      NSDictionary *attributes) {
    (void)selector;
    return [self sizeWithFont:yk_font_from_attributes(attributes)];
}

static CGRect yk_bounding_rect(NSString *self, SEL selector, CGSize size,
                               NSStringDrawingOptions options,
                               NSDictionary *attributes, id context) {
    (void)selector;
    (void)options;
    (void)context;
    CGSize fit = [self sizeWithFont:yk_font_from_attributes(attributes)
                   constrainedToSize:size
                       lineBreakMode:(NSLineBreakMode)UILineBreakModeWordWrap];
    return CGRectMake(0, 0, fit.width, fit.height);
}

static void yk_draw_with_attributes(NSString *self, SEL selector, CGRect rect,
                                    NSDictionary *attributes) {
    (void)selector;
    [self drawInRect:rect withFont:yk_font_from_attributes(attributes)];
}

__attribute__((constructor)) static void yk_install_foundation_ui(void) {
    char types[160];

    @autoreleasepool {
        snprintf(types, sizeof(types), "%s@:", @encode(NSOperatingSystemVersion));
        yk_add_instance_method([NSProcessInfo class],
                               @selector(operatingSystemVersion),
                               (IMP)yk_operating_system_version, types);
        snprintf(types, sizeof(types), "%s@:%s", @encode(BOOL),
                 @encode(NSOperatingSystemVersion));
        yk_add_instance_method([NSProcessInfo class],
                               @selector(isOperatingSystemAtLeastVersion:),
                               (IMP)yk_is_operating_system_at_least, types);

        snprintf(types, sizeof(types), "%s@:", @encode(CGFloat));
        yk_add_instance_method([UITouch class], @selector(force),
                               (IMP)yk_touch_force, types);
        yk_add_instance_method([UITouch class], @selector(maximumPossibleForce),
                               (IMP)yk_touch_maximum_force, types);
        yk_add_instance_method([UITouch class], @selector(majorRadius),
                               (IMP)yk_touch_radius, types);
        yk_add_instance_method([UITouch class],
                               @selector(majorRadiusTolerance),
                               (IMP)yk_touch_radius_tolerance, types);

        snprintf(types, sizeof(types), "@@:@%s", @encode(CGFloat));
        yk_add_instance_method([UIImage class], @selector(initWithData:scale:),
                               (IMP)yk_image_init_with_data_scale, types);
        yk_add_class_method([UIImage class], @selector(imageWithData:scale:),
                            (IMP)yk_image_with_data_scale, types);

        yk_add_instance_method([UIDevice class],
                               @selector(identifierForVendor),
                               (IMP)yk_identifier_for_vendor, "@@:");

        snprintf(types, sizeof(types), "%s@:@@?",
                 @encode(UIBackgroundTaskIdentifier));
        yk_add_instance_method(
            [UIApplication class],
            @selector(beginBackgroundTaskWithName:expirationHandler:),
            (IMP)yk_begin_background_task, types);

        snprintf(types, sizeof(types), "%s@:@", @encode(CGSize));
        yk_add_instance_method([NSString class], @selector(sizeWithAttributes:),
                               (IMP)yk_size_with_attributes, types);
        snprintf(types, sizeof(types), "%s@:%s%s@@", @encode(CGRect),
                 @encode(CGSize), @encode(NSStringDrawingOptions));
        yk_add_instance_method(
            [NSString class],
            @selector(boundingRectWithSize:options:attributes:context:),
            (IMP)yk_bounding_rect, types);
        snprintf(types, sizeof(types), "v@:%s@", @encode(CGRect));
        yk_add_instance_method([NSString class],
                               @selector(drawInRect:withAttributes:),
                               (IMP)yk_draw_with_attributes, types);
    }
}
