#include "yoko_ios/shell/yk_site_settings.h"

#include <utility>

#include "base/functional/callback.h"
#include "base/logging.h"
#include "base/strings/sys_string_conversions.h"
#include "content/shell/browser/shell_content_browser_client.h"
#include "net/base/net_errors.h"
#include "third_party/blink/public/common/web_preferences/web_preferences.h"
#include "url/gurl.h"
#import "yoko_ios/shell/yk_browser.h"
#import "yoko_ios/shell/yk_store.h"
#import "yoko_ios/shell/yk_strings.h"

namespace yoko {

PageSettings CurrentPageSettings() {
    YKStore *settings = [YKStore shared];
    return {settings.theme != YKThemeLight, settings.javascriptEnabled != NO,
            settings.imagesEnabled != NO};
}

void PageSettings::ApplyTo(blink::web_pref::WebPreferences &page) const {
    using Scheme = blink::mojom::PreferredColorScheme;
    page.javascript_enabled = scripting;
    page.images_enabled = images;
    page.loads_images_automatically = images;
    page.force_dark_mode_enabled = dark;
    page.preferred_color_scheme = dark ? Scheme::kDark : Scheme::kLight;
}

}  // namespace yoko

namespace content {

bool ShellContentBrowserClient::CanCreateWindow(
    RenderFrameHost *, const GURL &, const GURL &, const url::Origin &,
    mojom::WindowContainerType, const GURL &, const Referrer &, const std::string &,
    WindowOpenDisposition, const blink::mojom::WindowFeatures &, bool user_gesture,
    bool, bool *no_javascript_access) {
    *no_javascript_access = false;
    if (!user_gesture && [YKStore shared].blockPopups) {
        LOG(WARNING) << "yoko: pop-up blocked";
        [[YKBrowserController sharedController] showNotice:YKText(@"Pop-up blocked")];
        return false;
    }
    return true;
}

void ShellContentBrowserClient::AllowCertificateError(
    WebContents *, int error, const net::SSLInfo &, const GURL &url, bool main_frame,
    bool strict, base::OnceCallback<void(CertificateRequestResultType)> reply) {
    auto result = CERTIFICATE_REQUEST_RESULT_TYPE_DENY;
    if (main_frame && !strict && url.is_valid() && url.SchemeIs("https") && url.has_host()) {
        NSString *host = base::SysUTF8ToNSString(url.host());
        if (host.length && [[YKStore shared] certificateTrustedForHost:host]) {
            LOG(WARNING) << "yoko: certificate error " << net::ErrorToShortString(error)
                         << " passed for " << url.host();
            result = CERTIFICATE_REQUEST_RESULT_TYPE_CONTINUE;
        }
    }
    std::move(reply).Run(result);
}

}  // namespace content
