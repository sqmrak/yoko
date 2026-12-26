#import "yoko_ios/shell/yk_strings.h"
#include "yoko_ios/shell/yk_site_settings.h"

#import "yoko_ios/shell/yk_browser.h"
#import "yoko_ios/shell/yk_store.h"

#include "base/logging.h"
#include "third_party/blink/public/common/web_preferences/web_preferences.h"

namespace yoko {

void OverrideWebPreferences(blink::web_pref::WebPreferences *preferences) {
    if (!preferences)
        return;
    YKStore *store = [YKStore shared];
    bool dark = store.theme != YKThemeLight;
    preferences->preferred_color_scheme = dark ? blink::mojom::PreferredColorScheme::kDark
                                               : blink::mojom::PreferredColorScheme::kLight;
    preferences->force_dark_mode_enabled = dark;
    preferences->javascript_enabled = store.javascriptEnabled;
    preferences->images_enabled = store.imagesEnabled;
    preferences->loads_images_automatically = store.imagesEnabled;
}

bool CanCreateWindow(bool user_gesture) {
    if (user_gesture || ![YKStore shared].blockPopups)
        return true;
    LOG(WARNING) << "yoko: pop-up blocked";
    [[YKBrowserController sharedController]
        showNotice:YKText(@"Pop-up blocked")];
    return false;
}

}  // namespace yoko
