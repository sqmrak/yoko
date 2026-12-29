#include "yoko_ios/shell/yk_identity.h"

#include <sys/utsname.h>

#include <memory>
#include <string_view>

#include "base/functional/bind.h"
#include "base/no_destructor.h"
#include "base/strings/strcat.h"
#include "base/version_info/version_info.h"
#include "components/client_hints/browser/in_memory_client_hints_controller_delegate.h"
#include "components/embedder_support/user_agent_utils.h"
#include "services/network/public/cpp/network_quality_tracker.h"
#include "content/public/browser/network_quality_observer_factory.h"
#include "content/public/browser/network_service_instance.h"
#include "third_party/blink/public/common/user_agent/user_agent_metadata.h"
#include "url/gurl.h"

namespace yoko {

namespace {

std::string ChromeAgent(const std::string &platform, bool mobile) {
    std::string product = base::StrCat({"Chrome/", version_info::GetMajorVersionNumber(),
                                       ".0.0.0"});
    if (mobile)
        product += " Mobile";
    return embedder_support::BuildUserAgentFromOSAndProduct(platform, product);
}

struct PlatformHint {
    std::string_view token;
    const char *platform;
    const char *version;
    bool desktop_x86;
};

constexpr PlatformHint kPlatforms[] = {
    {"Android", "Android", "10.0.0", false},
    {"Macintosh", "macOS", "10.15.7", true},
    {"Windows", "Windows", "10.0.0", true},
    {"iPhone", "iOS", "", false},
    {"iPad", "iOS", "", false},
};

}  // namespace

std::string UserAgent() {
    if (auto override_agent = embedder_support::GetUserAgentFromCommandLine())
        return *override_agent;
    utsname system;
    bool tablet = uname(&system) == 0 && std::string_view(system.machine).starts_with("iPad");
    return ChromeAgent("Linux; Android 10; K", !tablet);
}

blink::UserAgentMetadata UserAgentMetadata(const std::string& user_agent) {
    // desktop requests change the platform but keep the same Chromium brands
    static const base::NoDestructor<blink::UserAgentMetadata> brands([] {
        blink::UserAgentMetadata value;
        value.full_version = version_info::GetVersionNumber();
        value.brand_version_list = embedder_support::GetUserAgentBrandMajorVersionList();
        value.brand_full_version_list = embedder_support::GetUserAgentBrandFullVersionList();
        return value;
    }());
    auto metadata = *brands;
    metadata.mobile = user_agent.find("Mobile") != std::string::npos;
    metadata.platform = "Linux";
    for (const auto &hint : kPlatforms) {
        if (user_agent.find(hint.token) == std::string::npos)
            continue;
        metadata.platform = hint.platform;
        metadata.platform_version = hint.version;
        if (hint.desktop_x86) {
            metadata.architecture = "x86";
            metadata.bitness = "64";
        }
        break;
    }
    metadata.form_factors =
        embedder_support::GetFormFactorsClientHint(metadata, metadata.mobile);
    return metadata;
}

blink::UserAgentOverride TabIdentity(bool desktop) {
    // Chromium sends client hints separately from the HTTP user agent
    auto agent = desktop ? ChromeAgent("Macintosh; Intel Mac OS X 10_15_7", false)
                         : UserAgent();
    return {agent, UserAgentMetadata(agent)};
}

content::ClientHintsControllerDelegate* ClientHints() {
    // the observer must stay attached to the tracker used by the hint delegate
    struct Hints {
        network::NetworkQualityTracker tracker{base::BindRepeating(&content::GetNetworkService)};
        std::unique_ptr<network::NetworkQualityTracker::RTTAndThroughputEstimatesObserver>
            observer = content::CreateNetworkQualityObserver(&tracker);
        client_hints::InMemoryClientHintsControllerDelegate delegate{
            &tracker, base::BindRepeating([](const GURL&) { return true; }),
            UserAgentMetadata(UserAgent())};
    };
    static base::NoDestructor<Hints> hints;
    return &hints->delegate;
}

}  // namespace yoko
