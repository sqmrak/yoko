#ifndef YOKO_IOS_SHELL_YK_BROWSER_PARTS_H
#define YOKO_IOS_SHELL_YK_BROWSER_PARTS_H

#import <UIKit/UIKit.h>
#import "yoko_ios/shell/yk_theme.h"

@class YKBrowserController, YKTab;

/* the command menu above or below the toolbar */
@class YKTabGrid;
@interface YKMenu : UIView
+ (void)showInView:(UIView *)view
            anchor:(UIView *)anchor
           browser:(YKBrowserController *)browser grid:(YKTabGrid *)grid;
@end

@interface YKSitePanel : UIControl
- (void)dismissIfPageChanged;
+ (void)showInBrowser:(YKBrowserController *)browser host:(NSString *)host visit:(NSString *)visit;
@end

/* the grid of open tabs */
@interface YKTabGrid : UIView
@property(nonatomic, readonly) BOOL withoutHistory;
@property(nonatomic, readonly) YKTheme *theme;
@property(nonatomic, readonly) NSUInteger group;
@property(nonatomic, readonly) BOOL showGroups;
- (void)ungroup;
- (void)closeAllTapped;
- (void)beginGrouping;
- (void)animateFromPage;
- (instancetype)initWithBrowser:(YKBrowserController *)browser;
- (void)reload;
- (void)showWithoutHistory:(BOOL)withoutHistory;
- (void)updatePreviewForTab:(YKTab *)tab;
@end

UIViewController *YKHistoryList(YKBrowserController *browser);
UIViewController *YKBookmarksList(YKBrowserController *browser);
UIViewController *YKRecentTabsList(YKBrowserController *browser);
UIViewController *YKSettings(YKBrowserController *browser);
UIViewController *YKClearBrowsingData(YKBrowserController *browser);
UIViewController *YKAbout(YKBrowserController *browser);
UIViewController *YKLog(YKBrowserController *browser);
UIViewController *YKCertificates(YKBrowserController *browser);

/* wrapped in a navigation controller with the palette's bar and title */
UINavigationController *YKInNavigation(UIViewController *root, YKTheme *theme);

#endif
