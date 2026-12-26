#ifndef YOKO_IOS_SHELL_YK_STRINGS_H
#define YOKO_IOS_SHELL_YK_STRINGS_H

#include <string>

#ifdef __OBJC__
#import <Foundation/Foundation.h>
NSString *YKText(NSString *key);
NSArray *YKLanguageNames(void);
NSInteger YKLanguageIndex(void);
void YKSetLanguage(NSInteger index);
#endif

namespace yoko {

/* pages use the system languages independently of the interface */
std::string PreferredLanguage();
std::string AcceptLanguages();
std::string Localized(const char* key);

}  // namespace yoko

#endif
