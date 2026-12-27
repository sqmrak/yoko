#import "yoko_ios/shell/yk_strings.h"
#include "yoko_ios/shell/yk_browser_parts.h"

#import "yoko_ios/shell/yk_browser.h"
#import "yoko_ios/shell/yk_icons.h"
#import "yoko_ios/shell/yk_store.h"
#import "yoko_ios/shell/yk_theme.h"
#import "yoko_ios/shell/yk_ui_internal.h"

typedef enum {
    YKPagesHistory = 0,
    YKPagesBookmarks = 1,
    YKPagesRecent = 2
} YKPagesMode;

@interface YKPagesController : YKTableController <UITableViewDataSource>
@property(nonatomic, assign) YKPagesMode mode;
@end

@implementation YKPagesController {
    NSArray *_pages;
}

- (instancetype)initWithBrowser:(YKBrowserController *)browser
                           mode:(YKPagesMode)mode {
    self = [super initWithBrowser:browser style:UITableViewStylePlain];
    if (!self)
        return nil;
    _mode = mode;
    switch (mode) {
    case YKPagesHistory:
        self.title = YKText(@"History");
        break;
    case YKPagesBookmarks:
        self.title = YKText(@"Bookmarks");
        break;
    case YKPagesRecent:
        self.title = YKText(@"Recent tabs");
        break;
    }
    return self;
}

- (void)dealloc {
    [_pages release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.actionButton.hidden = _mode == YKPagesBookmarks;
    [self.actionButton setTitle:YKText(@"Clear") forState:UIControlStateNormal];
    [self.actionButton addTarget:self action:@selector(clearTapped) forControlEvents:UIControlEventTouchUpInside];
    [self reloadPages];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadPages];
}

- (void)reloadPages {
    YKStore *store = [YKStore shared];
    NSArray *pages = nil;
    switch (_mode) {
    case YKPagesHistory:
        pages = [store historyWithLimit:1000];
        break;
    case YKPagesBookmarks:
        pages = [store bookmarks];
        break;
    case YKPagesRecent:
        pages = [store closedTabs];
        break;
    }
    [_pages release];
    _pages = [pages retain];
    NSString *empty = nil;
    if ([_pages count] == 0) {
        empty = _mode == YKPagesHistory ? YKText(@"No history")
            : (_mode == YKPagesBookmarks ? YKText(@"No bookmarks")
                                         : YKText(@"No recent tabs"));
    }
    [self setEmptyText:empty];
    [self.tableView reloadData];
}

- (YKPage *)pageAt:(NSIndexPath *)path {
    if ([path row] >= 0 && [path row] < (NSInteger)[_pages count])
        return [_pages objectAtIndex:(NSUInteger)[path row]];
    return nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView;
    (void)section;
    return (NSInteger)[_pages count];
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *const identifier = @"YKPage";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) {
        cell = [[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                      reuseIdentifier:identifier] autorelease];
    }
    YKPage *page = [self pageAt:indexPath];
    cell.textLabel.text = [page displayTitle];
    cell.textLabel.textColor = [self theme].text;
    cell.detailTextLabel.text = page.url;
    cell.detailTextLabel.textColor = [self theme].secondaryText;
    cell.backgroundColor = [self theme].surface;
    NSString *glyph = _mode == YKPagesBookmarks ? @"star"
        : (_mode == YKPagesRecent ? @"tabs" : @"history");
    cell.imageView.image = YKIcon(glyph, [self theme].secondaryText);
    cell.accessoryType = UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView
    didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    YKPage *page = [self pageAt:indexPath];
    if (!page)
        return;
    NSString *url = [[page.url copy] autorelease];
    YKBrowserController *browser = self.browser;
    BOOL recent = _mode == YKPagesRecent;
    [self dismissViewControllerAnimated:YES completion:^{
        if (recent)
            [browser openRecentTab:url];
        else
            [browser navigateToText:url];
    }];
}

- (void)tableView:(UITableView *)tableView
    commitEditingStyle:(UITableViewCellEditingStyle)style
     forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (style != UITableViewCellEditingStyleDelete)
        return;
    YKPage *page = [self pageAt:indexPath];
    if (!page)
        return;
    YKStore *store = [YKStore shared];
    switch (_mode) {
    case YKPagesHistory:
        [store removeHistoryURL:page.url];
        break;
    case YKPagesBookmarks:
        [store removeBookmark:page.url];
        break;
    case YKPagesRecent:
        [store removeClosedTab:page.url];
        break;
    }
    [self reloadPages];
}

- (void)clearTapped {
    NSString *title = _mode == YKPagesHistory
        ? YKText(@"Clear history?")
        : YKText(@"Clear recent tabs?");
    [YKPopup showIn:self.navigationController.view theme:self.theme title:title
            message:nil actions:@[ YKText(@"Clear") ] selected:-1 destructive:YES
         completion:^(NSInteger index) {
        if (index == 0)
            [self clearPages];
    }];
}

- (void)clearPages {
    YKStore *store = [YKStore shared];
    if (_mode == YKPagesHistory)
        [store clearHistory];
    else
        [store clearClosedTabs];
    [self reloadPages];
}

@end

UIViewController *YKHistoryList(YKBrowserController *browser) {
    return [[[YKPagesController alloc] initWithBrowser:browser
                                                  mode:YKPagesHistory] autorelease];
}

UIViewController *YKBookmarksList(YKBrowserController *browser) {
    return [[[YKPagesController alloc] initWithBrowser:browser
                                                  mode:YKPagesBookmarks] autorelease];
}

UIViewController *YKRecentTabsList(YKBrowserController *browser) {
    return [[[YKPagesController alloc] initWithBrowser:browser
                                                  mode:YKPagesRecent] autorelease];
}

@interface YKClearDataController : YKTableController <UITableViewDataSource>
@end

@implementation YKClearDataController {
    BOOL _history;
    BOOL _siteData;
    BOOL _cache;
}

- (instancetype)initWithBrowser:(YKBrowserController *)browser {
    self = [super initWithBrowser:browser style:UITableViewStylePlain];
    if (!self)
        return nil;
    self.title = YKText(@"Clear browsing data");
    _history = YES;
    _siteData = YES;
    _cache = YES;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.rowHeight = 64;
    self.actionButton.hidden = NO;
    [self.actionButton setTitle:YKText(@"Clear") forState:UIControlStateNormal];
    [self.actionButton addTarget:self action:@selector(clearTapped) forControlEvents:UIControlEventTouchUpInside];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView;
    (void)section;
    return 3;
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *const identifier = @"YKClear";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) {
        cell = [[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                      reuseIdentifier:identifier] autorelease];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    NSInteger row = [indexPath row];
    cell.textLabel.numberOfLines = 2;
    cell.textLabel.font = self.theme.bodyFont;
    cell.textLabel.text = row == 0 ? YKText(@"Browsing history")
        : (row == 1 ? YKText(@"Cookies and site data")
                    : YKText(@"Cached images and files"));
    cell.textLabel.textColor = [self theme].text;
    cell.backgroundColor = [self theme].surface;
    YKToggle *toggle = [[YKToggle alloc] initWithTheme:[self theme]];
    toggle.accessibilityLabel = cell.textLabel.text;
    toggle.on = row == 0 ? _history : (row == 1 ? _siteData : _cache);
    toggle.tag = row;
    [toggle addTarget:self
               action:@selector(switchChanged:)
     forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = toggle;
    [toggle release];
    return cell;
}

- (void)switchChanged:(YKToggle *)toggle {
    switch (toggle.tag) {
    case 0: _history = toggle.on; break;
    case 1: _siteData = toggle.on; break;
    case 2: _cache = toggle.on; break;
    }
    self.actionButton.enabled = _history || _siteData || _cache;
}

- (void)clearTapped {
    YKBrowserController *browser = self.browser;
    [self dismissViewControllerAnimated:YES completion:^{
        [browser clearBrowsingDataHistory:_history siteData:_siteData cache:_cache];
    }];
}

@end

UIViewController *YKClearBrowsingData(YKBrowserController *browser) {
    return [[[YKClearDataController alloc] initWithBrowser:browser] autorelease];
}

static NSString *const YKAboutTesters =
    @"@menstry, @kfrom7, @Lineysom, @inraxx, @LimeDev, @shizotoaster, "
    @"@xaxaxaxaxxaxaxaxaxaxaxaxaxaxa, @fly1ngangel, @CookieValerka, @Siqvw, "
    @"@rakamaqfo, @s3dativee, @appIebionic, @merwleem, @libertea, @not_a_modder";

@interface YKAboutController : YKScreenController
@end

@implementation YKAboutController {
    UIButton *_source;
    UIButton *_channel;
    UIScrollView *_scroll;
    UIView *_card;
    UIImageView *_sticker;
    UILabel *_name;
    UILabel *_version;
    UILabel *_details;
    UIView *_engine;
    UIView *_testers;
}

- (instancetype)initWithBrowser:(YKBrowserController *)browser {
    self = [super initWithNibName:nil bundle:nil];
    if (!self)
        return nil;
    self.browser = browser;
    self.settingsMotion = YES;
    self.title = YKText(@"About Yoko");
    return self;
}

- (void)dealloc {
    [_scroll release];
    [_card release];
    [_sticker release];
    [_name release];
    [_version release];
    [_details release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _scroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
    [self.content addSubview:_scroll];
    _card = [[UIView alloc] initWithFrame:CGRectZero];
    _card.layer.cornerRadius = 20;
    _card.layer.borderWidth = 1 / [UIScreen mainScreen].scale;
    [_scroll addSubview:_card];

    _sticker = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"about-sticker"]];
    _sticker.contentMode = UIViewContentModeScaleAspectFit;
    [_card addSubview:_sticker];

    _name = [[UILabel alloc] initWithFrame:CGRectZero];
    _name.font = [UIFont boldSystemFontOfSize:32];
    _name.text = @"Yoko";
    _version = [[UILabel alloc] initWithFrame:CGRectZero];
    _version.font = [UIFont boldSystemFontOfSize:13];
    _version.layer.cornerRadius = 14;
    _version.clipsToBounds = YES;
    NSString *version = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    _version.text = [@"v" stringByAppendingString:version ?: @"?"];
    _details = [[UILabel alloc] initWithFrame:CGRectZero];
    _details.font = [UIFont systemFontOfSize:15];
    _details.numberOfLines = 0;
    _details.text = YKText(@"A Chromium browser for iOS 5 and later.");
    for (UILabel *label in @[_name, _version, _details]) {
        label.backgroundColor = [UIColor clearColor];
        label.textAlignment = NSTextAlignmentCenter;
        [_card addSubview:label];
    }
    _source = [UIButton buttonWithType:UIButtonTypeCustom];
    _channel = [UIButton buttonWithType:UIButtonTypeCustom];
    _engine = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    _testers = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    [self addRow:_source title:@"GitHub" value:@"sqmrak/yoko" image:YKLogo(@"github")];
    [self addRow:_channel title:YKText(@"Telegram channel") value:@"@sqmrakdev" image:YKLogo(@"telegram")];
    [self addRow:_engine title:@"Chromium" value:@CONTENT_SHELL_VERSION image:YKIcon(@"code", self.theme.accent)];
    [self addRow:_testers title:YKText(@"Official testers") value:YKAboutTesters image:YKIcon(@"groups", self.theme.accent)];
    for (UIButton *link in @[_source, _channel]) {
        link.accessibilityTraits = UIAccessibilityTraitLink;
        [link addTarget:self action:@selector(openLink:) forControlEvents:UIControlEventTouchUpInside];
    }
}

- (void)addRow:(UIView *)row title:(NSString *)title value:(NSString *)value image:(UIImage *)image {
    row.layer.cornerRadius = 16;
    row.isAccessibilityElement = YES;
    row.accessibilityLabel = title;
    row.accessibilityValue = value;
    UIImageView *icon = [[[UIImageView alloc] initWithImage:image] autorelease];
    icon.tag = 1;
    icon.contentMode = UIViewContentModeScaleAspectFit;
    [row addSubview:icon];
    for (NSInteger i = 0; i < 2; ++i) {
        UILabel *label = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
        label.tag = i + 2;
        label.backgroundColor = [UIColor clearColor];
        label.font = i ? [UIFont systemFontOfSize:14] : [UIFont boldSystemFontOfSize:16];
        label.numberOfLines = 0;
        label.lineBreakMode = NSLineBreakByWordWrapping;
        label.text = i ? value : title;
        [row addSubview:label];
    }
    [_scroll addSubview:row];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    YKEnter(_sticker, 16);
}

- (void)openLink:(UIButton *)link {
    NSString *url = link == _source ? @"https://github.com/sqmrak/yoko" : @"https://t.me/sqmrakdev";
    [self closeSettings:^{
        [self.browser openInNewTabAndSelect:url];
    }];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    _scroll.frame = self.content.bounds;
    CGFloat width = _scroll.bounds.size.width;
    CGFloat cardWidth = MIN(520, MAX(0, width - 32));
    CGFloat inner = MAX(0, cardWidth - 32);
    CGFloat pill = MIN(inner, ceil([_version sizeThatFits:CGSizeMake(inner, 28)].width) + 28);
    CGFloat height = ceil([_details sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
    _card.frame = CGRectMake(floor((width - cardWidth) / 2), 20, cardWidth, 302 + height);
    _sticker.frame = CGRectMake(floor((cardWidth - 144) / 2), 28, 144, 144);
    _name.frame = CGRectMake(16, 184, inner, 42);
    _version.frame = CGRectMake(floor((cardWidth - pill) / 2), 230, pill, 28);
    _details.frame = CGRectMake(16, 274, inner, height);
    CGFloat y = CGRectGetMaxY(_card.frame) + 12;
    CGFloat textWidth = MAX(1, cardWidth - 72);
    for (UIView *row in @[_source, _channel, _engine, _testers]) {
        [row viewWithTag:1].frame = CGRectMake(16, 19, 24, 24);
        CGFloat top = 12;
        for (NSInteger tag = 2; tag <= 3; ++tag) {
            UILabel *label = (UILabel *)[row viewWithTag:tag];
            CGFloat lines = ceil([label sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)].height);
            label.frame = CGRectMake(56, top, textWidth, lines);
            top += lines + 4;
        }
        row.frame = CGRectMake(_card.frame.origin.x, y, cardWidth, top + 8);
        y = CGRectGetMaxY(row.frame) + 6;
    }
    _scroll.contentSize = CGSizeMake(width, y + 16);
}

- (void)applyTheme {
    [super applyTheme];
    YKTheme *theme = self.theme;
    for (UIView *row in @[_source, _channel, _engine, _testers]) {
        row.backgroundColor = theme.surface;
        row.layer.cornerRadius = theme.isClassic ? 8 : 16;
        ((UILabel *)[row viewWithTag:2]).textColor = [row isKindOfClass:[UIButton class]] ? theme.accent : theme.text;
        ((UILabel *)[row viewWithTag:3]).textColor = theme.secondaryText;
    }
    _card.layer.cornerRadius = theme.isClassic ? 9 : 20;
    _card.backgroundColor = theme.surface;
    _card.layer.borderColor = theme.divider.CGColor;
    _name.textColor = theme.text;
    _version.layer.cornerRadius = theme.isClassic ? 5 : 14;
    _version.textColor = theme.accent;
    _version.backgroundColor = theme.surfaceHigh;
    _details.textColor = theme.secondaryText;
}

@end

UIViewController *YKAbout(YKBrowserController *browser) {
    return [[[YKAboutController alloc] initWithBrowser:browser] autorelease];
}

static NSInteger LogLevel(NSString *line) {
    if ([line rangeOfString:@"ERROR:"].length || [line rangeOfString:@"FATAL:"].length)
        return 3;
    return [line rangeOfString:@"WARNING:"].length ? 2 : 1;
}

@interface YKLogController : YKScreenController <UITableViewDelegate, UITableViewDataSource>
@end

@implementation YKLogController {
    UIView *_card;
    UIImageView *_badge;
    UILabel *_summary;
    UIButton *_clear;
    UITableView *_table;
    NSString *_snapshot;
    NSArray *_lines;
    NSTimer *_timer;
    NSInteger _run;
    NSInteger _level;
}

- (instancetype)initWithBrowser:(YKBrowserController *)browser {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        self.browser = browser;
        self.title = YKText(@"Log");
    }
    return self;
}

- (void)dealloc {
    _table.delegate = nil;
    _table.dataSource = nil;
    [_snapshot release];
    [_lines release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.actionButton.hidden = NO;
    [self.actionButton addTarget:self action:@selector(copyTapped) forControlEvents:UIControlEventTouchUpInside];
    _card = [[[UIView alloc] init] autorelease];
    _card.layer.cornerRadius = 20;
    _card.clipsToBounds = YES;
    [self.content addSubview:_card];
    _badge = [[[UIImageView alloc] init] autorelease];
    _badge.layer.cornerRadius = 22;
    _badge.clipsToBounds = YES;
    _badge.contentMode = UIViewContentModeCenter;
    [_card addSubview:_badge];
    _summary = [[[UILabel alloc] init] autorelease];
    _summary.backgroundColor = [UIColor clearColor];
    _summary.numberOfLines = 2;
    [_card addSubview:_summary];
    _clear = [UIButton buttonWithType:UIButtonTypeCustom];
    _clear.accessibilityLabel = YKText(@"Clear");
    [_clear addTarget:self action:@selector(clearTapped) forControlEvents:UIControlEventTouchUpInside];
    [_card addSubview:_clear];
    NSArray *titles = @[YKText(@"Current"), @"−1", @"−2", @"−3",
                        YKText(@"All"), YKText(@"Info"), YKText(@"Warnings"), YKText(@"Errors")];
    for (NSInteger i = 0; i < 8; ++i) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.tag = 10 + i;
        button.layer.cornerRadius = 16;
        button.titleLabel.font = [UIFont boldSystemFontOfSize:12];
        button.titleLabel.adjustsFontSizeToFitWidth = YES;
        button.contentEdgeInsets = UIEdgeInsetsMake(0, 4, 0, 4);
        [button setTitle:[titles objectAtIndex:i] forState:UIControlStateNormal];
        [button addTarget:self action:@selector(selectFilter:) forControlEvents:UIControlEventTouchUpInside];
        [_card addSubview:button];
    }
    _table = [[[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain] autorelease];
    _table.separatorStyle = UITableViewCellSeparatorStyleNone;
    _table.delegate = self;
    _table.dataSource = self;
    _table.rowHeight = 56;
    [_card addSubview:_table];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGSize size = self.content.bounds.size;
    CGFloat width = MIN(820, MAX(0, size.width - 24));
    _card.frame = CGRectMake(floor((size.width - width) / 2), 4, width, MAX(0, size.height - 16));
    _badge.frame = CGRectMake(10, 10, 44, 44);
    _summary.frame = CGRectMake(64, 6, MAX(0, width - 122), 52);
    _clear.frame = CGRectMake(width - 54, 10, 44, 44);
    CGFloat step = (width - 16) / 4;
    for (NSInteger i = 0; i < 8; ++i)
        [_card viewWithTag:10 + i].frame = CGRectMake(10 + i % 4 * step, 64 + i / 4 * 38, step - 4, 32);
    _table.frame = CGRectMake(0, 142, width, MAX(0, _card.bounds.size.height - 142));
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (_lines.count)
        [_table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:_lines.count - 1 inSection:0]
                     atScrollPosition:UITableViewScrollPositionBottom animated:NO];
    _timer = [NSTimer scheduledTimerWithTimeInterval:2 target:self selector:@selector(refresh:)
                                           userInfo:nil repeats:YES];
}

- (void)viewWillDisappear:(BOOL)animated {
    [_timer invalidate];
    _timer = nil;
    [super viewWillDisappear:animated];
}

- (void)applyTheme {
    [super applyTheme];
    YKTheme *theme = self.theme;
    _card.layer.cornerRadius = theme.isClassic ? 9 : 20;
    _card.backgroundColor = theme.surface;
    _table.backgroundColor = theme.surface;
    _summary.textColor = theme.text;
    _summary.font = theme.monoFont;
    _badge.backgroundColor = theme.surfaceHigh;
    _badge.image = YKIcon(@"terminal", theme.accent);
    [_clear setImage:YKIcon(@"delete", theme.danger) forState:UIControlStateNormal];
    for (NSInteger i = 0; i < 8; ++i) {
        UIButton *button = (UIButton *)[_card viewWithTag:10 + i];
        BOOL active = i == _run || i == 4 + _level;
        button.selected = active;
        button.layer.cornerRadius = theme.isClassic ? 5 : 16;
        button.backgroundColor = active ? theme.accent : theme.surfaceHigh;
        [button setTitleColor:active ? theme.accentText : theme.text forState:UIControlStateNormal];
    }
    [self refresh:nil];
}

- (void)selectFilter:(UIButton *)button {
    if (button.tag < 14)
        _run = button.tag - 10;
    else
        _level = button.tag - 14;
    [self applyTheme];
}

- (void)refresh:(NSTimer *)timer {
    if (timer && _run)
        return;
    NSString *text = [[YKStore shared] logForRun:_run];
    if (timer && [text isEqualToString:_snapshot])
        return;
    BOOL follow = !timer || CGRectGetMaxY(_table.bounds) >= _table.contentSize.height - 20;
    [_snapshot release];
    _snapshot = [text copy];
    NSMutableArray *lines = [NSMutableArray array];
    NSArray *source = [text componentsSeparatedByString:@"\n"];
    NSInteger count = 0;
    for (NSInteger i = (NSInteger)source.count - 1; i >= 0 && count < 600; --i) {
        NSString *line = [source objectAtIndex:i];
        if (!line.length)
            continue;
        ++count;
        if (!_level || _level == LogLevel(line))
            [lines addObject:line];
    }
    [_lines release];
    _lines = [[[lines reverseObjectEnumerator] allObjects] retain];
    _summary.text = text ? [NSString stringWithFormat:@"yoko ~ log\n%lu / %ld",
                            (unsigned long)_lines.count, (long)count] : YKText(@"Cannot read log");
    self.actionButton.enabled = _lines.count > 0;
    [self.actionButton setTitle:YKText(@"Copy") forState:UIControlStateNormal];
    _clear.enabled = text.length > 0;
    [_table reloadData];
    if (follow && _lines.count && _table.bounds.size.height > 0)
        [_table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:_lines.count - 1 inSection:0]
                     atScrollPosition:UITableViewScrollPositionBottom animated:NO];
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return _lines.count;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [table dequeueReusableCellWithIdentifier:@"log"];
    if (!cell)
        cell = [[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"log"] autorelease];
    NSString *line = [_lines objectAtIndex:path.row];
    NSInteger level = LogLevel(line);
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.backgroundColor = self.theme.surface;
    cell.textLabel.backgroundColor = [UIColor clearColor];
    cell.textLabel.font = self.theme.monoFont;
    cell.textLabel.numberOfLines = 3;
    cell.textLabel.text = line;
    cell.textLabel.textColor = level == 3 ? self.theme.danger :
        (level == 2 ? self.theme.accent : self.theme.text);
    return cell;
}

- (void)copyTapped {
    [UIPasteboard generalPasteboard].string = [_lines componentsJoinedByString:@"\n"];
    [self.actionButton setTitle:YKText(@"Copied") forState:UIControlStateNormal];
}

- (void)clearTapped {
    [YKPopup showIn:self.view theme:self.theme title:YKText(@"Clear log?") message:nil
            actions:@[YKText(@"Clear")] selected:-1 destructive:YES completion:^(NSInteger choice) {
        if (choice != 0)
            return;
        if ([[YKStore shared] clearLogForRun:_run])
            [self refresh:nil];
        else
            [YKPopup showIn:self.view theme:self.theme title:YKText(@"Cannot clear log") message:nil
                    actions:@[] selected:-1 destructive:NO completion:nil];
    }];
}

@end

UIViewController *YKLog(YKBrowserController *browser) {
    return [[[YKLogController alloc] initWithBrowser:browser] autorelease];
}

@interface YKCertificatesController : YKTableController <UITableViewDataSource>
@end

@implementation YKCertificatesController {
    NSArray *_hosts;
}

- (instancetype)initWithBrowser:(YKBrowserController *)browser {
    self = [super initWithBrowser:browser style:UITableViewStylePlain];
    if (!self)
        return nil;
    self.title = YKText(@"Certificate exceptions");
    return self;
}

- (void)dealloc {
    [_hosts release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self setEmptyText:YKText(@"No certificate exceptions")];
    [self reloadHosts];
}

- (void)reloadHosts {
    NSArray *hosts = [[YKStore shared] certificateHosts];
    [_hosts release];
    _hosts = [hosts retain];
    [self setEmptyText:[hosts count] ? @""
        : YKText(@"No certificate exceptions")];
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView;
    (void)section;
    return (NSInteger)[_hosts count];
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *const identifier = @"YKCertificate";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) {
        cell = [[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                      reuseIdentifier:identifier] autorelease];
    }
    cell.textLabel.text = [_hosts objectAtIndex:(NSUInteger)[indexPath row]];
    cell.textLabel.textColor = [self theme].text;
    cell.backgroundColor = [self theme].surface;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView
    commitEditingStyle:(UITableViewCellEditingStyle)style
     forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (style != UITableViewCellEditingStyleDelete)
        return;
    NSString *host = [_hosts objectAtIndex:(NSUInteger)[indexPath row]];
    [[YKStore shared] removeCertificateForHost:host];
    [self reloadHosts];
}

@end

UIViewController *YKCertificates(YKBrowserController *browser) {
    return [[[YKCertificatesController alloc] initWithBrowser:browser] autorelease];
}
