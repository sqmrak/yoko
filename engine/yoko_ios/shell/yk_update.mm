#import "yoko_ios/shell/yk_update.h"

#include "base/functional/bind.h"
#include "base/strings/sys_string_conversions.h"
#include "base/time/time.h"
#include "content/public/browser/browser_context.h"
#include "content/public/browser/storage_partition.h"
#include "net/base/load_flags.h"
#include "net/http/http_response_headers.h"
#include "net/traffic_annotation/network_traffic_annotation.h"
#include "services/network/public/cpp/resource_request.h"
#include "services/network/public/cpp/shared_url_loader_factory.h"
#include "services/network/public/cpp/simple_url_loader.h"
#include "services/network/public/mojom/url_response_head.mojom.h"
#include "yoko_ios/core/yk_release.h"
#import "yoko_ios/shell/yk_browser.h"
#import "yoko_ios/shell/yk_strings.h"
#import "yoko_ios/shell/yk_ui_internal.h"

static NSString *const YKReleases = @"https://github.com/sqmrak/yoko/releases";

@implementation YKUpdate {
    std::unique_ptr<network::SimpleURLLoader> _loader;
    BOOL _manual;
    BOOL _visible;
}

- (void)finish:(std::optional<std::string>)body {
    const auto *response = _loader->ResponseInfo();
    int status = response && response->headers ? response->headers->response_code() : 0;
    _loader.reset();
    YKBrowserController *browser = [YKBrowserController sharedController];
    NSDictionary *release = nil;
    if (status == 200 && body && !body->empty()) {
        NSData *bytes = [NSData dataWithBytesNoCopy:body->data() length:body->size() freeWhenDone:NO];
        id json = [NSJSONSerialization JSONObjectWithData:bytes options:0 error:NULL];
        if ([json isKindOfClass:[NSDictionary class]] &&
            [json objectForKey:@"draft"] == (id)kCFBooleanFalse &&
            [json objectForKey:@"prerelease"] == (id)kCFBooleanFalse)
            release = json;
    }
    NSString *installed = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    NSString *tag = [release objectForKey:@"tag_name"];
    int newer = [tag isKindOfClass:[NSString class]] && tag.length <= 96 &&
                [tag lengthOfBytesUsingEncoding:NSUTF8StringEncoding] == strlen(tag.UTF8String)
        ? yk_release_newer(installed.UTF8String, tag.UTF8String) : -1;
    if (newer < 0)
        NSLog(@"yoko: release check failed (HTTP %d)", status);
    if (!_manual && (newer != 1 || browser.presentedViewController || browser.selectedTab.withoutHistory))
        return;

    NSString *heading = YKText(@"Could not check for updates");
    NSString *message = installed;
    NSString *address = YKReleases;
    if (newer >= 0) {
        heading = newer ? YKText(@"Update available") : YKText(@"Yoko is up to date");
        message = [NSString stringWithFormat:YKText(@"Installed %@ · Latest %@"), installed, tag];
        NSString *notes = [release objectForKey:@"body"];
        if ([notes isKindOfClass:[NSString class]] && notes.length) {
            NSUInteger cap = _manual ? 8192 : 360;
            if (notes.length > cap)
                notes = [[notes substringWithRange:[notes rangeOfComposedCharacterSequencesForRange:
                    NSMakeRange(0, cap)]] stringByAppendingString:@"…"];
            message = [message stringByAppendingFormat:@"\n\n%@", notes];
        }
        address = [YKReleases stringByAppendingFormat:@"/tag/%@", tag];
    }
    _visible = YES;
    YKPopup *card = [YKPopup showIn:browser.view theme:browser.theme title:heading message:message
        actions:@[YKText(@"Open release page")] selected:0 destructive:NO completion:^(NSInteger choice) {
            _visible = NO;
            if (choice == 0)
                [browser openInNewTabAndSelect:address];
        }];
    // same face as the error page, two years of therapy later
    if (newer == 1)
        [card setMonospacedSymbol:@":]"];
}

- (void)check:(content::BrowserContext *)context manual:(BOOL)manual {
    if (_visible)
        return;
    if (_loader) {
        _manual |= manual;
        return;
    }
    if (!context) {
        if (manual)
            [[YKBrowserController sharedController] showNotice:YKText(@"Could not check for updates")];
        return;
    }
    _manual = manual;
    if (manual)
        [[YKBrowserController sharedController] showNotice:YKText(@"Checking for updates")];
    auto request = std::make_unique<network::ResourceRequest>();
    request->url = GURL("https://api.github.com/repos/sqmrak/yoko/releases/latest");
    request->credentials_mode = network::mojom::CredentialsMode::kOmit;
    request->redirect_mode = network::mojom::RedirectMode::kError;
    request->load_flags = net::LOAD_DISABLE_CACHE;
    request->headers.SetHeader("Accept", "application/vnd.github+json");
    constexpr auto traffic = net::DefineNetworkTrafficAnnotation("yoko_release_check", R"(
      semantics {
        sender: "Yoko"
        description: "Checks the latest published Yoko version."
        trigger: "Browser launch or manual check in settings."
        data: "No user data."
        destination: OTHER
        destination_other: "GitHub API"
      }
      policy {
        cookies_allowed: NO
        setting: "Automatic at launch."
        policy_exception_justification: "No enterprise configuration."
      })");
    _loader = network::SimpleURLLoader::Create(std::move(request), traffic);
    _loader->SetTimeoutDuration(base::Seconds(15));
    auto factory = context->GetDefaultStoragePartition()->GetURLLoaderFactoryForBrowserProcess();
    _loader->DownloadToString(factory.get(), base::BindOnce(
        [](YKUpdate *owner, std::optional<std::string> body) {
            [owner finish:std::move(body)];
        }, self), 512 * 1024);
}

@end
