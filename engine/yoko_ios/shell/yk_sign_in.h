#ifndef YOKO_IOS_SHELL_YK_SIGN_IN_H
#define YOKO_IOS_SHELL_YK_SIGN_IN_H

#import <Foundation/Foundation.h>

@class YKTab;
namespace content { class BrowserContext; }
class GURL;

@interface YKSignIn : NSObject
+ (instancetype)request:(NSURL *)link;
@property(nonatomic, readonly) NSString *address;
@property(nonatomic, readonly) NSString *prompt;
- (BOOL)watchIn:(content::BrowserContext *)context changed:(void (^)(void))changed;
- (NSURL *)replyForCommit:(const GURL &)page;
@property(nonatomic, assign) YKTab *tab;
- (NSURL *)replyForNavigation:(const GURL &)url;
- (NSURL *)cancellation;
@end

void YKReturnSignIn(NSURL *url);

#endif
