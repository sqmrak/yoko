#import <Foundation/Foundation.h>
#import "methods.h"

@interface YKSubscriptMethods : NSObject
@end

@implementation YKSubscriptMethods

- (id)objectAtIndexedSubscript:(NSUInteger)index {
    return [(id)self objectAtIndex:index];
}

- (void)setObject:(id)object atIndexedSubscript:(NSUInteger)index {
    NSMutableArray *items = (id)self;
    if (index == items.count) {
        [items addObject:object];
        return;
    }
    [items replaceObjectAtIndex:index withObject:object];
}

- (id)objectForKeyedSubscript:(id)key {
    return [(NSDictionary *)(id)self objectForKey:key];
}

- (void)setObject:(id)object forKeyedSubscript:(id<NSCopying>)key {
    NSMutableDictionary *entries = (id)self;
    if (object)
        [entries setObject:object forKey:key];
    else
        [entries removeObjectForKey:key];
}

+ (void)load {
    /* iOS 5 has the collection classes but lacks the subscript selectors */
    SEL read = @selector(objectAtIndexedSubscript:);
    yk_supply_method([NSArray class], self, read);
    yk_supply_method([NSOrderedSet class], self, read);
    yk_supply_method([NSMutableArray class], self, @selector(setObject:atIndexedSubscript:));
    yk_supply_method([NSDictionary class], self, @selector(objectForKeyedSubscript:));
    yk_supply_method([NSMutableDictionary class], self, @selector(setObject:forKeyedSubscript:));
}

@end
