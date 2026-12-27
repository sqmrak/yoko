#include "yoko_ios/shell/yk_error_page.h"

#import <Foundation/Foundation.h>

#include <string>
#include <utility>

#include "base/logging.h"
#include "base/strings/escape.h"
#include "base/strings/sys_string_conversions.h"
#include "net/base/net_errors.h"
#include "third_party/blink/public/platform/web_url.h"
#include "third_party/blink/public/platform/web_url_error.h"
#include "url/gurl.h"
#include "yoko_ios/shell/yk_store.h"
#include "yoko_ios/shell/yk_strings.h"

namespace yoko {

namespace {

bool DarkPage() {
    NSInteger style = [[NSUserDefaults standardUserDefaults] integerForKey:@"YKTheme"];
    return style != YKThemeLight;
}

std::string Paragraph(const std::string &text) {
    return "<p>" + base::EscapeForHTML(text) + "</p>";
}

std::string RenderPage(const GURL &url, const std::string &heading,
                       const std::string &body, const std::string &code,
                       const std::string &buttons, bool certificate) {
    const char *style = R"css(
html { -webkit-text-size-adjust: 100%; }
body { margin: 0; background: #f7f4fb; color: #625b71; word-wrap: break-word;
       font: 15px/1.55 "Helvetica Neue", Helvetica, Arial, sans-serif; }
.dark body { background: #000000; color: #cac4d0; }
.box { max-width: 520px; margin: 0 auto; padding: 54px 24px 32px; }
.face { display: block; width: 72px; height: 60px; fill: currentColor;
        color: #6750a4; margin-bottom: 20px; }
.dark .face { color: #d0bcff; }
h1 { color: #1d1b20; font-size: 24px; line-height: 1.3; margin: 0 0 16px; }
.dark h1 { color: #e6e0e9; }
p { margin: 0 0 12px; }
.code { font-size: 12px; letter-spacing: 0.3px; margin-top: 20px; text-transform: uppercase; }
.buttons { margin-top: 30px; overflow: hidden; }
button { font: bold 14px "Helvetica Neue", Helvetica, Arial, sans-serif;
         border-radius: 20px; padding: 10px 18px; -webkit-appearance: none; margin: 0 8px 10px 0; }
.primary { background: #6750a4; color: #ffffff; border: 0; }
.secondary { background: none; color: #6750a4; border: 1px solid #d8d0e0; }
.dark .primary { background: #d0bcff; color: #381e72; }
.dark .secondary { color: #d0bcff; border-color: #49454f; }
)css";
    std::string html;
    html += "<!doctype html><html";
    if (DarkPage())
        html += " class=\"dark\"";
    html += "><head><meta charset=\"utf-8\">"
            "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">"
            "<title>";
    html += base::EscapeForHTML(heading);
    html += "</title><style>";
    html += style;
    // JetBrains Mono Regular outlines keep ;( available when font requests fail
    // imagine having to download the face that says you can't download anything
    html += R"html(</style></head><body><div class="box">
<svg class="face" viewBox="0 0 1200 1000" aria-hidden="true">
<title>;(</title>
<g transform="translate(0 840) scale(1 -1)">
<path d="M290 410Q257 410 236 431Q215 452 215 485Q215 517 236.5 538.5Q258 560 290 560H310Q342 560 363.5 538.5Q385 517 385 485Q385 452 364 431Q343 410 310 410ZM205 -160 260 146H368L298 -160Z"/>
<path transform="translate(600)" d="M485 -120Q342 -88 263.5 14Q185 116 185 270V450Q185 604 263.5 706Q342 808 485 840V753Q421 738 373.5 696Q326 654 300.5 591.5Q275 529 275 450V270Q275 192 300.5 129Q326 66 373.5 24Q421 -18 485 -33Z"/>
</g></svg><h1>)html";
    html += base::EscapeForHTML(heading);
    html += "</h1>";
    html += body;
    if (!code.empty()) {
        html += "<div class=\"code\">";
        html += base::EscapeForHTML(code);
        html += "</div>";
    }
    html += "<div class=\"buttons\">";
    html += buttons;
    html += "</div></div>";
    if (certificate) {
        html += "<script>"
                "function send(what){console.log('";
        html += kErrorPagePrefix;
        html += "'+what);}"
                "function advanced(){var d=document.getElementById('details');"
                "if(d)d.style.display='block';"
                "var a=document.getElementById('advanced');if(a)a.style.display='none';}"
                "</script>";
    }
    html += "</body></html>";
    return html;
}

std::string ErrorHeading(int reason) {
    if (reason == net::ERR_INSUFFICIENT_RESOURCES)
        return Localized("Not enough resources");
    if (reason == net::ERR_INTERNET_DISCONNECTED)
        return Localized("You are offline");
    if (reason == net::ERR_NAME_NOT_RESOLVED)
        return Localized("This site can't be found");
    if (reason == net::ERR_TIMED_OUT)
        return Localized("This site took too long to respond");
    if (reason == net::ERR_CONNECTION_REFUSED)
        return Localized("This site can't be reached");
    return Localized("This page didn't load");
}

std::string ErrorBody(int reason, const GURL &url) {
    if (reason == net::ERR_INSUFFICIENT_RESOURCES)
        return Paragraph(Localized("Close other tabs and reload the page."));
    if (reason == net::ERR_INTERNET_DISCONNECTED)
        return Paragraph(Localized("Check your connection and try again."));
    if (reason == net::ERR_NAME_NOT_RESOLVED)
        return Paragraph(Localized("Check the address and your connection."));
    if (reason == net::ERR_TIMED_OUT)
        return Paragraph(Localized("The site is taking too long to answer."));
    if (reason == net::ERR_CONNECTION_REFUSED)
        return Paragraph(Localized("The site refused the connection."));
    return Paragraph(url.host().empty()
        ? Localized("The page could not be loaded.")
        : Localized("The page could not be loaded. Check the address and the connection."));
}

}  // namespace

void MakeErrorPage(const blink::WebURLError &error, std::string *html) {
    if (!html)
        return;
    GURL url(error.url());
    int reason = error.reason();
    if (net::IsCertificateError(reason)) {
        std::string body = Paragraph(
            Localized("This site's certificate is not trusted by this device."));
        if (!url.host().empty()) {
            body += "<details id=\"details\" style=\"display:none\">";
            body += Paragraph(Localized("The certificate does not match this site's name, is expired, or was not issued by a trusted authority."));
            body += "</details>";
            body += "<div class=\"buttons\">";
            body += "<button class=\"secondary\" onclick=\"send('back')\">";
            body += base::EscapeForHTML(Localized("Back to safety"));
            body += "</button>";
            body += "<button class=\"secondary\" onclick=\"send('cert-proceed')\">";
            body += base::EscapeForHTML(Localized("Proceed once"));
            body += "</button>";
            body += "<button class=\"primary\" onclick=\"send('cert-always')\">";
            body += base::EscapeForHTML(Localized("Always trust this site"));
            body += "</button>";
            body += "</div>";
        }
        *html = RenderPage(url, Localized("Your connection is not private"),
                           body, net::ErrorToShortString(reason), "", true);
        return;
    }
    std::string buttons =
        "<button class=\"primary\" onclick=\"location.reload()\">" +
        base::EscapeForHTML(Localized("Reload")) + "</button>";
    std::string body = ErrorBody(reason, url);
    *html = RenderPage(url, ErrorHeading(reason), body,
                       net::ErrorToShortString(reason), buttons, false);
}

void MakeHttpErrorPage(const GURL &url, int status, std::string *html) {
    if (!html)
        return;
    std::string heading = Localized("This page isn't working");
    std::string body = Paragraph(url.host().empty()
        ? Localized("The site returned an error.")
        : Localized("The site could not handle this request."));
    std::string code = "HTTP " + std::to_string(status);
    std::string buttons =
        "<button class=\"primary\" onclick=\"location.reload()\">" +
        base::EscapeForHTML(Localized("Reload")) + "</button>";
    *html = RenderPage(url, heading, body, code, buttons, false);
}

void AllowCertificateError(
    int error,
    const GURL &url,
    bool strict_enforcement,
    base::OnceCallback<void(content::CertificateRequestResultType)> callback) {
    NSString *host = base::SysUTF8ToNSString(url.host());
    BOOL allow = !strict_enforcement && host &&
        [[YKStore shared] certificateTrustedForHost:host];
    if (allow) {
        LOG(WARNING) << "yoko: certificate error "
                     << net::ErrorToShortString(error)
                     << " passed for " << url.host();
    }
    std::move(callback).Run(
        allow ? content::CERTIFICATE_REQUEST_RESULT_TYPE_CONTINUE
              : content::CERTIFICATE_REQUEST_RESULT_TYPE_DENY);
}

bool AllowCertificateErrorsFor(const GURL &url, bool forever) {
    if (!url.is_valid() || !url.SchemeIs("https") || url.host().empty())
        return false;
    NSString *host = base::SysUTF8ToNSString(url.host());
    if (![host length])
        return false;
    YKStore *store = [YKStore shared];
    if (!forever) {
        [store allowCertificateOnceForHost:host];
        return true;
    }
    if ([store trustCertificateForHost:host])
        return true;
    LOG(ERROR) << "yoko: could not save certificate choice";
    return false;
}

}  // namespace yoko
