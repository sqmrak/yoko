#ifndef YOKO_IOS_SHELL_YK_ICONS_H
#define YOKO_IOS_SHELL_YK_ICONS_H

#import <UIKit/UIKit.h>

/* a Material glyph from the bundle, tinted for the current palette */
UIImage *YKIcon(NSString *name, UIColor *color);
UIImage *YKClassicIcon(NSString *name, UIColor *color, BOOL dark);
UIImage *YKProviderLogo(NSString *name, BOOL classic);
UIImage *YKLogo(NSString *name);

#endif
