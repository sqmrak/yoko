#include "yoko_ios/shell/yk_ad_block.h"

#include <cstdint>
#include <memory>
#include <set>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

#include "base/logging.h"
#include "yoko_ios/core/yk_url.h"
#include "base/synchronization/lock.h"
#include "components/subresource_filter/core/common/scoped_rule.h"
#include "content/public/browser/navigation_handle.h"
#include "content/public/browser/navigation_throttle.h"
#include "content/public/browser/navigation_throttle_registry.h"
#include "content/public/browser/render_frame_host.h"
#include "content/public/renderer/render_frame.h"
#include "content/public/renderer/render_frame_observer.h"
#include "net/base/registry_controlled_domains/registry_controlled_domain.h"
#include "third_party/blink/public/platform/web_document_subresource_filter.h"
#include "third_party/blink/public/platform/web_security_origin.h"
#include "third_party/blink/public/platform/web_url.h"
#include "third_party/blink/public/web/web_document_loader.h"
#include "third_party/blink/public/web/web_frame.h"
#include "third_party/blink/public/web/web_local_frame.h"
#include "url/gurl.h"
#include "url/origin.h"

namespace yoko {

namespace {

std::string SiteKey(const GURL &url) {
    char key[256];
    if (!url.is_valid() || url.host().empty())
        return std::string();
    if (yk_host_key(url.host().data(), url.host().size(), key, sizeof(key)) != 0)
        return std::string();
    return key;
}

yk_filter_type TypeOf(network::mojom::RequestDestination destination) {
    switch (destination) {
    case network::mojom::RequestDestination::kDocument:
        return YK_FILTER_DOCUMENT;
    case network::mojom::RequestDestination::kIframe:
    case network::mojom::RequestDestination::kFrame:
    case network::mojom::RequestDestination::kEmbed:
    case network::mojom::RequestDestination::kObject:
        return YK_FILTER_SUBDOCUMENT;
    case network::mojom::RequestDestination::kScript:
        return YK_FILTER_SCRIPT;
    case network::mojom::RequestDestination::kImage:
        return YK_FILTER_IMAGE;
    case network::mojom::RequestDestination::kStyle:
        return YK_FILTER_STYLESHEET;
    case network::mojom::RequestDestination::kFont:
        return YK_FILTER_FONT;
    case network::mojom::RequestDestination::kAudio:
    case network::mojom::RequestDestination::kVideo:
    case network::mojom::RequestDestination::kTrack:
        return YK_FILTER_MEDIA;
    case network::mojom::RequestDestination::kEmpty:
        return YK_FILTER_XHR;
    default:
        return YK_FILTER_OTHER;
    }
}

}  // namespace

struct AdBlock::State {
    base::Lock lock;
    yk_filter *filter = nullptr;
    bool loading = false;
    bool enabled = true;
    std::set<std::string> allowed;
    int blocked = 0;
};

AdBlock::AdBlock() : state_(new State()) {}

AdBlock::~AdBlock() {
    delete state_;
}

AdBlock *AdBlock::Get() {
    static AdBlock *instance = new AdBlock();
    return instance;
}

void AdBlock::Load() {
    {
        base::AutoLock hold(state_->lock);
        if (state_->filter || state_->loading)
            return;
        state_->loading = true;
    }
    yk_filter *filter = yk_filter_create();
    if (filter) {
        if (yk_filter_add_builtin(filter) != 0) {
            yk_filter_destroy(filter);
            filter = nullptr;
        } else {
            yk_filter_finish(filter);
            LOG(WARNING) << "yoko: ad block: " << yk_filter_rule_count(filter)
                         << " network rules; "
                         << yk_filter_hiding_count(filter)
                         << " cosmetic rules are parsed but not installed";
        }
    }
    base::AutoLock hold(state_->lock);
    state_->loading = false;
    if (filter)
        state_->filter = filter;
    else
        LOG(ERROR) << "yoko: ad block: rule set could not be built";
}

void AdBlock::SetEnabled(bool enabled) {
    base::AutoLock hold(state_->lock);
    state_->enabled = enabled;
}

void AdBlock::SetAllowedSites(std::set<std::string> sites) {
    base::AutoLock hold(state_->lock);
    state_->allowed = std::move(sites);
}

bool AdBlock::BlocksOn(const GURL &page) {
    if (!page.is_valid() || !page.SchemeIsHTTPOrHTTPS())
        return false;
    base::AutoLock hold(state_->lock);
    if (!state_->enabled || !state_->filter)
        return false;
    return state_->allowed.find(SiteKey(page)) == state_->allowed.end();
}

bool AdBlock::Blocks(const GURL &request, const GURL &page, yk_filter_type type) {
    if (!request.is_valid() || !page.is_valid() ||
        !page.SchemeIsHTTPOrHTTPS())
        return false;
    if (request.host().empty())
        return false;
    // Load publishes the immutable filter once for the lifetime of the browser
    const yk_filter *filter;
    {
        base::AutoLock hold(state_->lock);
        filter = state_->filter;
        if (!state_->enabled || !filter)
            return false;
        if (!state_->allowed.empty() && state_->allowed.find(SiteKey(page)) != state_->allowed.end())
            return false;
    }

    const std::string &url = request.spec();
    std::string_view host = request.host();
    std::string_view page_host = page.host();
    yk_filter_request info;
    info.url = url.c_str();
    info.url_length = url.size();
    info.host = host.data();
    info.host_length = host.size();
    info.page_host = page_host.data();
    info.page_host_length = page_host.size();
    info.type = type;
    info.third_party = host == page_host ? 0 : YK_FILTER_UNKNOWN_PARTY;
    int decision = yk_filter_blocks(filter, &info);
    if (decision != YK_FILTER_NEEDS_PARTY)
        return decision != 0;
    info.third_party = !net::registry_controlled_domains::SameDomainOrHost(
        page, request, net::registry_controlled_domains::INCLUDE_PRIVATE_REGISTRIES);
    return yk_filter_blocks(filter, &info) != 0;
}

int AdBlock::blocked_count() const {
    base::AutoLock hold(state_->lock);
    return state_->blocked;
}

void AdBlock::CountBlocked() {
    base::AutoLock hold(state_->lock);
    if (state_->blocked < INT32_MAX)
        ++state_->blocked;
}

namespace {

/* the renderer's per-document filter. our rules live in this process, so the
   filter asks the one AdBlock for each request and reports the ones dropped */
class DocumentFilter : public blink::WebDocumentSubresourceFilter {
public:
    explicit DocumentFilter(const GURL &top) : top_(top) {}

    LoadPolicy GetLoadPolicy(
        const blink::WebURL &url,
        network::mojom::RequestDestination destination,
        subresource_filter::ScopedRule *out_rule) override {
        (void)out_rule;
        return AdBlock::Get()->Blocks(GURL(url), top_, TypeOf(destination))
                   ? kDisallow
                   : kAllow;
    }

    LoadPolicy GetLoadPolicyForWebSocketConnect(
        const blink::WebURL &url) override {
        return AdBlock::Get()->Blocks(GURL(url), top_, YK_FILTER_WEBSOCKET)
                   ? kDisallow
                   : kAllow;
    }

    LoadPolicy GetLoadPolicyForWebTransportConnect(
        const blink::WebURL &url) override {
        return AdBlock::Get()->Blocks(GURL(url), top_, YK_FILTER_OTHER)
                   ? kDisallow
                   : kAllow;
    }

    void GetDomainSelectors(
        std::vector<std::string_view> &out_selectors) override {
        (void)out_selectors;
    }
    bool MaybeHasStyleRule(uint32_t hash) override {
        (void)hash;
        return false;
    }
    void GetSelectorsByClass(std::string_view class_name, uint32_t hash,
                             std::vector<std::string_view> &out) override {
        (void)class_name;
        (void)hash;
        (void)out;
    }
    void GetSelectorsById(std::string_view id_name, uint32_t hash,
                          std::vector<std::string_view> &out) override {
        (void)id_name;
        (void)hash;
        (void)out;
    }
    bool IsDryRun() override { return false; }
    uint64_t GetRulesetId() const override { return 1; }
    void ReportDisallowedLoad() override { AdBlock::Get()->CountBlocked(); }
    bool ShouldLogToConsole() override { return false; }

private:
    GURL top_;
};

class DocumentAgent : public content::RenderFrameObserver {
public:
    explicit DocumentAgent(content::RenderFrame *frame)
        : content::RenderFrameObserver(frame) {}

    void DidCreateNewDocument() override {
        blink::WebLocalFrame *frame = render_frame()->GetWebFrame();
        blink::WebDocumentLoader *loader = frame->GetDocumentLoader();
        if (!loader)
            return;
        url::Origin top = frame->Top()->GetSecurityOrigin();
        GURL top_url(top.GetURL());
        if (!AdBlock::Get()->BlocksOn(top_url))
            return;
        loader->SetSubresourceFilter(new DocumentFilter(top_url));
    }

    void OnDestruct() override { delete this; }
};

class AdThrottle : public content::NavigationThrottle {
public:
    using content::NavigationThrottle::NavigationThrottle;

    ThrottleCheckResult WillStartRequest() override { return Check(); }
    ThrottleCheckResult WillRedirectRequest() override { return Check(); }
    const char *GetNameForLogging() override { return "YokoAdBlock"; }

private:
    ThrottleCheckResult Check() {
        content::NavigationHandle *handle = navigation_handle();
        content::RenderFrameHost *parent = handle->GetParentFrame();
        if (!parent)
            return PROCEED;
        content::RenderFrameHost *top = parent->GetMainFrame();
        if (!top)
            return PROCEED;
        if (!AdBlock::Get()->Blocks(handle->GetURL(),
                                    top->GetLastCommittedURL(),
                                    YK_FILTER_SUBDOCUMENT))
            return PROCEED;
        AdBlock::Get()->CountBlocked();
        LOG(INFO) << "yoko: ad block: blocked frame " << handle->GetURL().spec();
        return BLOCK_REQUEST_AND_COLLAPSE;
    }
};

}  // namespace

void CreateAdBlockAgent(content::RenderFrame *render_frame) {
    if (render_frame)
        new DocumentAgent(render_frame);
}

void AddAdBlockThrottle(content::NavigationThrottleRegistry &registry) {
    if (registry.GetNavigationHandle().IsInMainFrame())
        return;
    registry.AddThrottle(std::make_unique<AdThrottle>(registry));
}

}  // namespace yoko
