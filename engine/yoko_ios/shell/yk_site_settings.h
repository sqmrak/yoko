#ifndef YOKO_IOS_SHELL_YK_SITE_SETTINGS_H
#define YOKO_IOS_SHELL_YK_SITE_SETTINGS_H

namespace blink::web_pref {
struct WebPreferences;
}

namespace yoko {

struct PageSettings {
    bool dark;
    bool scripting;
    bool images;

    void ApplyTo(blink::web_pref::WebPreferences &page) const;
};

PageSettings CurrentPageSettings();

}  // namespace yoko

#endif
