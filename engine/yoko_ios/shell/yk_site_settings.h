#ifndef YOKO_IOS_SHELL_YK_SITE_SETTINGS_H
#define YOKO_IOS_SHELL_YK_SITE_SETTINGS_H

namespace blink::web_pref {
struct WebPreferences;
}

namespace yoko {

void OverrideWebPreferences(blink::web_pref::WebPreferences *preferences);
bool CanCreateWindow(bool user_gesture);

}  // namespace yoko

#endif
