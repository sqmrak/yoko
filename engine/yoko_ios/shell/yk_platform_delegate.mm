#include "content/shell/browser/shell_platform_delegate.h"

#import <UIKit/UIKit.h>

#include <memory>
#include <set>

#include "base/functional/bind.h"
#include "base/no_destructor.h"
#if defined(__arm__) && !defined(__arm64__)
#include "base/logging.h"
#include "partition_alloc/page_allocator.h"
#include "partition_alloc/partition_alloc_constants.h"
#include "yoko_ios/shell/yk_memory_budget.h"
#endif
#include "base/i18n/rtl.h"
#include "content/browser/screen_orientation/screen_orientation_provider.h"
#include "content/public/browser/screen_orientation_delegate.h"
#include "content/public/browser/web_contents.h"
#include "content/shell/browser/shell.h"
#include "content/shell/browser/shell_content_browser_client.h"
#include "content/shell/browser/shell_file_select_helper.h"
#include "services/device/public/mojom/screen_orientation_lock_types.mojom.h"
#include "ui/display/screen.h"
#include "ui/gfx/native_ui_types.h"
#include "url/gurl.h"
#include "yoko_ios/shell/yk_ad_block.h"
#include "yoko_ios/shell/yk_memory_report.h"
#include "yoko_ios/shell/yk_strings.h"
#import "yoko_ios/shell/yk_browser.h"

namespace content {

struct ShellPlatformDelegate::ShellData {};
struct ShellPlatformDelegate::PlatformData {
    std::set<content::Shell *> fullscreen;
};

namespace {

class OrientationDelegate : public content::ScreenOrientationDelegate {
public:
    bool FullScreenRequired(content::WebContents *contents) override {
        (void)contents;
        return true;
    }

    void Lock(content::WebContents *contents,
              device::mojom::ScreenOrientationLockType lock) override {
        NSUInteger mask = 0;
        switch (lock) {
        case device::mojom::ScreenOrientationLockType::PORTRAIT_PRIMARY:
        case device::mojom::ScreenOrientationLockType::NATURAL:
            mask = UIInterfaceOrientationMaskPortrait;
            break;
        case device::mojom::ScreenOrientationLockType::PORTRAIT_SECONDARY:
            mask = UIInterfaceOrientationMaskPortraitUpsideDown;
            break;
        case device::mojom::ScreenOrientationLockType::LANDSCAPE_PRIMARY:
            mask = UIInterfaceOrientationMaskLandscapeRight;
            break;
        case device::mojom::ScreenOrientationLockType::LANDSCAPE_SECONDARY:
            mask = UIInterfaceOrientationMaskLandscapeLeft;
            break;
        case device::mojom::ScreenOrientationLockType::LANDSCAPE:
            mask = UIInterfaceOrientationMaskLandscape;
            break;
        case device::mojom::ScreenOrientationLockType::PORTRAIT:
            mask = UIInterfaceOrientationMaskPortrait |
                   UIInterfaceOrientationMaskPortraitUpsideDown;
            break;
        case device::mojom::ScreenOrientationLockType::ANY:
            mask = UIInterfaceOrientationMaskAll;
            break;
        case device::mojom::ScreenOrientationLockType::DEFAULT:
            break;
        }
        content::Shell *shell = content::Shell::FromWebContents(contents);
        [[YKBrowserController sharedController] lockOrientations:mask
                                                        forShell:shell];
    }

    bool ScreenOrientationProviderSupported(
        content::WebContents *contents) override {
        (void)contents;
        return [UIDevice currentDevice].userInterfaceIdiom ==
               UIUserInterfaceIdiomPhone;
    }

    void Unlock(content::WebContents *contents) override {
        content::Shell *shell = content::Shell::FromWebContents(contents);
        [[YKBrowserController sharedController] lockOrientations:0
                                                        forShell:shell];
    }
};

}  // namespace

ShellPlatformDelegate::ShellPlatformDelegate() = default;
ShellPlatformDelegate::~ShellPlatformDelegate() = default;

void ShellPlatformDelegate::Initialize(const gfx::Size &default_window_size) {
    (void)default_window_size;
#if defined(__arm__) && !defined(__arm64__)
    unsigned reserve = yk_mapping_reserve(partition_alloc::internal::kSuperPageSize);
    if (!partition_alloc::ReserveAddressSpace(reserve))
        LOG(WARNING) << "yoko: could not reserve " << reserve << " bytes for aligned mappings";
#endif
    screen_ = std::make_unique<display::ScopedNativeScreen>();
    std::string languages = yoko::AcceptLanguages();
    base::i18n::SetICUDefaultLocale(languages.substr(0, languages.find(',')));
    static base::NoDestructor<OrientationDelegate> orientation;
    content::ScreenOrientationProvider::SetDelegate(orientation.get());
    yoko::AdBlock::Get()->Load();
    ShellContentBrowserClient::Get()
        ->set_create_throttles_for_navigation_callback(
            base::BindRepeating(&yoko::AddAdBlockThrottle));
    platform_ = std::make_unique<PlatformData>();
    [YKBrowserController sharedController];
    yoko::LogMemory("start");
}

void ShellPlatformDelegate::CreatePlatformWindow(
    content::Shell *shell, const gfx::Size &initial_size) {
    (void)initial_size;
    shell_data_map_[shell];
    [[YKBrowserController sharedController] addShell:shell];
}

gfx::NativeWindow ShellPlatformDelegate::GetNativeWindow(
    content::Shell *shell) {
    (void)shell;
    return gfx::NativeWindow([[YKBrowserController sharedController] window]);
}

void ShellPlatformDelegate::CleanUp(content::Shell *shell) {
    shell_data_map_.erase(shell);
    if (platform_)
        platform_->fullscreen.erase(shell);
    [[YKBrowserController sharedController] removeShell:shell];
}

void ShellPlatformDelegate::SetContents(content::Shell *shell) {
    [[YKBrowserController sharedController] attachContentsOfShell:shell];
}

void ShellPlatformDelegate::ResizeWebContent(content::Shell *shell,
                                             const gfx::Size &content_size) {
    (void)shell;
    (void)content_size;
}

void ShellPlatformDelegate::EnableUIControl(content::Shell *shell,
                                            UIControl control,
                                            bool is_enabled) {
    (void)control;
    (void)is_enabled;
    [[YKBrowserController sharedController] updateShell:shell];
}

void ShellPlatformDelegate::SetAddressBarURL(content::Shell *shell,
                                             const GURL &url) {
    (void)url;
    [[YKBrowserController sharedController] updateShell:shell];
}

void ShellPlatformDelegate::SetIsLoading(content::Shell *shell, bool loading) {
    (void)loading;
    [[YKBrowserController sharedController] updateShell:shell];
}

void ShellPlatformDelegate::SetTitle(content::Shell *shell,
                                     const std::u16string &title) {
    (void)title;
    [[YKBrowserController sharedController] updateShell:shell];
}

void ShellPlatformDelegate::MainFrameCreated(content::Shell *shell,
                                             content::RenderFrameHost *frame) {
    (void)shell;
    (void)frame;
}

bool ShellPlatformDelegate::DestroyShell(content::Shell *shell) {
    (void)shell;
    return false;
}

std::unique_ptr<content::ColorChooser>
ShellPlatformDelegate::OpenColorChooser(
    content::WebContents *contents, SkColor color,
    const std::vector<blink::mojom::ColorSuggestionPtr> &suggestions) {
    (void)contents;
    (void)color;
    (void)suggestions;
    return nullptr;
}

void ShellPlatformDelegate::RunFileChooser(
    content::RenderFrameHost *frame_host,
    scoped_refptr<content::FileSelectListener> listener,
    const blink::mojom::FileChooserParams &params) {
    content::ShellFileSelectHelper::RunFileChooser(
        frame_host, std::move(listener), params);
}

void ShellPlatformDelegate::ToggleFullscreenModeForTab(
    content::Shell *shell, content::WebContents *contents,
    bool enter_fullscreen) {
    (void)contents;
    if (platform_) {
        if (enter_fullscreen)
            platform_->fullscreen.insert(shell);
        else
            platform_->fullscreen.erase(shell);
    }
    [[YKBrowserController sharedController] setFullscreen:enter_fullscreen
                                                 forShell:shell];
}

bool ShellPlatformDelegate::IsFullscreenForTabOrPending(
    content::Shell *shell, const content::WebContents *contents) const {
    (void)contents;
    return platform_ && platform_->fullscreen.count(shell) != 0;
}

void ShellPlatformDelegate::FindReply(content::Shell *shell,
                                      int number_of_matches,
                                      int active_match_ordinal) {
    [[YKBrowserController sharedController] findReplyForShell:shell
                                                       matches:number_of_matches
                                                        active:active_match_ordinal];
}

}  // namespace content
