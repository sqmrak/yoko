#ifndef YOKO_IOS_SHELL_YK_ERROR_PAGE_H
#define YOKO_IOS_SHELL_YK_ERROR_PAGE_H

#include <string>

#include "content/public/browser/certificate_request_result_type.h"
#include "base/functional/callback_forward.h"

class GURL;

namespace blink {
struct WebURLError;
}

namespace yoko {

void MakeErrorPage(const blink::WebURLError& error, std::string* html);
void MakeHttpErrorPage(const GURL& url, int status, std::string* html);

/* the renderer's button messages, read by the tab observer */
inline constexpr char kErrorPagePrefix[] = "yoko:";

void AllowCertificateError(
    int error,
    const GURL& url,
    bool strict_enforcement,
    base::OnceCallback<void(content::CertificateRequestResultType)> callback);
void AllowCertificateErrorsFor(const GURL& url, bool forever);

}  // namespace yoko

#endif
