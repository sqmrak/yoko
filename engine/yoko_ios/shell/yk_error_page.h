#ifndef YOKO_IOS_SHELL_YK_ERROR_PAGE_H
#define YOKO_IOS_SHELL_YK_ERROR_PAGE_H

#include <string>

class GURL;
namespace blink {
struct WebURLError;
}

namespace yoko {

inline constexpr char kErrorPagePrefix[] = "yoko:";
bool AllowCertificateErrorsFor(const GURL &url, bool forever);
std::string NetworkErrorPage(const blink::WebURLError &error);
std::string HttpErrorPage(const GURL &url, int status);

}  // namespace yoko

#endif
