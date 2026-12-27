#ifndef YOKO_IOS_SHELL_YK_AD_BLOCK_H
#define YOKO_IOS_SHELL_YK_AD_BLOCK_H

#include <set>
#include <string>

#include "yoko_ios/core/yk_filter.h"

class GURL;

namespace content {
class NavigationThrottleRegistry;
class RenderFrame;
}

namespace yoko {

/* the ad and tracker blocker. one immutable rule set, loaded once; the enable
   and site choices are read on every request. one process, so the renderer
   and the browser share the state */
class AdBlock {
public:
    static AdBlock *Get();

    AdBlock(const AdBlock &) = delete;
    AdBlock &operator=(const AdBlock &) = delete;

    void Load();
    static void CheckSubframe(content::NavigationThrottleRegistry &registry);
    void ApplySettings(bool enabled, std::set<std::string> allowed);
    bool BlocksOn(const GURL &page);
    bool Blocks(const GURL &request, const GURL &page, yk_filter_type type);
    int blocked_count() const;
    void CountBlocked();

private:
    AdBlock();
    ~AdBlock();

    struct State;
    State *state_;
};

void CreateAdBlockAgent(content::RenderFrame *render_frame);

}  // namespace yoko

#endif
