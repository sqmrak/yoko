#import "yoko_ios/YKWebView.h"
#import "yoko_ios/shell/yk_browser.h"

#include <memory>
#include <utility>

#include "base/at_exit.h"
#include "base/command_line.h"
#include "base/no_destructor.h"
#include "base/strings/sys_string_conversions.h"
#include "content/public/app/content_main.h"
#include "content/public/app/content_main_runner.h"
#include "content/public/browser/navigation_controller.h"
#include "content/public/browser/web_contents.h"
#include "content/shell/app/shell_main_delegate.h"
#include "content/shell/browser/shell.h"
#include "ui/base/page_transition_types.h"
#include "ui/gfx/native_ui_types.h"
#include "url/gurl.h"
#include "yoko_ios/shell/yk_startup.h"

namespace {

content::BrowserContext *context;

int StartContent(int argc, const char **argv) {
    // ios keeps the renderer threads alive until the host process exits
    static base::NoDestructor<base::AtExitManager> exit_manager;
    (void)exit_manager;
    if (!base::CommandLine::Init(argc, argv))
        return 1;
    static base::NoDestructor<content::ShellMainDelegate> delegate;
    content::ContentMainParams params(delegate.get());
    params.argc = argc;
    params.argv = argv;
    static auto *runner = content::ContentMainRunner::Create().release();
    int result = content::RunContentProcess(std::move(params), runner);
    if (result != 0 || content::Shell::windows().empty())
        return 1;
    auto *blank = content::Shell::windows().front()->web_contents();
    blank->WasHidden();
    context = blank->GetBrowserContext();
    return context ? 0 : 1;
}

}  // namespace

@implementation YKWebView {
    std::unique_ptr<content::WebContents> _page;
}

+ (BOOL)startEngine {
    if (![NSThread isMainThread])
        return NO;
    static BOOL started;
    if (started)
        return context != nullptr;
    NSBundle *bundle = [NSBundle mainBundle];
    if (![bundle pathForResource:@"content_shell" ofType:@"pak"] ||
        ![bundle pathForResource:@"icudtl" ofType:@"dat"])
        return NO;
    started = YES;
    [YKBrowserController useHostWindow];
    char name[] = "yoko";
    char *arguments[] = {name, nullptr};
    return YokoRun(1, arguments, true, StartContent) == 0;
}

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self)
        return nil;
    if (![NSThread isMainThread] || !context) {
        [self release];
        return nil;
    }
    content::WebContents::CreateParams params(context);
    params.initially_hidden = true;
    _page = content::WebContents::Create(params);
    UIView *view = _page ? _page->GetNativeView().Get() : nil;
    if (!view) {
        [self release];
        return nil;
    }
    view.frame = self.bounds;
    view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:view];
    return self;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!_page)
        return;
    if (self.window)
        _page->WasShown();
    else
        _page->WasHidden();
}

- (void)dealloc {
    if (_page) {
        [_page->GetNativeView().Get() removeFromSuperview];
        _page.reset();
    }
    [super dealloc];
}

- (BOOL)loadURL:(NSURL *)url {
    if (!_page || !url)
        return NO;
    GURL address(base::SysNSStringToUTF8(url.absoluteString));
    if (!address.is_valid() || !address.SchemeIsHTTPOrHTTPS())
        return NO;
    content::NavigationController::LoadURLParams params(address);
    params.transition_type = ui::PAGE_TRANSITION_TYPED;
    return !!_page->GetController().LoadURLWithParams(params);
}

- (BOOL)canGoBack {
    return _page && _page->GetController().CanGoBack();
}

- (BOOL)canGoForward {
    return _page && _page->GetController().CanGoForward();
}

- (void)goBack {
    if ([self canGoBack])
        _page->GetController().GoBack();
}

- (void)goForward {
    if ([self canGoForward])
        _page->GetController().GoForward();
}

- (void)reload {
    if (_page)
        _page->GetController().Reload(content::ReloadType::NORMAL, false);
}

- (void)stopLoading {
    if (_page)
        _page->Stop();
}

@end
