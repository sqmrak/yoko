#ifndef YOKO_IOS_SHELL_YK_DOWNLOADS_H
#define YOKO_IOS_SHELL_YK_DOWNLOADS_H

#import <UIKit/UIKit.h>

@class YKBrowserController;
namespace content { class BrowserContext; }

@interface YKDownloads : NSObject
- (instancetype)initWithBrowser:(YKBrowserController *)browser context:(content::BrowserContext *)context;
- (void)layoutInView:(UIView *)view top:(CGFloat)top color:(UIColor *)color;
- (UIViewController *)controller;
@end

#endif
