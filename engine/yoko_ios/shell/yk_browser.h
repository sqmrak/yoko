#ifndef YOKO_IOS_SHELL_YK_BROWSER_H
#define YOKO_IOS_SHELL_YK_BROWSER_H

#import <UIKit/UIKit.h>
#import "yoko_ios/shell/yk_theme.h"

#ifdef __cplusplus
class GURL;
namespace content {
class Shell;
}
#endif

@class YKSignIn;

void YKShowLaunch(void);
void YKPlayLaunch(void);

/* one tab: its shell, its address and what its page has told the interface */
@interface YKTab : NSObject

#ifdef __cplusplus
@property(nonatomic, assign) content::Shell *shell;
#endif
@property(nonatomic, copy) NSString *url;
@property(nonatomic, copy) NSString *title;
@property(nonatomic, assign) BOOL ntp;
@property(nonatomic, assign) BOOL withoutHistory;
@property(nonatomic, assign) NSUInteger groupID;
@property(nonatomic, retain) UIImage *preview;
@property(nonatomic, assign) BOOL fromNtp;
@property(nonatomic, assign) BOOL loading;
@property(nonatomic, assign) BOOL canGoBack;
@property(nonatomic, assign) BOOL canGoForward;
@property(nonatomic, assign) BOOL secure;
@property(nonatomic, assign) double progress;
@property(nonatomic, assign) NSTimeInterval lastShown;
@property(nonatomic, assign) BOOL fullscreen;

- (NSString *)displayTitle;
+ (UIImage *)iconForURL:(NSString *)url;

@end

/* the one window, the tabs and the browser interface around them. main thread
   except where a method says otherwise */
@interface YKBrowserController : UIViewController

+ (YKBrowserController *)sharedController;

@property(nonatomic, readonly, retain) UIWindow *window;
@property(nonatomic, readonly, copy) NSArray *tabs;
@property(nonatomic, readonly, assign) YKTab *selectedTab;
@property(nonatomic, readonly, retain) YKTheme *theme;

#ifdef __cplusplus
- (void)addShell:(content::Shell *)shell;
- (void)removeShell:(content::Shell *)shell;
- (void)attachContentsOfShell:(content::Shell *)shell;
- (void)updateShell:(content::Shell *)shell;
- (void)setFullscreen:(BOOL)fullscreen forShell:(content::Shell *)shell;
- (void)findReplyForShell:(content::Shell *)shell
                   matches:(int)matches
                    active:(int)active;
- (void)openURL:(const GURL &)url;
- (void)openInNewTab:(const GURL &)url;
- (void)openInNewTabAndSelect:(NSString *)text;
#endif

- (void)lockOrientations:(NSUInteger)orientations
                forShell:(content::Shell *)shell;
- (void)didEnterBackground;
- (void)didBecomeActive;
- (BOOL)isAudible;
- (void)discardBackgroundTabs;

- (void)newTab;
- (void)newTabWithoutHistory:(BOOL)withoutHistory;
- (void)selectTab:(YKTab *)tab;
- (void)ungroupTabs:(NSUInteger)group;
- (void)groupTabs:(NSArray *)tabs;
- (void)moveTab:(YKTab *)tab toTab:(YKTab *)destination;
- (void)closeTab:(YKTab *)tab;
- (void)closeTabsWithoutHistory:(BOOL)withoutHistory;
- (void)goBack;
- (void)goForward;
- (void)reloadOrStop;
- (void)goHome;
- (void)navigateToText:(NSString *)text;
- (void)toggleBookmark;
- (BOOL)isBookmarked;
- (void)toggleDesktopSite;
- (BOOL)isDesktopSite;
- (void)toggleAdBlockForSite;
- (BOOL)isAdBlockOn;
- (void)applyAdBlockSettings;
- (void)enterAddressEditing;
- (void)showFindBar;
- (void)shareFromView:(UIView *)anchor;
- (void)showTabSwitcher;
- (void)hideTabSwitcher;
- (void)showHistory;
- (void)showBookmarks;
- (void)showSettings;
- (BOOL)beginSignIn:(YKSignIn *)request;
- (void)checkForUpdates;
- (void)showRecentTabs;
- (void)showClearBrowsingData;
- (void)showAbout;
- (void)showLog;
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
