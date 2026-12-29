#ifndef YOKO_IOS_COMPAT_METHODS_H
#define YOKO_IOS_COMPAT_METHODS_H

#import <objc/runtime.h>
#include <stdlib.h>

/* let clang encode structure returns and argument widths for each ABI */
static inline void yk_supply_method(Class target, Class provider, SEL selector) {
    if (!target || class_getInstanceMethod(target, selector))
        return;
    Method method = class_getInstanceMethod(provider, selector);
    if (!method)
        abort();
    if (!class_addMethod(target, selector, method_getImplementation(method),
                         method_getTypeEncoding(method)) &&
        !class_getInstanceMethod(target, selector))
        abort();
}

#endif
