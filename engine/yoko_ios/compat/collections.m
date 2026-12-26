/* Foundation subscripting was added in iOS 6. the engine compiles for iOS 9,
   so the compiler emits the modern selectors and no arclite supplies them on
   iOS 5. these methods are added only where the class still lacks them */

#if __has_feature(objc_arc)
#error The compatibility layer is built without ARC
#endif

#include <Foundation/Foundation.h>
#include <objc/runtime.h>
#include <stdio.h>

static void yk_add_method(Class cls, SEL selector, IMP implementation,
                          const char *types) {
    if (cls != Nil && ![cls instancesRespondToSelector:selector])
        class_addMethod(cls, selector, implementation, types);
}

static id yk_dictionary_get(NSDictionary *self, SEL selector, id key) {
    (void)selector;
    return [self objectForKey:key];
}

static void yk_dictionary_set(NSMutableDictionary *self, SEL selector, id value,
                              id key) {
    (void)selector;
    if (value == nil)
        [self removeObjectForKey:key];
    else
        [self setObject:value forKey:key];
}

static id yk_array_get(NSArray *self, SEL selector, NSUInteger index) {
    (void)selector;
    return [self objectAtIndex:index];
}

static void yk_array_set(NSMutableArray *self, SEL selector, id value,
                         NSUInteger index) {
    (void)selector;
    if (index == [self count])
        [self addObject:value];
    else
        [self replaceObjectAtIndex:index withObject:value];
}

__attribute__((constructor)) static void yk_install_subscripting(void) {
    char getter[24];
    char setter[24];

    @autoreleasepool {
        yk_add_method([NSDictionary class], @selector(objectForKeyedSubscript:),
                      (IMP)yk_dictionary_get, "@@:@");
        yk_add_method([NSMutableDictionary class],
                      @selector(setObject:forKeyedSubscript:),
                      (IMP)yk_dictionary_set, "v@:@@");
        snprintf(getter, sizeof(getter), "@@:%s", @encode(NSUInteger));
        snprintf(setter, sizeof(setter), "v@:@%s", @encode(NSUInteger));
        yk_add_method([NSArray class], @selector(objectAtIndexedSubscript:),
                      (IMP)yk_array_get, getter);
        yk_add_method([NSMutableArray class],
                      @selector(setObject:atIndexedSubscript:),
                      (IMP)yk_array_set, setter);
        Class ordered = NSClassFromString(@"NSOrderedSet");
        if (ordered)
            yk_add_method(ordered, @selector(objectAtIndexedSubscript:),
                          (IMP)yk_array_get, getter);
    }
}
