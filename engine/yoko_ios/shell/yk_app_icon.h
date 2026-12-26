#import <UIKit/UIKit.h>

typedef enum {
    YKAppIconUnavailable = 0,
    YKAppIconNative,
    YKAppIconRewrite
} YKAppIconMode;

#ifdef __cplusplus
extern "C" {
#endif

YKAppIconMode YKAppIconCurrentMode(void);
NSArray *YKAlternateIconNames(void);
NSString *YKAlternateIconName(void);
void YKSetAlternateIcon(NSString *name, void (^completion)(NSError *error));
BOOL YKAppIconCanRewrite(void);
void YKRewriteAppIcon(NSString *name, void (^completion)(NSError *error));
void YKAppIconRestore(void);

#ifdef __cplusplus
}
#endif
