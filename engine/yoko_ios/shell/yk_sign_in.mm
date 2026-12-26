#import "yoko_ios/shell/yk_sign_in.h"
#include "yoko_ios/core/yk_callback.h"
#import "yoko_ios/shell/yk_browser.h"
#import "yoko_ios/shell/yk_strings.h"
#include "base/strings/sys_string_conversions.h"
#include "url/gurl.h"
#include "content/public/browser/browser_context.h"
#include "content/public/browser/storage_partition.h"
#include "mojo/public/cpp/bindings/receiver.h"
#include "net/cookies/cookie_change_dispatcher.h"
#include "services/network/public/mojom/cookie_manager.mojom.h"
#include "base/base64url.h"
#include "third_party/boringssl/src/include/openssl/hpke.h"
#import <objc/message.h>

static NSDictionary *YKFields(NSString *query) {
    if (!query.length || query.length > 8192)
        return nil;
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    for (NSString *pair in [query componentsSeparatedByString:@"&"]) {
        NSRange split = [pair rangeOfString:@"="];
        if (!split.location || split.location == NSNotFound || result.count >= 48)
            return nil;
        NSString *key = [[pair substringToIndex:split.location]
            stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding];
        NSString *value = [[pair substringFromIndex:split.location + 1]
            stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding];
        if (!key.length || !value || [result objectForKey:key] ||
            [value rangeOfCharacterFromSet:[NSCharacterSet controlCharacterSet]].location != NSNotFound)
            return nil;
        [result setObject:value forKey:key];
    }
    return result;
}

static BOOL YKToken(NSString *value, NSUInteger min, NSUInteger max) {
    if (value.length < min || value.length > max)
        return NO;
    NSCharacterSet *alphabet = [NSCharacterSet characterSetWithCharactersInString:
        @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"];
    return [value rangeOfCharacterFromSet:[alphabet invertedSet]].location == NSNotFound;
}

namespace {

class CookieWatch final : public network::mojom::CookieChangeListener {
public:
    CookieWatch(network::mojom::CookieManager *manager, const GURL &page,
                NSString *name, void (^changed)(void)) : changed_([changed copy]) {
        manager->AddCookieChangeListener(page, base::SysNSStringToUTF8(name),
                                          receiver_.BindNewPipeAndPassRemote());
    }

    ~CookieWatch() override { [changed_ release]; }

    void OnCookieChange(const net::CookieChangeInfo &change) override {
        // ignore cookies already present before consent
        ready_ = change.cause == net::CookieChangeCause::INSERTED &&
                 change.cookie.SecureAttribute() && !change.cookie.IsPartitioned();
        if (ready_)
            changed_();
    }

    bool ready() const { return ready_; }

private:
    mojo::Receiver<network::mojom::CookieChangeListener> receiver_{this};
    void (^changed_)(void);
    bool ready_ = false;
};

}  // namespace

static NSURL *YKSeal(NSString *callback, const std::string &key, NSString *query) {
    std::string info = "yoko-auth-v2";
    std::string aad = base::SysNSStringToUTF8(callback);
    std::string body = base::SysNSStringToUTF8(query);
    bssl::ScopedEVP_HPKE_CTX context;
    std::string envelope(32 + body.size() + 16, 0);
    uint8_t *bytes = reinterpret_cast<uint8_t *>(envelope.data());
    size_t enc = 0, written = 0;
    if (!EVP_HPKE_CTX_setup_sender(context.get(), bytes, &enc, 32,
            EVP_hpke_x25519_hkdf_sha256(), EVP_hpke_hkdf_sha256(), EVP_hpke_aes_128_gcm(),
            reinterpret_cast<const uint8_t *>(key.data()), key.size(),
            reinterpret_cast<const uint8_t *>(info.data()), info.size()) || enc != 32 ||
        !EVP_HPKE_CTX_seal(context.get(), bytes + enc, &written, envelope.size() - enc,
            reinterpret_cast<const uint8_t *>(body.data()), body.size(),
            reinterpret_cast<const uint8_t *>(aad.data()), aad.size()))
        return nil;
    envelope.resize(enc + written);
    std::string encoded;
    base::Base64UrlEncode(envelope, base::Base64UrlEncodePolicy::OMIT_PADDING, &encoded);
    return [NSURL URLWithString:[NSString stringWithFormat:@"%@?sealed=%@", callback,
        base::SysUTF8ToNSString(encoded)]];
}

@implementation YKSignIn {
    std::string _key;
    NSString *_until;
    NSString *_cookieName;
    std::unique_ptr<CookieWatch> _watch;
    NSString *_callback;
    NSString *_state;
    NSString *_prompt;
    NSString *_address;
}

@synthesize prompt = _prompt, address = _address;

+ (instancetype)request:(NSURL *)link {
    NSString *text = link.absoluteString;
    BOOL v2 = [text hasPrefix:@"yoko-auth-v2://start?"];
    NSString *prefix = v2 ? @"yoko-auth-v2://start?" : @"yoko-auth://start?";
    if (![text hasPrefix:prefix] || text.length > 8192 || [text rangeOfString:@"#"].location != NSNotFound)
        return nil;
    NSDictionary *fields = YKFields([text substringFromIndex:prefix.length]);
    NSString *address = [fields objectForKey:@"url"];
    NSString *callback = [fields objectForKey:@"callback"];
    NSString *state = [fields objectForKey:@"state"];
    NSString *key = [fields objectForKey:@"key"];
    NSString *until = [fields objectForKey:@"until"];
    NSString *cookie = [fields objectForKey:@"cookie"];
    std::string recipient;
    if ((v2 && !key) || (!v2 && (until || cookie)) ||
        (cookie && !YKToken(cookie, 1, 128)) ||
        (key && (!YKToken(key, 43, 43) ||
            !base::Base64UrlDecode(base::SysNSStringToUTF8(key),
                base::Base64UrlDecodePolicy::DISALLOW_PADDING, &recipient) ||
            recipient.size() != 32)))
        return nil;
    if (fields.count != 3u + !!key + !!until + !!cookie || !address.length || address.length > 4096 ||
        !callback.length || callback.length > 256 || !YKToken(state, 16, 128))
        return nil;
    GURL page(base::SysNSStringToUTF8(address));
    GURL target(base::SysNSStringToUTF8(callback));
    if (!page.is_valid() || !page.SchemeIs("https") || !page.has_host() ||
        page.has_username() || page.has_password() || page.has_ref() ||
        !target.is_valid() || target.has_query() || target.has_ref() ||
        !yk_callback_valid(target.spec().c_str()) ||
        callback.length != target.spec().size() || target.spec() != base::SysNSStringToUTF8(callback))
        return nil;
    if (until) {
        GURL end(base::SysNSStringToUTF8(until));
        if (!end.is_valid() || end.has_query() || end.has_ref() || end.has_username() ||
            end.has_password() || end.DeprecatedGetOriginAsURL() != page.DeprecatedGetOriginAsURL() ||
            yk_auth_path_matches(std::string(page.path()).c_str(), std::string(end.path()).c_str()))
            return nil;
    }
    NSDictionary *oauth = YKFields(base::SysUTF8ToNSString(page.query()));
    if (!until && !cookie && (![[oauth objectForKey:@"response_type"] isEqual:@"code"] ||
        ![[oauth objectForKey:@"client_id"] length] ||
        ![[oauth objectForKey:@"redirect_uri"] isEqual:callback] ||
        ![[oauth objectForKey:@"state"] isEqual:state] ||
        ![[oauth objectForKey:@"code_challenge_method"] isEqual:@"S256"] ||
        !YKToken([oauth objectForKey:@"code_challenge"], 43, 43)))
        return nil;
    YKSignIn *request = [[[self alloc] init] autorelease];
    request->_key = recipient;
    request->_until = [until copy];
    request->_cookieName = [cookie copy];
    request->_address = [address copy];
    request->_callback = [callback copy];
    request->_state = [state copy];
    request->_prompt = [[NSString alloc] initWithFormat:
        v2 ? YKText(@"Sign in at %@ using this session? Yoko will send the encrypted result to %@ without sharing cookies.") :
        YKText(@"Sign in at %@ using this browser session? Yoko will return the authorization code to %@ and keep the tab out of history."),
        base::SysUTF8ToNSString(page.host()), base::SysUTF8ToNSString(target.scheme())];
    return request;
}

- (NSURL *)answer:(NSString *)query {
    if (!_key.empty())
        return YKSeal(_callback, _key, query);
    return [NSURL URLWithString:[NSString stringWithFormat:@"%@?%@", _callback, query]];
}

- (BOOL)watchIn:(content::BrowserContext *)context changed:(void (^)(void))changed {
    if (!_cookieName)
        return YES;
    if (!context)
        return NO;
    auto *manager = context->GetDefaultStoragePartition()->GetCookieManagerForBrowserProcess();
    if (!manager)
        return NO;
    GURL page(base::SysNSStringToUTF8(_until ?: _address));
    _watch = std::make_unique<CookieWatch>(manager, page, _cookieName, changed);
    return YES;
}

- (NSURL *)replyForCommit:(const GURL &)page {
    if ((!_until && !_cookieName) || (_cookieName && (!_watch || !_watch->ready())) ||
        !page.is_valid() || page.has_username() || page.has_password())
        return nil;
    GURL end(base::SysNSStringToUTF8(_until ?: _address));
    if (page.DeprecatedGetOriginAsURL() != end.DeprecatedGetOriginAsURL() ||
        (_until && !yk_auth_path_matches(std::string(page.path()).c_str(),
                                        std::string(end.path()).c_str())))
        return nil;
    return [self answer:[@"status=complete&state=" stringByAppendingString:_state]];
}

- (NSURL *)cancellation {
    return [self answer:[@"error=access_denied&state=" stringByAppendingString:_state]];
}

- (NSURL *)replyForNavigation:(const GURL &)url {
    if (_until || _cookieName || !url.is_valid() || !url.has_query() || url.has_ref() || url.spec().size() > 8192 ||
        url.spec().substr(0, url.spec().find('?')) != base::SysNSStringToUTF8(_callback))
        return nil;
    NSDictionary *fields = YKFields(base::SysUTF8ToNSString(url.query()));
    if (![[fields objectForKey:@"state"] isEqual:_state])
        return nil;
    NSString *code = [fields objectForKey:@"code"];
    if ([fields objectForKey:@"error"])
        return [self cancellation];
    if (!code.length || code.length > 2048)
        return nil;
    CFStringRef escaped = CFURLCreateStringByAddingPercentEscapes(NULL, (CFStringRef)code, NULL,
        CFSTR("!*'();:@&=+$,/?%#[]"), kCFStringEncodingUTF8);
    if (!escaped)
        return nil;
    NSString *answer = [NSString stringWithFormat:@"code=%@&state=%@", (NSString *)escaped, _state];
    CFRelease(escaped);
    return [self answer:answer];
}

- (void)dealloc {
    _watch.reset();
    [_cookieName release];
    [_until release];
    [_callback release];
    [_address release];
    [_state release];
    [_prompt release];
    [super dealloc];
}
@end

void YKReturnSignIn(NSURL *url) {
    UIApplication *app = [UIApplication sharedApplication];
    void (^done)(BOOL) = ^(BOOL ok) {
        if (!ok)
            [[YKBrowserController sharedController] showNotice:YKText(@"Could not return to the app")];
    };
    if (!url) {
        done(NO);
        return;
    }
    SEL open = NSSelectorFromString(@"openURL:options:completionHandler:");
    if ([app respondsToSelector:open])
        ((void (*)(id, SEL, NSURL *, NSDictionary *, void (^)(BOOL)))(void *)objc_msgSend)(
            app, open, url, @{}, done);
    else
        done([app openURL:url]);
}
