#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdio.h>
#include <mach-o/dyld.h>

#include "base/apple/bundle_locations.h"
#include "yoko_ios/shell/yk_startup.h"

extern "C" int ContentAppMain(int argc, const char **argv);

static bool HasEngineData(NSBundle *bundle) {
    return [bundle pathForResource:@"content_shell" ofType:@"pak"] &&
           [bundle pathForResource:@"icudtl" ofType:@"dat"];
}

int main(int argc, char **argv) {
    Dl_info image = {};
    bool hosted = dladdr(reinterpret_cast<const void *>(&HasEngineData), &image) &&
                  image.dli_fbase != _dyld_get_image_header(0);
    if (hosted) {
        if (argc > 1)
            argc = 1;
        @autoreleasepool {
            // LiveContainer can leave the host executable as dyld image zero
            NSBundle *bundle = [NSBundle mainBundle];
            if (!HasEngineData(bundle)) {
                NSString *path = [NSString stringWithUTF8String:image.dli_fname];
                bundle = [NSBundle bundleWithPath:[path stringByDeletingLastPathComponent]];
                if (!HasEngineData(bundle)) {
                    fprintf(stderr, "yoko: missing Chromium data in the guest bundle\n");
                    return 1;
                }
                base::apple::SetOverrideMainBundle(bundle);
                base::apple::SetOverrideOuterBundle(bundle);
                base::apple::SetOverrideFrameworkBundle(bundle);
            }
        }
    }
    return YokoRun(argc, argv, hosted, ContentAppMain);
}
