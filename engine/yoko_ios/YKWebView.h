#import <UIKit/UIKit.h>

@class YKWebView;
@protocol YKWebViewDelegate
- (void)yokoView:(YKWebView *)view finishedURL:(NSURL *)url title:(NSString *)title;
- (void)yokoViewFailed:(YKWebView *)view;
- (void)yokoView:(YKWebView *)view receivedMessage:(NSString *)message fromURL:(NSURL *)url;
@end

__attribute__((visibility("default")))
@interface YKWebView : UIView

+ (BOOL)startEngine;
+ (BOOL)startEngineWithBundle:(NSBundle *)bundle;
@property(nonatomic, assign) id<YKWebViewDelegate> delegate;
- (BOOL)addDocumentScript:(NSString *)script;
- (BOOL)evaluateScript:(NSString *)script;
- (BOOL)loadHTML:(NSData *)html baseURL:(NSURL *)url;
- (BOOL)loadURL:(NSURL *)url;
- (BOOL)canGoBack;
- (BOOL)canGoForward;
- (void)goBack;
- (void)goForward;
- (void)reload;
- (void)stopLoading;

@end
