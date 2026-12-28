#ifndef YOKO_IOS_SHELL_YK_STORE_H
#define YOKO_IOS_SHELL_YK_STORE_H

#import <Foundation/Foundation.h>

#include "yoko_ios/shell/yk_appearance.h"

/* a page of history, a bookmark or a closed tab */
@interface YKPage : NSObject
@property(nonatomic, copy) NSString *url;
@property(nonatomic, copy) NSString *title;
@property(nonatomic, assign) NSTimeInterval time;
@property(nonatomic, assign) NSInteger visits;
- (NSString *)displayTitle;
@end

@interface YKStore : NSObject

+ (YKStore *)shared;
+ (BOOL)classicAvailable;

/* 0 when the database opened; the store still answers from memory */
@property(nonatomic, readonly, assign) BOOL storageAvailable;

/* settings: all are main-thread values except the site queries */
@property(nonatomic, assign) NSInteger searchEngine;
@property(nonatomic, assign) BOOL desktopByDefault;
@property(nonatomic, assign) BOOL adBlock;
@property(nonatomic, assign, getter=isClassic) BOOL classic;
@property(nonatomic, assign) YKThemeStyle theme;
@property(nonatomic, assign) BOOL hideToolbarOnScroll;
@property(nonatomic, copy) NSString *homePage;
@property(nonatomic, assign) NSInteger pageZoom;
@property(nonatomic, assign) BOOL javascriptEnabled;
@property(nonatomic, assign) BOOL imagesEnabled;
@property(nonatomic, assign) BOOL blockPopups;

+ (NSArray *)searchEngineNames;
+ (NSString *)queryForSearchURL:(NSString *)url;
- (NSString *)searchURLForQuery:(NSString *)query;

- (BOOL)desktopForHost:(NSString *)host;
- (BOOL)setDesktop:(BOOL)desktop forHost:(NSString *)host;
- (BOOL)adBlockForHost:(NSString *)host;
- (BOOL)setAdBlock:(BOOL)block forHost:(NSString *)host;

- (BOOL)certificateTrustedForHost:(NSString *)host;
- (void)allowCertificateOnceForHost:(NSString *)host;
- (BOOL)trustCertificateForHost:(NSString *)host;
- (BOOL)removeCertificateForHost:(NSString *)host;
- (NSArray *)certificateHosts;

/* site keys kept by the store, for the engine: ads and desktop choices */
- (NSArray *)hostsWithValue:(BOOL)value keyAds:(BOOL)ads;

- (BOOL)hasEngineFile:(NSString *)name;
- (BOOL)setEngineFile:(NSString *)name present:(BOOL)present;

- (NSString *)dataDirectory;
- (NSString *)logForRun:(NSUInteger)run;
- (BOOL)clearLogForRun:(NSUInteger)run;

- (BOOL)addVisit:(NSString *)url title:(NSString *)title;
- (BOOL)setTitle:(NSString *)title forURL:(NSString *)url;
- (BOOL)removeHistoryURL:(NSString *)url;
- (BOOL)clearHistory;
- (NSArray *)historyWithLimit:(NSUInteger)limit;
- (NSArray *)mostVisited:(NSUInteger)limit;
- (NSArray *)suggestionsForQuery:(NSString *)query limit:(NSUInteger)limit;

- (BOOL)addBookmark:(NSString *)url title:(NSString *)title;
- (BOOL)removeBookmark:(NSString *)url;
- (BOOL)clearBookmarks;
- (NSArray *)bookmarks;
- (BOOL)isBookmarked:(NSString *)url;

- (BOOL)addClosedTab:(NSString *)url title:(NSString *)title;
- (BOOL)removeClosedTab:(NSString *)url;
- (BOOL)clearClosedTabs;
- (NSArray *)closedTabs;

- (BOOL)saveTabs:(NSArray *)tabs selected:(NSInteger)selected;
- (NSArray *)savedTabsWithSelection:(NSInteger *)selected;

- (BOOL)lastRunEndedAtStart;
- (void)beginRun;
- (void)markRunStable;

@end

#endif
