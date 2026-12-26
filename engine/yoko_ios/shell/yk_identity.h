#ifndef YOKO_IOS_SHELL_YK_IDENTITY_H
#define YOKO_IOS_SHELL_YK_IDENTITY_H

#include <string>

#include "third_party/blink/public/common/user_agent/user_agent_metadata.h"

namespace content {
class ClientHintsControllerDelegate;
}

namespace yoko {

/* a reduced Chrome user agent: the Android 10 device name K, and the tablet
   form without Mobile when the kernel machine is an iPad */
std::string UserAgent();

/* the Macintosh form used by the Desktop site command */
std::string DesktopUserAgent();

blink::UserAgentMetadata UserAgentMetadata(const std::string& user_agent);

content::ClientHintsControllerDelegate* ClientHints();

}  // namespace yoko

#endif
