#include "yoko_ios/shell/yk_theme.h"

NSString *const YKThemeDidChangeNotification = @"YKThemeDidChangeNotification";

@implementation YKTheme {
    YKThemeStyle _style;
    BOOL _dark;
    UIColor *_background;
    UIColor *_surface;
    UIColor *_surfaceHigh;
    UIColor *_text;
    UIColor *_secondaryText;
    UIColor *_accent;
    UIColor *_accentText;
    UIColor *_divider;
    UIColor *_danger;
    UIColor *_scrim;
}

static UIColor *YKColor(unsigned value) {
    return [UIColor colorWithRed:((value >> 16) & 0xff) / 255.0
                           green:((value >> 8) & 0xff) / 255.0
                            blue:(value & 0xff) / 255.0
                           alpha:1.0];
}

+ (YKTheme *)themeWithoutHistory:(BOOL)quiet {
    YKTheme *theme = [[[YKTheme alloc] init] autorelease];
    if (!theme)
        return nil;
    YKThemeStyle style = quiet ? YKThemeDark : [YKStore shared].theme;
    theme->_style = style;
    theme->_dark = style != YKThemeLight;
    if (style == YKThemeLight) {
        theme->_background = [YKColor(0xf8fafd) retain];
        theme->_surface = [YKColor(0xffffff) retain];
        theme->_surfaceHigh = [YKColor(0xe9eef6) retain];
        theme->_text = [YKColor(0x1f1f1f) retain];
        theme->_secondaryText = [YKColor(0x444746) retain];
        theme->_accent = [YKColor(0x0b57d0) retain];
        theme->_accentText = [YKColor(0xffffff) retain];
        theme->_divider = [YKColor(0xd3d7de) retain];
        theme->_danger = [YKColor(0xb3261e) retain];
        theme->_scrim = [[UIColor colorWithWhite:0.0 alpha:0.32] retain];
    } else {
        theme->_background = [YKColor(style == YKThemeBlack ? 0x000000 : 0x1f1f21) retain];
        theme->_surface = [YKColor(style == YKThemeBlack ? 0x0c0c0e : 0x292a2d) retain];
        theme->_surfaceHigh = [YKColor(style == YKThemeBlack ? 0x1a1a1e : 0x444548) retain];
        theme->_text = [YKColor(0xe3e3e3) retain];
        theme->_secondaryText = [YKColor(0xc4c7c5) retain];
        theme->_accent = [YKColor(0xa8c7fa) retain];
        theme->_accentText = [YKColor(0x062e6f) retain];
        theme->_divider = [YKColor(0x55575b) retain];
        theme->_danger = [YKColor(0xf2b8b5) retain];
        theme->_scrim = [[UIColor colorWithWhite:0.0 alpha:0.56] retain];
    }
    return theme;
}

- (void)dealloc {
    [_background release];
    [_surface release];
    [_surfaceHigh release];
    [_text release];
    [_secondaryText release];
    [_accent release];
    [_accentText release];
    [_divider release];
    [_danger release];
    [_scrim release];
    [super dealloc];
}

- (YKThemeStyle)style { return _style; }
- (BOOL)isDark { return _dark; }
- (UIColor *)background { return _background; }
- (UIColor *)surface { return _surface; }
- (UIColor *)surfaceHigh { return _surfaceHigh; }
- (UIColor *)text { return _text; }
- (UIColor *)secondaryText { return _secondaryText; }
- (UIColor *)accent { return _accent; }
- (UIColor *)accentText { return _accentText; }
- (UIColor *)divider { return _divider; }
- (UIColor *)danger { return _danger; }
- (UIColor *)scrim { return _scrim; }

- (UIFont *)titleFont { return [UIFont boldSystemFontOfSize:28]; }
- (UIFont *)bodyFont { return [UIFont systemFontOfSize:16]; }
- (UIFont *)smallFont { return [UIFont systemFontOfSize:12]; }
- (UIFont *)monoFont { return [UIFont fontWithName:@"JetBrainsMono-Regular" size:12] ?: [UIFont systemFontOfSize:12]; }

@end
