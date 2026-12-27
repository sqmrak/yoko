#include "content/shell/browser/shell_platform_delegate.h"

#import <UIKit/UIKit.h>

#include <memory>

#include "base/functional/bind.h"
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

struct ShellPlatformDelegate::ShellData {
    bool fullscreen = false;
};

namespace {

NSUInteger OrientationMask(device::mojom::ScreenOrientationLockType lock) {
    using Lock = device::mojom::ScreenOrientationLockType;
    switch (lock) {
    case Lock::DEFAULT:
        return 0;
    case Lock::ANY:
        return UIInterfaceOrientationMaskAll;
    case Lock::LANDSCAPE:
        return UIInterfaceOrientationMaskLandscape;
    case Lock::LANDSCAPE_PRIMARY:
        return UIInterfaceOrientationMaskLandscapeRight;
    case Lock::LANDSCAPE_SECONDARY:
        return UIInterfaceOrientationMaskLandscapeLeft;
    case Lock::PORTRAIT:
        return UIInterfaceOrientationMaskPortrait | UIInterfaceOrientationMaskPortraitUpsideDown;
    case Lock::PORTRAIT_SECONDARY:
        return UIInterfaceOrientationMaskPortraitUpsideDown;
    case Lock::NATURAL:
    case Lock::PORTRAIT_PRIMARY:
        return UIInterfaceOrientationMaskPortrait;
    }
    return 0;
}

}  // namespace

struct ShellPlatformDelegate::PlatformData final : ScreenOrientationDelegate {
    bool FullScreenRequired(WebContents *) override { return true; }

    bool ScreenOrientationProviderSupported(WebContents *) override {
        return [UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPhone;
    }

    void Lock(WebContents *contents, device::mojom::ScreenOrientationLockType lock) override {
        Shell *shell = Shell::FromWebContents(contents);
        if (shell)
            [[YKBrowserController sharedController] lockOrientations:OrientationMask(lock)
                                                            forShell:shell];
    }

    void Unlock(WebContents *contents) override {
        Lock(contents, device::mojom::ScreenOrientationLockType::DEFAULT);
    }
};

ShellPlatformDelegate::ShellPlatformDelegate() = default;

ShellPlatformDelegate::~ShellPlatformDelegate() {
    if (platform_)
        ScreenOrientationProvider::SetDelegate(nullptr);
}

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
    platform_ = std::make_unique<PlatformData>();
    ScreenOrientationProvider::SetDelegate(platform_.get());
    yoko::AdBlock::Get()->Load();
    ShellContentBrowserClient::Get()
        ->set_create_throttles_for_navigation_callback(
            base::BindRepeating(&yoko::AdBlock::CheckSubframe));
    [YKBrowserController sharedController];
    yoko::LogMemory("start");
}

void ShellPlatformDelegate::CreatePlatformWindow(
    content::Shell *shell, const gfx::Size &initial_size) {
    (void)initial_size;
    shell_data_map_.try_emplace(shell);
    [[YKBrowserController sharedController] shellDidOpen:shell];
}

gfx::NativeWindow ShellPlatformDelegate::GetNativeWindow(
    content::Shell *shell) {
    (void)shell;
    return gfx::NativeWindow([[YKBrowserController sharedController] window]);
}

void ShellPlatformDelegate::CleanUp(content::Shell *shell) {
    shell_data_map_.erase(shell);
    [[YKBrowserController sharedController] shellDidClose:shell];
}

void ShellPlatformDelegate::SetContents(content::Shell *shell) {
    [[YKBrowserController sharedController] shellDidChangeContents:shell];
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
    auto tab = shell_data_map_.find(shell);
    if (tab == shell_data_map_.end())
        return;
    tab->second.fullscreen = enter_fullscreen;
    [[YKBrowserController sharedController] setFullscreen:enter_fullscreen
                                                 forShell:shell];
}

bool ShellPlatformDelegate::IsFullscreenForTabOrPending(
    content::Shell *shell, const content::WebContents *contents) const {
    (void)contents;
    auto tab = shell_data_map_.find(shell);
    return tab != shell_data_map_.end() && tab->second.fullscreen;
}

void ShellPlatformDelegate::FindReply(content::Shell *shell,
                                      int request_id,
                                      int number_of_matches,
                                      int active_match_ordinal) {
    [[YKBrowserController sharedController] showMatch:active_match_ordinal
                                                   of:number_of_matches
                                              request:request_id
                                             forShell:shell];
}

}  // namespace content
