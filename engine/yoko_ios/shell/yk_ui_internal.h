#ifndef YOKO_IOS_SHELL_YK_UI_INTERNAL_H
#define YOKO_IOS_SHELL_YK_UI_INTERNAL_H

#import <UIKit/UIKit.h>

#import "yoko_ios/shell/yk_theme.h"

@class YKBrowserController;

UIEdgeInsets YKSafeInsets(UIView *view);
@interface YKSearchField : UITextField
@end

@interface YKScreenController : UIViewController
@property(nonatomic, readonly) UIButton *actionButton;
@property(nonatomic, readonly) UIView *content;
@property(nonatomic, assign) YKBrowserController *browser;
- (YKTheme *)theme;
- (void)applyTheme;
@property(nonatomic, assign) BOOL settingsMotion;
- (void)closeSettings:(void (^)(void))completion;
- (void)doneTapped;
@end

@interface YKTableController : YKScreenController <UITableViewDelegate>
@property(nonatomic, readonly) UITableView *tableView;
- (instancetype)initWithBrowser:(YKBrowserController *)browser
                          style:(UITableViewStyle)style;
- (void)setEmptyText:(NSString *)text;
@end

BOOL YKReducedMotion(void);
void YKSettingsTransition(UIView *host, BOOL opening, BOOL nested);
void YKEnter(UIView *view, CGFloat offset);

@interface YKToggle : UIControl
@property(nonatomic, assign) BOOL on;
- (instancetype)initWithTheme:(YKTheme *)theme;
@end

@interface YKPopup : UIControl <UITextFieldDelegate>
- (void)setMonospacedSymbol:(NSString *)symbol;
- (void)updateMessage:(NSString *)message;
- (void)cancel;
+ (void)addSiteIn:(UIView *)host theme:(YKTheme *)theme
             save:(NSString *(^)(NSString *address, NSString *name))save;
+ (instancetype)showIn:(UIView *)host theme:(YKTheme *)theme title:(NSString *)title
       message:(NSString *)message actions:(NSArray *)actions selected:(NSInteger)selected
   destructive:(BOOL)destructive completion:(void (^)(NSInteger))completion;
@end

UINavigationController *YKInNavigation(UIViewController *root, YKTheme *theme);

#endif
