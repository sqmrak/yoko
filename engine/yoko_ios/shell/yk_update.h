#ifndef YOKO_IOS_SHELL_YK_UPDATE_H
#define YOKO_IOS_SHELL_YK_UPDATE_H

#import <UIKit/UIKit.h>

namespace content { class BrowserContext; }

@interface YKUpdate : NSObject
- (void)check:(content::BrowserContext *)context manual:(BOOL)manual;
@end

#endif
