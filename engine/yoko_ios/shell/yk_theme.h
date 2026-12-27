#ifndef YOKO_IOS_SHELL_YK_THEME_H
#define YOKO_IOS_SHELL_YK_THEME_H

#import <UIKit/UIKit.h>
#import "yoko_ios/shell/yk_store.h"

extern NSString *const YKThemeDidChangeNotification;

@interface YKTheme : NSObject

+ (YKTheme *)themeWithoutHistory:(BOOL)quiet;

@property(nonatomic, readonly, getter=isClassic) BOOL classic;
@property(nonatomic, readonly) YKThemeStyle style;
@property(nonatomic, readonly, getter=isDark) BOOL dark;
@property(nonatomic, readonly) UIColor *background;
@property(nonatomic, readonly) UIColor *surface;
@property(nonatomic, readonly) UIColor *surfaceHigh;
@property(nonatomic, readonly) UIColor *text;
@property(nonatomic, readonly) UIColor *secondaryText;
@property(nonatomic, readonly) UIColor *accent;
@property(nonatomic, readonly) UIColor *accentText;
@property(nonatomic, readonly) UIColor *divider;
@property(nonatomic, readonly) UIColor *danger;
@property(nonatomic, readonly) UIColor *scrim;

- (UIImage *)icon:(NSString *)name color:(UIColor *)color;
- (UIImage *)barImage;
- (UIImage *)roundKey;
- (UIImage *)addSiteKey;
- (UIColor *)pageBackground;
- (void)styleSearchField:(UITextField *)field radius:(CGFloat)radius;
- (void)styleSearchButton:(UIButton *)button radius:(CGFloat)radius;
- (void)styleField:(UITextField *)field radius:(CGFloat)radius;
- (void)styleKey:(UIButton *)button radius:(CGFloat)radius;

- (UIFont *)titleFont;
- (UIFont *)bodyFont;
- (UIFont *)smallFont;
- (UIFont *)monoFont;

@end

#endif
