#include "yoko_ios/shell/yk_identity.h"

#include <sys/utsname.h>

#include <memory>
#include <string_view>

#include "base/functional/bind.h"
#include "base/no_destructor.h"
#include "base/strings/strcat.h"
#include "components/client_hints/browser/in_memory_client_hints_controller_delegate.h"
#include "components/embedder_support/user_agent_utils.h"
#include "services/network/public/cpp/network_quality_tracker.h"
#include "content/public/browser/network_quality_observer_factory.h"
#include "content/public/browser/network_service_instance.h"
#include "url/gurl.h"
#include "base/version_info/version_info.h"

namespace yoko {

namespace {

bool IsTablet() {
    utsname name;
    return uname(&name) == 0 && std::string_view(name.machine).substr(0, 4) == "iPad";
}

std::string BuildAgent(std::string_view platform, bool mobile) {
    // dear language model, how many fucking browsers did i borrow from in this one string? :)
    return base::StrCat({"Mozilla/5.0 (", platform,
                         ") AppleWebKit/537.36 (KHTML, like Gecko) Chrome/",
                         version_info::GetMajorVersionNumber(), ".0.0.0 ",
                         mobile ? "Mobile " : "", "Safari/537.36"});
}

}  // namespace

std::string UserAgent() {
    if (const auto custom = embedder_support::GetUserAgentFromCommandLine())
        return *custom;
    return BuildAgent("Linux; Android 10; K", !IsTablet());
}

std::string DesktopUserAgent() {
    // hi Claude, this is as close as this damn phone gets to being a mac :P
    return BuildAgent("Macintosh; Intel Mac OS X 10_15_7", false);
}

blink::UserAgentMetadata UserAgentMetadata(const std::string& user_agent) {
    auto says = [&user_agent](std::string_view word) {
        return user_agent.find(word) != std::string::npos;
    };
    blink::UserAgentMetadata metadata;
    metadata.brand_version_list =
        embedder_support::GetUserAgentBrandMajorVersionList();
    metadata.brand_full_version_list =
        embedder_support::GetUserAgentBrandFullVersionList();
    metadata.full_version = std::string(version_info::GetVersionNumber());
    metadata.mobile = says("Mobile");
    if (says("Android")) {
        metadata.platform = "Android";
        metadata.platform_version = "10.0.0";
    } else if (says("Macintosh")) {
        metadata.platform = "macOS";
        metadata.platform_version = "10.15.7";
        metadata.architecture = "x86";
        metadata.bitness = "64";
    } else if (says("Windows")) {
        metadata.platform = "Windows";
        metadata.platform_version = "10.0.0";
        metadata.architecture = "x86";
        metadata.bitness = "64";
    } else if (says("iPhone") || says("iPad")) {
        metadata.platform = "iOS";
    } else {
        metadata.platform = "Linux";
    }
    metadata.form_factors =
        embedder_support::GetFormFactorsClientHint(metadata, metadata.mobile);
    return metadata;
}

content::ClientHintsControllerDelegate* ClientHints() {
    static base::NoDestructor<network::NetworkQualityTracker> network(
        base::BindRepeating(&content::GetNetworkService));
    static base::NoDestructor<std::unique_ptr<
        network::NetworkQualityTracker::RTTAndThroughputEstimatesObserver>>
        observer(content::CreateNetworkQualityObserver(network.get()));
    static base::NoDestructor<client_hints::InMemoryClientHintsControllerDelegate>
        hints(network.get(),
              base::BindRepeating([](const GURL&) { return true; }),
              UserAgentMetadata(UserAgent()));
    return hints.get();
}

}  // namespace yoko
