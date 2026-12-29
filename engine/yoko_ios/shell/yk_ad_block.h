#ifndef YOKO_IOS_SHELL_YK_AD_BLOCK_H
#define YOKO_IOS_SHELL_YK_AD_BLOCK_H

#include <set>
#include <string>

namespace content {
class ShellContentBrowserClient;
class RenderFrame;
}

namespace yoko {

void InstallNavigationFilter(content::ShellContentBrowserClient &client);
void SetFilterPolicy(bool enabled, std::set<std::string> exceptions);
void CreateAdBlockAgent(content::RenderFrame *render_frame);

}  // namespace yoko

#endif
