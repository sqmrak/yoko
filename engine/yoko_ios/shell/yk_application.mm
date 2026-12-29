#include "content/shell/app/ios/shell_application_ios.h"

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

#include <dispatch/dispatch.h>

#include <memory>

#include "base/command_line.h"
#include "base/functional/bind.h"
#include "base/strings/sys_string_conversions.h"
#include "content/public/app/content_main.h"
#include "content/public/app/content_main_runner.h"
#include "content/public/browser/browser_task_traits.h"
#include "content/public/browser/browser_thread.h"
#include "content/shell/app/shell_main_delegate.h"
#include "url/gurl.h"
#import "yoko_ios/shell/yk_browser.h"
#import "yoko_ios/shell/yk_app_icon.h"
#import "yoko_ios/shell/yk_sign_in.h"

namespace {

// Chromium threads still use the delegate during UIApplication shutdown
struct EngineProcess {
    int argc;
    const char **argv;
    std::unique_ptr<content::ShellMainDelegate> delegate;
    std::unique_ptr<content::ContentMainRunner> runner;

    void start() {
        delegate = std::make_unique<content::ShellMainDelegate>();
        content::ContentMainParams params(delegate.get());
        params.argc = argc;
        params.argv = argv;
        runner = content::ContentMainRunner::Create();
        content::RunContentProcess(std::move(params), runner.get());
    }
};

EngineProcess *process;

}  // namespace

@interface YKApplicationDelegate : NSObject <UIApplicationDelegate>
@end

@implementation YKApplicationDelegate {
    UIBackgroundTaskIdentifier _backgroundTask;
    YKSignIn *_launchSignIn;
}

- (void)dealloc {
    [_launchSignIn release];
    [super dealloc];
}

- (BOOL)application:(UIApplication *)application
    didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    (void)application;
    (void)launchOptions;
    _backgroundTask = UIBackgroundTaskInvalid;
    YKShowLaunch();
    // let the render server start the entrance before the engine takes the main thread
    [self performSelector:@selector(startBrowser) withObject:nil afterDelay:0.05];
    YKAppIconRestore();
    return YES;
}

- (void)startBrowser {
    process->start();
    if (_launchSignIn) {
        [[YKBrowserController sharedController] beginSignIn:_launchSignIn];
        [_launchSignIn release];
        _launchSignIn = nil;
    }
}

- (BOOL)openYokoURL:(NSURL *)url {
    if ([[url.scheme lowercaseString] isEqualToString:@"yoko-auth"] ||
        [[url.scheme lowercaseString] isEqualToString:@"yoko-auth-v2"]) {
        YKSignIn *request = [YKSignIn request:url];
        if (!request || _launchSignIn)
            return NO;
        if (process->runner)
            return [[YKBrowserController sharedController] beginSignIn:request];
        _launchSignIn = [request retain];
        return YES;
    }
    NSString *text = [url absoluteString];
    NSString *openPrefix = @"yoko://open?url=";
    NSString *commandPrefix = @"yoko://ui?do=";
    if ([text hasPrefix:commandPrefix]) {
        NSString *name = [text substringFromIndex:[commandPrefix length]];
        dispatch_async(dispatch_get_main_queue(), ^{
            [[YKBrowserController sharedController] performCommand:name];
        });
        return YES;
    }
    if (![text hasPrefix:openPrefix])
        return NO;
    NSString *address = [[text substringFromIndex:[openPrefix length]]
        stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding];
    GURL gurl(base::SysNSStringToUTF8(address ? address : @""));
    if (!gurl.is_valid())
        return NO;
    dispatch_async(dispatch_get_main_queue(), ^{
        [[YKBrowserController sharedController] openURL:gurl destination:YKTabDestination::Current];
    });
    return YES;
}

- (BOOL)application:(UIApplication *)application
              openURL:(NSURL *)url
    sourceApplication:(NSString *)sourceApplication
           annotation:(id)annotation {
    (void)application;
    (void)sourceApplication;
    (void)annotation;
    return [self openYokoURL:url];
}

- (BOOL)application:(UIApplication *)application
            openURL:(NSURL *)url
            options:(NSDictionary<UIApplicationOpenURLOptionsKey, id> *)options {
    (void)application;
    (void)options;
    return [self openYokoURL:url];
}

- (void)applicationDidEnterBackground:(UIApplication *)application {
    if (!process->runner)
        return;
    YKBrowserController *browser = [YKBrowserController sharedController];
    [browser didEnterBackground];
    if (_backgroundTask != UIBackgroundTaskInvalid)
        [application endBackgroundTask:_backgroundTask];
    __block UIBackgroundTaskIdentifier task = UIBackgroundTaskInvalid;
    void (^finish)(void) = ^{
        // the previous suspension can expire after the next one has begun
        if (task != UIBackgroundTaskInvalid && _backgroundTask == task) {
            _backgroundTask = UIBackgroundTaskInvalid;
            [application endBackgroundTask:task];
        }
    };
    task = [application beginBackgroundTaskWithExpirationHandler:finish];
    _backgroundTask = task;
    if (task != UIBackgroundTaskInvalid)
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC),
                       dispatch_get_main_queue(), finish);
}

- (void)applicationDidBecomeActive:(UIApplication *)application {
    if (!process->runner)
        return;
    if (_backgroundTask != UIBackgroundTaskInvalid) {
        [application endBackgroundTask:_backgroundTask];
        _backgroundTask = UIBackgroundTaskInvalid;
    }
    [[YKBrowserController sharedController] didBecomeActive];
}

- (void)applicationWillTerminate:(UIApplication *)application {
    if (!process->runner)
        return;
    (void)application;
    [[YKBrowserController sharedController] didEnterBackground];
}

- (void)applicationDidReceiveMemoryWarning:(UIApplication *)application {
    if (!process->runner)
        return;
    (void)application;
    [[YKBrowserController sharedController] discardBackgroundTabs];
}

@end

int RunShellApplication(int argc, const char **argv) {
    @autoreleasepool {
        process = new EngineProcess{argc, argv, nullptr, nullptr};
        return UIApplicationMain(argc, const_cast<char **>(argv), nil,
                                 NSStringFromClass([YKApplicationDelegate class]));
    }
}
