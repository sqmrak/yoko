#ifndef YOKO_IOS_SHELL_YK_THEME_H
#define YOKO_IOS_SHELL_YK_THEME_H

#import <UIKit/UIKit.h>
#import "yoko_ios/shell/yk_store.h"

extern NSString *const YKThemeDidChangeNotification;

/* the light, dark and black tonal palettes of the interface */
@interface YKTheme : NSObject

+ (YKTheme *)themeWithoutHistory:(BOOL)quiet;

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

- (UIFont *)titleFont;
- (UIFont *)bodyFont;
- (UIFont *)smallFont;
- (UIFont *)monoFont;

@end

#endif
