#import "yoko_ios/shell/yk_ui_internal.h"
#import "yoko_ios/shell/yk_strings.h"
#include "yoko_ios/shell/yk_browser_parts.h"
#include "yoko_ios/shell/yk_toolbar.h"

#import <QuartzCore/QuartzCore.h>

#import "yoko_ios/shell/yk_browser.h"
#import "yoko_ios/shell/yk_icons.h"
#import "yoko_ios/shell/yk_theme.h"

/* one line of the menu */
@interface YKMenuRow : UIControl
@property(nonatomic, retain) UIImageView *icon;
@property(nonatomic, retain) UILabel *label;
@property(nonatomic, retain) UIImageView *check;
@property(nonatomic, retain) YKTheme *theme;
@property(nonatomic, copy) NSString *imageName;
- (instancetype)initWithTitle:(NSString *)title
                    imageName:(NSString *)imageName
                        theme:(YKTheme *)theme;
- (void)setChecked:(BOOL)checked selectable:(BOOL)selectable;
@end

@implementation YKMenuRow

- (instancetype)initWithTitle:(NSString *)title
                    imageName:(NSString *)imageName
                        theme:(YKTheme *)theme {
    self = [super initWithFrame:CGRectZero];
    if (!self)
        return nil;
    _theme = [theme retain];
    _imageName = [imageName copy];
    _icon = [[UIImageView alloc] initWithFrame:CGRectZero];
    _icon.contentMode = UIViewContentModeCenter;
    [self addSubview:_icon];
    _label = [[UILabel alloc] initWithFrame:CGRectZero];
    _label.text = title;
    _label.font = theme.bodyFont;
    _label.backgroundColor = [UIColor clearColor];
    [self addSubview:_label];
    _check = [[UIImageView alloc] initWithFrame:CGRectZero];
    _check.contentMode = UIViewContentModeScaleAspectFit;
    _check.layer.cornerRadius = 3;
    _check.hidden = YES;
    [self addSubview:_check];
    self.accessibilityLabel = title;
    [self applyTheme];
    return self;
}

- (void)dealloc {
    [_icon release];
    [_label release];
    [_check release];
    [_theme release];
    [_imageName release];
    [super dealloc];
}

- (void)applyTheme {
    self.backgroundColor = _theme.surfaceHigh;
    _label.textColor = _theme.text;
}

- (void)setChecked:(BOOL)checked selectable:(BOOL)selectable {
    _check.hidden = !selectable;
    _check.layer.borderWidth = checked ? 0 : 2;
    _check.layer.borderColor = _theme.secondaryText.CGColor;
    _check.backgroundColor = checked ? _theme.accent : [UIColor clearColor];
    _check.image = checked ? YKIcon(@"check", _theme.accentText) : nil;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton | (checked ? UIAccessibilityTraitSelected : 0);
    _label.numberOfLines = 2;
    _icon.image = [_theme icon:_imageName color:checked ? _theme.accent : _theme.secondaryText];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat height = self.bounds.size.height;
    _icon.frame = CGRectMake(16, (height - 24) / 2, 24, 24);
    _label.frame = CGRectMake(52, 0, self.bounds.size.width - (_check.hidden ? 68 : 100), height);
    _check.frame = CGRectMake(self.bounds.size.width - 36, (height - 18) / 2, 18, 18);
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.backgroundColor = highlighted ? [_theme.text colorWithAlphaComponent:0.10] : _theme.surfaceHigh;
}

@end

@implementation YKMenu {
    YKBrowserController *_browser;
    YKTheme *_theme;
    UIView *_anchor;
    UIControl *_scrim;
    UIView *_card;
    UIView *_actions;
    YKTabGrid *_grid;
    UIScrollView *_scroll;
    NSMutableArray *_commands;
    NSMutableArray *_rows;
}

+ (void)showInView:(UIView *)view
            anchor:(UIView *)anchor
           browser:(YKBrowserController *)browser grid:(YKTabGrid *)grid {
    if (!view || !browser)
        return;
    YKMenu *menu = [[[YKMenu alloc] initWithFrame:view.bounds
                                         browser:browser
                                          anchor:anchor grid:grid] autorelease];
    [view addSubview:menu];
    menu.accessibilityViewIsModal = YES;
    [menu layoutIfNeeded];
    if (!YKReducedMotion()) {
        CABasicAnimation *scale = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        scale.fromValue = @0.88;
        scale.toValue = @1;
        scale.duration = 0.30;
        scale.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.2 :0.8 :0.2 :1];
        [menu->_card.layer addAnimation:scale forKey:@"yk.open"];
        menu.alpha = 0;
        [UIView animateWithDuration:0.20 animations:^{ menu.alpha = 1; }];
    }
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, [menu->_rows objectAtIndex:0]);
}

- (instancetype)initWithFrame:(CGRect)frame
                      browser:(YKBrowserController *)browser
                       anchor:(UIView *)anchor grid:(YKTabGrid *)grid {
    self = [super initWithFrame:frame];
    if (!self)
        return nil;
    _browser = browser;
    _grid = grid;
    _theme = [(grid ? grid.theme : browser.theme) retain];
    _anchor = [anchor retain];
    _commands = [[NSMutableArray alloc] init];
    _rows = [[NSMutableArray alloc] init];
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                             UIViewAutoresizingFlexibleHeight;

    _scrim = [[UIControl alloc] initWithFrame:self.bounds];
    _scrim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.14];
    _scrim.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                              UIViewAutoresizingFlexibleHeight;
    [_scrim addTarget:self
               action:@selector(dismiss)
     forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_scrim];

    _card = [[UIView alloc] initWithFrame:CGRectZero];
    _card.backgroundColor = _theme.surfaceHigh;
    _card.layer.cornerRadius = _theme.isClassic ? 9 : 24;
    if (_theme.isClassic) {
        _card.layer.borderColor = _theme.divider.CGColor;
        _card.layer.borderWidth = 1;
    }
    _card.clipsToBounds = YES;
    [self addSubview:_card];

    _scroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
    _scroll.showsVerticalScrollIndicator = NO;
    [_card addSubview:_scroll];

    YKTab *tab = [browser selectedTab];
    BOOL hasPage = tab.hasPage;
    if (!grid) {
        _actions = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
        [_scroll addSubview:_actions];
        NSArray *icons = @[@"back", @"forward", [browser isBookmarked] ? @"star-filled" : @"star",
                           @"share", tab.loading ? @"close" : @"reload"];
        NSArray *labels = @[YKText(@"Back"), YKText(@"Forward"), YKText(@"Bookmark"),
                            YKText(@"Share"), tab.loading ? YKText(@"Stop") : YKText(@"Reload")];
        for (NSInteger i = 0; i < 5; ++i) {
            UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
            button.tag = i;
            button.accessibilityLabel = [labels objectAtIndex:i];
            button.enabled = i == 0 ? tab.canGoBack : i == 1 ? tab.canGoForward : hasPage;
            button.backgroundColor = _theme.background;
            [_theme styleKey:button radius:24];
            button.alpha = button.enabled ? 1 : 0.38;
            [button setImage:[_theme icon:[icons objectAtIndex:i] color:_theme.text] forState:UIControlStateNormal];
            [button addTarget:self action:@selector(quick:) forControlEvents:UIControlEventTouchUpInside];
            [_actions addSubview:button];
        }
    }
    [self addCommand:@"regular" title:YKText(@"New tab") image:@"tab-new" check:NO];
    [self addCommand:@"nohistory" title:YKText(@"Anonymous tab") image:@"mask" check:NO];
    if (grid) {
        if (!grid.withoutHistory)
            [self addCommand:@"group" title:YKText(@"Select tabs to group") image:@"groups" check:NO];
        if (grid.group)
            [self addCommand:@"ungroup" title:YKText(@"Ungroup tabs") image:@"groups" check:NO];
        if (!grid.showGroups)
            [self addCommand:@"closegroup" title:YKText(@"Close all") image:@"close" check:NO];
        [self addCommand:@"cleardata" title:YKText(@"Clear browsing data") image:@"delete" check:NO];
        [self addCommand:@"settings" title:YKText(@"Settings") image:@"settings" check:NO];
        [self setNeedsLayout];
        return self;
    }
    if (!tab.withoutHistory)
        [self addCommand:@"group" title:YKText(@"Select tabs to group") image:@"groups" check:NO];
    [self addCommand:@"history"
               title:YKText(@"History")
             image:@"history"
             check:NO];
    [self addCommand:@"bookmarks"
               title:YKText(@"Bookmarks")
             image:@"bookmarks"
             check:NO];
    [self addCommand:@"downloads" title:YKText(@"Downloads") image:@"download" check:NO];
    [self addCommand:@"recent"
               title:YKText(@"Recent tabs")
             image:@"tabs"
             check:NO];
    [self addCommand:@"cleardata"
               title:YKText(@"Clear browsing data")
             image:@"delete"
             check:NO];
    if (hasPage)
        [self addCommand:@"find" title:YKText(@"Find in page") image:@"search" check:NO];
    [self addCommand:@"desktop"
               title:YKText(@"Desktop site")
             image:@"desktop"
             check:[browser isDesktopSite]];
    [self addCommand:@"adblock"
               title:YKText(@"Block ads")
             image:@"shield"
             check:[browser isAdBlockOn]];
    [self addCommand:@"settings"
               title:YKText(@"Settings")
             image:@"settings"
             check:NO];
    [self addCommand:@"about"
               title:YKText(@"About Yoko")
             image:@"info"
             check:NO];

    [self setNeedsLayout];
    return self;
}

- (void)dealloc {
    [_theme release];
    [_anchor release];
    [_scrim release];
    [_card release];
    [_scroll release];
    [_commands release];
    [_rows release];
    [super dealloc];
}

- (void)addCommand:(NSString *)command
             title:(NSString *)title
             image:(NSString *)image
             check:(BOOL)check {
    NSUInteger index = [_commands count];
    [_commands addObject:command];
    YKMenuRow *row = [[[YKMenuRow alloc] initWithTitle:title
                                             imageName:image
                                                 theme:_theme] autorelease];
    row.tag = (NSInteger)index;
    [row addTarget:self
            action:@selector(rowTapped:)
  forControlEvents:UIControlEventTouchUpInside];
    BOOL selectable = [command isEqualToString:@"desktop"] || [command isEqualToString:@"adblock"];
    [row setChecked:check selectable:selectable];
    [_scroll addSubview:row];
    [_rows addObject:row];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    UIEdgeInsets safe = YKSafeInsets(self);
    CGFloat cardWidth = MIN(344, bounds.size.width - safe.left - safe.right - 16);
    CGRect anchor = [self convertRect:_anchor.bounds fromView:_anchor];
    BOOL openUp = CGRectGetMidY(anchor) > CGRectGetMidY(bounds);
    CGFloat edge = openUp ? CGRectGetMaxY(anchor) : CGRectGetMinY(anchor);
    CGFloat room = openUp ? edge - safe.top : bounds.size.height - safe.bottom - edge;
    CGFloat y = _actions ? 64 : 4;
    _actions.frame = CGRectMake(8, 0, cardWidth - 16, 56);
    CGFloat step = (cardWidth - 16) / 5;
    for (UIButton *button in _actions.subviews)
        button.frame = CGRectMake(floor(step * (button.tag + 0.5)) - 24, 4, 48, 48);
    CGFloat available = MAX(48, room - 8);
    CGFloat preview = 0;
    BOOL hasFind = [_commands containsObject:@"find"];
    for (UIView *row in _rows) {
        NSString *name = [_commands objectAtIndex:row.tag];
        if ([name isEqualToString:@"history"] || [name isEqualToString:@"settings"] ||
            [name isEqualToString:(hasFind ? @"find" : @"desktop")] || (_grid && [name isEqualToString:@"cleardata"])) {
            UIView *divider = [row viewWithTag:501];
            if (!divider) {
                divider = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
                divider.tag = 501;
                divider.backgroundColor = _theme.divider;
                [row addSubview:divider];
            }
            divider.frame = CGRectMake(16, -6, cardWidth - 32, 1);
            y += 12;
        }
        row.frame = CGRectMake(0, y, cardWidth, 48);
        CGFloat midpoint = CGRectGetMidY(row.frame) + 12;
        if (midpoint <= available)
            preview = midpoint;
        y += 48;
    }
    CGFloat cardHeight = yk_menu_height(y + 16, available, preview);
    CGFloat cardX = bounds.size.width - safe.right - cardWidth - 8;
    _card.layer.anchorPoint = CGPointMake(1, openUp ? 1 : 0);
    _card.bounds = CGRectMake(0, 0, cardWidth, cardHeight);
    _card.layer.position = CGPointMake(cardX + cardWidth, edge);
    _scroll.frame = CGRectMake(0, 6, cardWidth, cardHeight - 12);
    _scroll.contentSize = CGSizeMake(cardWidth, y + 4);
}

- (void)quick:(UIButton *)button {
    NSArray *names = @[@"back", @"forward", @"bookmark", @"share",
                        _browser.selectedTab.loading ? @"stop" : @"reload"];
    [self finish:[names objectAtIndex:button.tag]];
}

- (void)rowTapped:(YKMenuRow *)row {
    NSInteger index = row.tag;
    if (index < 0 || index >= (NSInteger)[_commands count])
        return;
    [self finish:[_commands objectAtIndex:index]];
}

- (void)finish:(NSString *)command {
    if (!_scrim.enabled)
        return;
    _scrim.enabled = NO;
    _card.userInteractionEnabled = NO;
    [UIView animateWithDuration:YKReducedMotion() ? 0 : 0.20 animations:^{
        self.alpha = 0;
    } completion:^(BOOL finished) {
        if (!self.superview)
            return;
        [self removeFromSuperview];
        if ([command isEqualToString:@"group"]) {
            if (_grid)
                [_grid beginGrouping];
            else
                [_browser performCommand:@"group"];
        } else if ([command isEqualToString:@"ungroup"])
            [_grid ungroup];
        else if ([command isEqualToString:@"closegroup"])
            [_grid closeAllTapped];
        else if (command)
            [_browser performCommand:command];
        else
            UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _anchor);
    }];
}

- (void)dismiss {
    [self finish:nil];
}

- (BOOL)accessibilityPerformEscape {
    [self dismiss];
    return YES;
}

@end

@implementation YKSitePanel {
    YKBrowserController *_browser;
    UIScrollView *_sheet;
    UIButton *_heading;
    NSMutableArray *_rows;
    NSString *_url;
    NSString *_title;
    BOOL _secure;
}

+ (void)showInBrowser:(YKBrowserController *)browser host:(NSString *)host visit:(NSString *)visit {
    YKSitePanel *panel = [[[self alloc] initWithFrame:browser.view.bounds] autorelease];
    YKTab *tab = browser.selectedTab;
    YKTheme *theme = browser.theme;
    panel->_browser = browser;
    panel->_url = [tab.url copy];
    panel->_secure = tab.secure;
    panel->_title = [tab.displayTitle copy];
    panel->_rows = [[NSMutableArray alloc] init];
    panel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    panel.accessibilityViewIsModal = YES;
    panel.backgroundColor = theme.scrim;
    [panel addTarget:panel action:@selector(cancel) forControlEvents:UIControlEventTouchUpInside];

    UIScrollView *sheet = [[[UIScrollView alloc] initWithFrame:CGRectZero] autorelease];
    panel->_sheet = sheet;
    sheet.backgroundColor = theme.background;
    sheet.layer.cornerRadius = theme.isClassic ? 9 : 20;
    [panel addSubview:sheet];
    UIButton *heading = [UIButton buttonWithType:UIButtonTypeCustom];
    panel->_heading = heading;
    heading.titleLabel.font = [UIFont boldSystemFontOfSize:17];
    heading.titleLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    heading.contentEdgeInsets = UIEdgeInsetsMake(0, 20, 0, 20);
    [heading setTitle:host ?: YKText(@"Site information") forState:UIControlStateNormal];
    [heading setTitleColor:theme.text forState:UIControlStateNormal];
    UIImage *icon = [YKTab iconForURL:tab.url];
    if (icon) {
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(20, 20), NO, 0);
        [icon drawInRect:CGRectMake(0, 0, 20, 20)];
        [heading setImage:UIGraphicsGetImageFromCurrentImageContext() forState:UIControlStateNormal];
        UIGraphicsEndImageContext();
        heading.imageEdgeInsets = UIEdgeInsetsMake(0, -12, 0, 0);
    }
    heading.userInteractionEnabled = NO;
    heading.accessibilityTraits = UIAccessibilityTraitStaticText;
    [sheet addSubview:heading];

    NSString *connection = tab.secure ? YKText(@"Connection is secure") :
        [tab.url hasPrefix:@"http://"] ? YKText(@"Connection is not secure") : YKText(@"Connection not verified");
    [panel addRow:connection icon:tab.secure ? @"lock" : @"info" tag:1];
    [panel addRow:YKText(@"Cookies and site data") icon:@"cookie" tag:2];
    if (visit)
        [panel addRow:[NSString stringWithFormat:@"%@: %@", YKText(@"Last visit"), visit] icon:@"history" tag:3];
    [panel addRow:[NSString stringWithFormat:@"%@\n%@", YKText(@"About this page"), tab.displayTitle]
             icon:@"info" tag:4];
    [browser.view addSubview:panel];
    [panel setNeedsLayout];
    [panel layoutIfNeeded];
    YKEnter(sheet, -24);
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, heading);
}

- (void)dealloc {
    [_rows release];
    [_url release];
    [_title release];
    [super dealloc];
}

- (void)addRow:(NSString *)text icon:(NSString *)icon tag:(NSInteger)tag {
    YKTheme *theme = _browser.theme;
    YKMenuRow *row = [[[YKMenuRow alloc] initWithTitle:text imageName:icon theme:theme] autorelease];
    [row setChecked:NO selectable:NO];
    row.backgroundColor = theme.background;
    row.tag = tag;
    [row addTarget:self action:@selector(choose:) forControlEvents:UIControlEventTouchUpInside];
    if (_rows.count) {
        UIView *line = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 0, 0.5)] autorelease];
        line.backgroundColor = theme.divider;
        line.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [row addSubview:line];
    }
    [_sheet addSubview:row];
    [_rows addObject:row];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect area = UIEdgeInsetsInsetRect(self.bounds, YKSafeInsets(self));
    CGFloat width = MIN(480, area.size.width);
    CGFloat y = 54;
    _heading.frame = CGRectMake(0, 0, width, y);
    for (YKMenuRow *row in _rows) {
        CGFloat height = row.tag == 4 ? 72 : 54;
        row.frame = CGRectMake(0, y, width, height);
        y += height;
    }
    _sheet.frame = CGRectMake(CGRectGetMidX(area) - width / 2, area.origin.y,
                              width, MIN(y + 8, area.size.height));
    _sheet.contentSize = CGSizeMake(width, y + 8);
}

- (void)dismissIfPageChanged {
    YKTab *tab = _browser.selectedTab;
    if (tab.ntp || tab.secure != _secure || ![_url isEqualToString:tab.url])
        [self removeFromSuperview];
}

- (void)choose:(YKMenuRow *)row {
    if (!self.enabled)
        return;
    self.enabled = NO;
    _sheet.userInteractionEnabled = NO;
    NSInteger action = row.tag;
    [UIView animateWithDuration:YKReducedMotion() ? 0 : 0.20 animations:^{
        self.alpha = 0;
    } completion:^(BOOL finished) {
        if (!self.superview)
            return;
        [self removeFromSuperview];
        if (!action || ![_url isEqualToString:_browser.selectedTab.url])
            return;
        if (action == 3) {
            [_browser presentScreen:YKPageList(_browser, YKPagesHistory)];
            return;
        }
        if (action == 2) {
            [YKPopup showIn:_browser.view theme:_browser.theme title:YKText(@"Cookies and site data")
                    message:YKText(@"All sites") actions:@[YKText(@"Clear browsing data")]
                   selected:-1 destructive:NO completion:^(NSInteger choice) {
                if (choice == 0)
                    [_browser presentScreen:YKClearBrowsingData(_browser)];
            }];
            return;
        }
        [YKPopup showIn:_browser.view theme:_browser.theme title:action == 1 ? row.label.text : _title
                message:_url actions:@[] selected:-1 destructive:NO completion:nil];
    }];
}

- (void)cancel {
    [self choose:nil];
}

- (BOOL)accessibilityPerformEscape {
    [self cancel];
    return YES;
}

@end
