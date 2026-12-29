#ifndef YOKO_IOS_SHELL_YK_IDENTITY_H
#define YOKO_IOS_SHELL_YK_IDENTITY_H

#include <string>

namespace blink {
struct UserAgentOverride;
struct UserAgentMetadata;
}

namespace content {
class ClientHintsControllerDelegate;
}

namespace yoko {

blink::UserAgentOverride TabIdentity(bool desktop);
content::ClientHintsControllerDelegate *ClientHints();
std::string UserAgent();
blink::UserAgentMetadata UserAgentMetadata(const std::string &user_agent);

}  // namespace yoko

#endif
