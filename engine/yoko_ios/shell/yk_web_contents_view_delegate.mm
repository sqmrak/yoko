#import "yoko_ios/shell/yk_ui_internal.h"
#import "yoko_ios/shell/yk_strings.h"
#include "content/shell/browser/shell_web_contents_view_delegate.h"

#import <UIKit/UIKit.h>

#include <memory>

#include "base/memory/weak_ptr.h"
#include "base/strings/sys_string_conversions.h"
#include "content/public/browser/navigation_controller.h"
#include "content/public/browser/web_contents.h"
#include "content/shell/browser/shell_web_contents_view_delegate_creator.h"
#include "third_party/blink/public/common/context_menu_data/edit_flags.h"
#include "ui/base/page_transition_types.h"
#import "yoko_ios/shell/yk_browser.h"

namespace content {

class ShellWebContentsUIButtonHolder {
public:
    id button = nil;
};

}  // namespace content

namespace {

enum {
    YKMenuOpenLink = 1,
    YKMenuOpenInNewTab = 2,
    YKMenuCopyLink = 3,
    YKMenuCopySelection = 4,
};

}  // namespace

@interface YKContextMenu : NSObject
@property(nonatomic, assign) base::WeakPtr<content::WebContents> contents;
@property(nonatomic, assign) content::ContextMenuParams params;
@property(nonatomic, retain) NSArray *actions;
- (instancetype)initWithContents:(content::WebContents *)contents
                          params:(const content::ContextMenuParams &)params;
- (void)showInView:(UIView *)view;
@end

@implementation YKContextMenu

- (instancetype)initWithContents:(content::WebContents *)contents
                          params:(const content::ContextMenuParams &)params {
    self = [super init];
    if (!self)
        return nil;
    if (contents)
        _contents = contents->GetWeakPtr();
    _params = params;
    NSMutableArray *actions = [NSMutableArray array];
    if (params.link_url.is_valid()) {
        [actions addObject:@(YKMenuOpenInNewTab)];
        [actions addObject:@(YKMenuOpenLink)];
        [actions addObject:@(YKMenuCopyLink)];
    }
    if (!params.selection_text.empty())
        [actions addObject:@(YKMenuCopySelection)];
    _actions = [actions copy];
    return self;
}

- (void)dealloc {
    [_actions release];
    [super dealloc];
}

- (void)showInView:(UIView *)view {
    UIWindow *window = view.window;
    if (!window)
        return;
    NSMutableArray *titles = [NSMutableArray array];
    for (NSNumber *action in _actions) {
        switch ([action intValue]) {
        case YKMenuOpenInNewTab:
            [titles addObject:YKText(@"Open in new tab")];
            break;
        case YKMenuOpenLink:
            [titles addObject:YKText(@"Open")];
            break;
        case YKMenuCopyLink:
            [titles addObject:YKText(@"Copy link")];
            break;
        case YKMenuCopySelection:
            [titles addObject:YKText(@"Copy")];
            break;
        }
    }
    [YKPopup showIn:window.rootViewController.view theme:[YKBrowserController sharedController].theme
              title:nil message:nil actions:titles selected:-1 destructive:NO
         completion:^(NSInteger index) {
        [self performAction:index];
    }];
}

- (void)performAction:(NSInteger)buttonIndex {
    base::WeakPtr<content::WebContents> contents = _contents;
    if (buttonIndex >= 0 && buttonIndex < (NSInteger)[_actions count]) {
        NSInteger action = [[_actions objectAtIndex:(NSUInteger)buttonIndex] integerValue];
        switch (action) {
        case YKMenuCopyLink:
            if (_params.link_url.is_valid()) {
                [UIPasteboard generalPasteboard].string =
                    base::SysUTF8ToNSString(_params.link_url.spec());
            }
            break;
        case YKMenuCopySelection:
            [UIPasteboard generalPasteboard].string =
                base::SysUTF16ToNSString(_params.selection_text);
            break;
        case YKMenuOpenInNewTab:
            if (_params.link_url.is_valid())
                [[YKBrowserController sharedController] openURL:_params.link_url
                                                 destination:YKTabDestination::Background];
            break;
        case YKMenuOpenLink:
            if (contents && _params.link_url.is_valid()) {
                content::NavigationController::LoadURLParams load(_params.link_url);
                load.transition_type = ui::PAGE_TRANSITION_LINK;
                contents->GetController().LoadURLWithParams(load);
            }
            break;
        }
    }
    if (contents)
        contents->NotifyContextMenuClosed(_params.link_followed, _params.impression);
}

@end

namespace content {

ShellWebContentsViewDelegate::ShellWebContentsViewDelegate(
    WebContents *web_contents)
    : web_contents_(web_contents) {
    hidden_button_ = std::make_unique<ShellWebContentsUIButtonHolder>();
}

ShellWebContentsViewDelegate::~ShellWebContentsViewDelegate() = default;

void ShellWebContentsViewDelegate::ShowContextMenu(
    content::RenderFrameHost &render_frame_host,
    const content::ContextMenuParams &params) {
    (void)render_frame_host;
    if (!web_contents_)
        return;
    UIView *view = web_contents_->GetNativeView().Get();
    if (!view || !view.window || ![YKBrowserController sharedController])
        return;
    YKContextMenu *menu = [[[YKContextMenu alloc]
        initWithContents:web_contents_ params:params] autorelease];
    if (!menu)
        return;
    [menu showInView:view];
}

std::unique_ptr<WebContentsViewDelegate>
CreateShellWebContentsViewDelegate(WebContents *web_contents) {
    return std::make_unique<ShellWebContentsViewDelegate>(web_contents);
}

}  // namespace content
