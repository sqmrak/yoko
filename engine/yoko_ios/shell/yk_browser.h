#ifndef YOKO_IOS_SHELL_YK_BROWSER_H
#define YOKO_IOS_SHELL_YK_BROWSER_H

#import <UIKit/UIKit.h>
#import "yoko_ios/shell/yk_theme.h"

#ifdef __cplusplus
class GURL;
enum class YKTabDestination { Current, Foreground, Background };
namespace content {
class Shell;
}
#endif

@class YKSignIn;

void YKShowLaunch(void);

/* one tab: its shell, its address and what its page has told the interface */
@interface YKTab : NSObject

@property(nonatomic, readonly) BOOL hasPage;
@property(nonatomic, copy) NSString *url;
@property(nonatomic, copy) NSString *title;
@property(nonatomic, assign) BOOL ntp;
@property(nonatomic, assign) BOOL withoutHistory;
@property(nonatomic, assign) NSUInteger groupID;
@property(nonatomic, retain) UIImage *preview;
@property(nonatomic, readonly) BOOL loading;
@property(nonatomic, readonly) BOOL canGoBack;
@property(nonatomic, readonly) BOOL canGoForward;
@property(nonatomic, readonly) BOOL secure;
@property(nonatomic, assign) double progress;

- (NSString *)displayTitle;
+ (UIImage *)iconForURL:(NSString *)url;

@end

/* the one window, the tabs and the browser interface around them. main thread
   except where a method says otherwise */
@interface YKBrowserController : UIViewController

+ (YKBrowserController *)sharedController;
+ (void)useHostWindow;

@property(nonatomic, readonly, retain) UIWindow *window;
@property(nonatomic, readonly, copy) NSArray *tabs;
@property(nonatomic, readonly, assign) YKTab *selectedTab;
@property(nonatomic, readonly, retain) YKTheme *theme;

#ifdef __cplusplus
- (void)shellDidOpen:(content::Shell *)shell;
- (void)shellDidClose:(content::Shell *)shell;
- (void)shellDidChangeContents:(content::Shell *)shell;
- (void)updateShell:(content::Shell *)shell;
- (void)setFullscreen:(BOOL)fullscreen forShell:(content::Shell *)shell;
- (void)showMatch:(int)active of:(int)matches request:(int)request forShell:(content::Shell *)shell;
- (void)openURL:(const GURL &)url destination:(YKTabDestination)destination;
- (void)lockOrientations:(NSUInteger)orientations
                forShell:(content::Shell *)shell;
#endif

- (void)openInNewTabAndSelect:(NSString *)text;
- (void)didEnterBackground;
- (void)didBecomeActive;
- (void)discardBackgroundTabs;

- (void)newTab;
- (void)newTabWithoutHistory:(BOOL)withoutHistory;
- (void)selectTab:(YKTab *)tab;
- (void)ungroupTabs:(NSUInteger)group;
- (void)groupTabs:(NSArray *)tabs;
- (void)moveTab:(YKTab *)tab toTab:(YKTab *)destination;
- (void)closeTab:(YKTab *)tab;
- (void)closeTabsWithoutHistory:(BOOL)withoutHistory;
- (void)navigateToText:(NSString *)text;
- (BOOL)isBookmarked;
- (BOOL)isDesktopSite;
- (BOOL)isAdBlockOn;
- (void)applyAdBlockSettings;
- (void)showTabSwitcher;
- (void)hideTabSwitcher;
- (void)presentScreen:(UIViewController *)root;
- (BOOL)beginSignIn:(YKSignIn *)request;
- (void)checkForUpdates;
- (void)openRecentTab:(NSString *)url;
- (void)showNotice:(NSString *)text;

- (void)applyLanguage;
- (void)applySearchEngine;
- (void)applyTheme;
- (void)applyToolbarSettings;
- (void)applySiteSettings;
@property(nonatomic, assign) BOOL debugOverlayEnabled;
- (void)applyPageZoom;
- (void)clearBrowsingDataHistory:(BOOL)history
                         siteData:(BOOL)siteData
                            cache:(BOOL)cache;

/* commands used by the menu and for a computer's test:
   newtab, tabs, menu, home, back, forward, reload, stop, history, bookmarks,
   settings, find, bookmark, desktop, adblock, address, recent, cleardata,
   about, log, share, close, dismiss */
- (void)performCommand:(NSString *)name;

@end

#endif
