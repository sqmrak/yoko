#include "yoko_ios/shell/yk_strings.h"

#import <Foundation/Foundation.h>

static NSArray *YKLanguageTags(void) {
    return @[ @"", @"ru", @"en", @"ja", @"zh-Hans" ];
}

NSInteger YKLanguageIndex(void) {
    NSString *tag = [[NSUserDefaults standardUserDefaults] stringForKey:@"YKLanguage"];
    NSUInteger index = tag ? [YKLanguageTags() indexOfObject:tag] : NSNotFound;
    return index == NSNotFound ? 0 : (NSInteger)index;
}

void YKSetLanguage(NSInteger index) {
    NSArray *tags = YKLanguageTags();
    if (index >= 0 && index < (NSInteger)tags.count)
        [[NSUserDefaults standardUserDefaults] setObject:[tags objectAtIndex:index] forKey:@"YKLanguage"];
}

NSString *YKText(NSString *key) {
    NSBundle *bundle = [NSBundle mainBundle];
    NSString *tag = [YKLanguageTags() objectAtIndex:YKLanguageIndex()];
    if (!tag.length) {
        NSArray *languages = [NSBundle preferredLocalizationsFromArray:bundle.localizations
                                                       forPreferences:[NSLocale preferredLanguages]];
        tag = languages.count ? [languages objectAtIndex:0] : @"en";
    }
    NSString *path = [bundle pathForResource:tag ofType:@"lproj"];
    if (path)
        bundle = [NSBundle bundleWithPath:path] ?: bundle;
    return [bundle localizedStringForKey:key value:key table:nil];
}

NSArray *YKLanguageNames(void) {
    return @[ YKText(@"System"), @"Русский", @"English", @"日本語", @"简体中文" ];
}

namespace yoko {

namespace {

NSString* FirstSystemLanguage() {
    NSArray* languages = [NSLocale preferredLanguages];
    return [languages count] ? [languages objectAtIndex:0] : @"en";
}

void AppendLanguage(NSMutableArray* list, NSMutableSet* seen, NSString* tag) {
    if (![tag length] || [seen containsObject:tag])
        return;
    [seen addObject:tag];
    [list addObject:tag];
}

}  // namespace

std::string PreferredLanguage() {
    @autoreleasepool {
        return [FirstSystemLanguage() UTF8String];
    }
}

std::string AcceptLanguages() {
    @autoreleasepool {
        NSMutableArray* list = [NSMutableArray array];
        NSMutableSet* seen = [NSMutableSet set];
        NSArray* languages = [NSLocale preferredLanguages];
        NSUInteger take = MIN((NSUInteger)3, [languages count]);
        for (NSUInteger index = 0; index < take; ++index) {
            NSString* tag = [languages objectAtIndex:index];
            AppendLanguage(list, seen, tag);
            NSRange dash = [tag rangeOfString:@"-"];
            if (dash.location != NSNotFound)
                AppendLanguage(list, seen, [tag substringToIndex:dash.location]);
        }
        AppendLanguage(list, seen, @"en-US");
        AppendLanguage(list, seen, @"en");
        return [[list componentsJoinedByString:@","] UTF8String];
    }
}

std::string Localized(const char* key) {
    if (!key)
        return std::string();
    @autoreleasepool {
        NSString* name = [NSString stringWithUTF8String:key];
        NSString* value = YKText(name);
        return value ? [value UTF8String] : key;
    }
}

}  // namespace yoko
