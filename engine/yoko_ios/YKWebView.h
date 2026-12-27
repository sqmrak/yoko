#import <UIKit/UIKit.h>

__attribute__((visibility("default")))
@interface YKWebView : UIView

+ (BOOL)startEngine;
- (BOOL)loadURL:(NSURL *)url;
- (BOOL)canGoBack;
- (BOOL)canGoForward;
- (void)goBack;
- (void)goForward;
- (void)reload;
- (void)stopLoading;

@end
