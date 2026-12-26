/* UIKit functions newer than iOS 5. the fallback converts through the
   view's own window, which is the same coordinate space on the main thread */

#if __has_feature(objc_arc)
#error The compatibility layer is built without ARC
#endif

#include <CoreGraphics/CGGeometry.h>

#include "compat.h"

@protocol YKAccessibilityView
- (id)window;
- (CGRect)convertRect:(CGRect)rect toView:(id)view;
- (CGRect)convertRect:(CGRect)rect toWindow:(id)window;
@end

YK_HIDDEN CGRect UIAccessibilityConvertFrameToScreenCoordinates(CGRect rect,
                                                                 id view) {
    YK_SYSTEM(UIAccessibilityConvertFrameToScreenCoordinates);
    if (yk_system)
        return yk_system(rect, view);
    if (!view)
        return rect;
    id<YKAccessibilityView> source = (id<YKAccessibilityView>)view;
    id<YKAccessibilityView> window = [source window];
    if (!window)
        return rect;
    return [window convertRect:[source convertRect:rect toView:nil] toWindow:nil];
}
