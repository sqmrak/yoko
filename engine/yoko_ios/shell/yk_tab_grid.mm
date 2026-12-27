#import "yoko_ios/shell/yk_ui_internal.h"
#import "yoko_ios/shell/yk_strings.h"
#include "yoko_ios/shell/yk_browser_parts.h"
#import "yoko_ios/shell/yk_store.h"

#include "yoko_ios/shell/yk_tab_motion.h"
#include "yoko_ios/shell/yk_toolbar.h"

#import <QuartzCore/QuartzCore.h>

#import "yoko_ios/shell/yk_browser.h"
#import "yoko_ios/shell/yk_icons.h"
#import "yoko_ios/shell/yk_theme.h"

@interface YKTabCard : UIControl
@property(nonatomic, retain) YKTab *tab;
@property(nonatomic, readonly) UIButton *close;
- (instancetype)initWithTab:(YKTab *)tab theme:(YKTheme *)theme selected:(BOOL)selected;
- (void)updatePreview;
- (void)showGroupCount:(NSUInteger)count;
@end

@implementation YKTabCard {
    UILabel *_caption;
    UILabel *_initial;
    UIImageView *_picture;
}

- (instancetype)initWithTab:(YKTab *)tab theme:(YKTheme *)theme selected:(BOOL)selected {
    self = [super initWithFrame:CGRectZero];
    if (!self)
        return nil;
    _tab = [tab retain];
    UIColor *ink = selected ? theme.accentText : theme.text;
    self.backgroundColor = selected ? theme.accent : theme.surfaceHigh;
    self.layer.cornerRadius = theme.isClassic ? 8 : 20;
    if (theme.isClassic) {
        self.layer.borderColor = theme.divider.CGColor;
        self.layer.borderWidth = 1;
        self.layer.shadowOffset = CGSizeMake(0, 2);
        self.layer.shadowOpacity = 0.35;
        self.layer.shadowRadius = 2;
    }

    NSString *title = [tab displayTitle];
    _initial = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
    _initial.font = [UIFont boldSystemFontOfSize:12];
    _initial.textAlignment = NSTextAlignmentCenter;
    _initial.textColor = theme.accent;
    _initial.backgroundColor = theme.surface;
    _initial.layer.cornerRadius = 10;
    _initial.clipsToBounds = YES;
    _initial.isAccessibilityElement = NO;
    _initial.text = tab.ntp ? @"y" : ([title length] ?
        [[title substringWithRange:[title rangeOfComposedCharacterSequenceAtIndex:0]] uppercaseString] : @"");
    UIImage *icon = tab.ntp ? [UIImage imageNamed:@"Icon-60"] :
        tab.withoutHistory ? nil : [YKTab iconForURL:tab.url];
    if (icon) {
        _initial.text = nil;
        UIImageView *badge = [[[UIImageView alloc] initWithImage:icon] autorelease];
        badge.frame = CGRectMake(0, 0, 20, 20);
        [_initial addSubview:badge];
    }
    [self addSubview:_initial];

    _caption = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
    _caption.backgroundColor = [UIColor clearColor];
    _caption.text = title;
    _caption.textColor = ink;
    _caption.font = [UIFont boldSystemFontOfSize:13];
    _caption.lineBreakMode = NSLineBreakByTruncatingTail;
    _caption.accessibilityTraits = UIAccessibilityTraitButton |
        (selected ? UIAccessibilityTraitSelected : 0);
    [self addSubview:_caption];

    _close = [UIButton buttonWithType:UIButtonTypeCustom];
    [_close setImage:[theme icon:@"close" color:ink] forState:UIControlStateNormal];
    _close.accessibilityLabel = YKText(@"Close");
    _close.accessibilityHint = title;
    [self addSubview:_close];

    _picture = [[[UIImageView alloc] initWithFrame:CGRectZero] autorelease];
    _picture.layer.cornerRadius = theme.isClassic ? 3 : 15;
    _picture.clipsToBounds = YES;
    _picture.backgroundColor = theme.surface;
    _picture.contentMode = UIViewContentModeScaleAspectFill;
    [self addSubview:_picture];
    [self updatePreview];
    return self;
}

- (void)dealloc {
    [_tab release];
    [super dealloc];
}

- (void)updatePreview {
    _picture.image = _tab.preview;
}

- (void)showGroupCount:(NSUInteger)count {
    _caption.text = [NSString stringWithFormat:@"%@ %lu · %lu", YKText(@"Group"),
                     (unsigned long)self.tab.groupID, (unsigned long)count];
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.72 : 1;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width;
    _initial.frame = CGRectMake(10, 12, 20, 20);
    _caption.frame = CGRectMake(36, 0, MAX(0, width - (_close.hidden ? 44 : 78)), 44);
    _close.frame = CGRectMake(width - 44, 0, 44, 44);
    _picture.frame = CGRectMake(4, 44, width - 8, self.bounds.size.height - 48);
}
@end

@interface YKTabGrid () <UIGestureRecognizerDelegate>
@end

@implementation YKTabGrid {
    YKBrowserController *_browser;
    YKTheme *_theme;
    UIView *_modes;
    UIButton *_regular;
    UIButton *_quiet;
    UILabel *_note;
    UILabel *_empty;
    UIButton *_done;
    UIButton *_more;
    UIButton *_groups;
    UITextField *_search;
    NSMutableSet *_chosen;
    BOOL _grouping;
    BOOL _showGroups;
    NSUInteger _group;
    UIButton *_newTab;
    UIScrollView *_scroll;
    NSMutableArray *_cards;
    BOOL _withoutHistory;
    BOOL _revealSelection;
    YKTabCard *_dragged;
    CGPoint _grab;
    BOOL _closing;
}

- (UIButton *)buttonIn:(UIView *)parent action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.titleLabel.font = [UIFont boldSystemFontOfSize:15];
    button.titleLabel.adjustsFontSizeToFitWidth = YES;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [parent addSubview:button];
    return button;
}

- (instancetype)initWithBrowser:(YKBrowserController *)browser {
    self = [super initWithFrame:CGRectZero];
    if (!self)
        return nil;
    _browser = browser;
    _cards = [[NSMutableArray alloc] init];
    self.accessibilityViewIsModal = YES;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _modes = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    _modes.layer.cornerRadius = 24;
    [self addSubview:_modes];
    _regular = [self buttonIn:_modes action:@selector(modeTapped:)];
    _quiet = [self buttonIn:_modes action:@selector(modeTapped:)];
    _regular.layer.cornerRadius = _quiet.layer.cornerRadius = 22;
    _note = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
    _note.font = [UIFont systemFontOfSize:12];
    _note.textAlignment = NSTextAlignmentCenter;
    _note.numberOfLines = 2;
    _note.backgroundColor = [UIColor clearColor];
    [self addSubview:_note];
    _scroll = [[[UIScrollView alloc] initWithFrame:CGRectZero] autorelease];
    _scroll.alwaysBounceVertical = YES;
    [self addSubview:_scroll];
    _empty = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
    _empty.textAlignment = NSTextAlignmentCenter;
    _empty.backgroundColor = [UIColor clearColor];
    [self addSubview:_empty];
    _done = [self buttonIn:self action:@selector(doneTapped)];
    _more = [self buttonIn:self action:@selector(menuTapped)];
    _groups = [self buttonIn:_modes action:@selector(modeTapped:)];
    _chosen = [[NSMutableSet alloc] init];
    _search = [[[UITextField alloc] initWithFrame:CGRectZero] autorelease];
    _search.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
    _search.clearButtonMode = UITextFieldViewModeWhileEditing;
    _search.returnKeyType = UIReturnKeySearch;
    _search.autocorrectionType = UITextAutocorrectionTypeNo;
    _search.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _search.layer.cornerRadius = 21;
    _search.leftView = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 16, 40)] autorelease];
    _search.leftViewMode = UITextFieldViewModeAlways;
    [_search addTarget:self action:@selector(filterChanged) forControlEvents:UIControlEventEditingChanged];
    [_search addTarget:self action:@selector(endSearch) forControlEvents:UIControlEventEditingDidEndOnExit];
    [self addSubview:_search];
    _empty.numberOfLines = 0;
    _newTab = [self buttonIn:self action:@selector(newTabTapped)];
    _newTab.layer.cornerRadius = 13;
    return self;
}

- (void)dealloc {
    [_theme release];
    [_cards release];
    [_chosen release];
    [super dealloc];
}

- (void)showWithoutHistory:(BOOL)withoutHistory {
    _showGroups = NO;
    _grouping = NO;
    _group = 0;
    [_chosen removeAllObjects];
    _search.text = @"";
    _withoutHistory = withoutHistory;
    _revealSelection = YES;
}

- (void)endSearch {
    [_search resignFirstResponder];
}

- (void)filterChanged {
    _scroll.contentOffset = CGPointZero;
    [self reload];
}

- (void)menuTapped {
    [self endSearch];
    [YKMenu showInView:self anchor:_more browser:_browser grid:self];
}

- (void)ungroup {
    if (!_group)
        return;
    [_browser ungroupTabs:_group];
    [self modeTapped:_groups];
}

- (void)beginGrouping {
    [self showWithoutHistory:NO];
    _grouping = YES;
    [self reload];
}

- (void)modeTapped:(UIButton *)sender {
    [self endSearch];
    [self showWithoutHistory:sender == _quiet];
    _showGroups = sender == _groups;
    [self reload];
    if (!YKReducedMotion())
        YKEnter(_scroll, 12);
}

- (void)updatePreviewForTab:(YKTab *)tab {
    for (YKTabCard *card in _cards) {
        if (card.tab == tab)
            [card updatePreview];
    }
}

- (void)reload {
    [_theme release];
    _theme = [[YKTheme themeWithoutHistory:_withoutHistory] retain];
    self.backgroundColor = _theme.background;
    _modes.backgroundColor = _theme.surface;
    _note.hidden = !_withoutHistory;
    _note.text = YKText(@"History is not saved.");
    _note.textColor = _theme.secondaryText;
    _empty.text = YKText(@"No open tabs");
    _empty.textColor = _theme.secondaryText;
    _search.placeholder = YKText(@"Search tabs");
    [_theme styleField:_search radius:21];
    _search.keyboardAppearance = _theme.isDark ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
    [_done setImage:[_theme icon:@"back" color:_theme.text] forState:UIControlStateNormal];
    _done.accessibilityLabel = YKText(@"Back");
    [_more setImage:[_theme icon:@"menu" color:_theme.text] forState:UIControlStateNormal];
    _more.accessibilityLabel = YKText(@"Menu");
    [_theme styleKey:_newTab radius:13];
    _newTab.backgroundColor = _theme.isClassic ? [UIColor clearColor] : _theme.accent;
    BOOL create = _showGroups && !_group;
    [_newTab setImage:[_theme icon:_grouping ? @"check" : @"plus" color:_theme.isClassic ? _theme.text : _theme.accentText] forState:UIControlStateNormal];
    _newTab.enabled = !_grouping || _chosen.count > 0;
    _newTab.alpha = _newTab.enabled ? 1 : 0.4;
    _newTab.accessibilityLabel = _grouping || create ? YKText(@"Group tabs") :
        (_withoutHistory ? YKText(@"Anonymous tab") : YKText(@"New tab"));
    _dragged = nil;
    for (UIView *card in _cards)
        [card removeFromSuperview];
    [_cards removeAllObjects];
    NSArray *tabs = _browser.tabs;
    NSMutableIndexSet *seen = [NSMutableIndexSet indexSet];
    NSString *query = _search.text;
    NSUInteger quietCount = 0;
    for (YKTab *tab in tabs) {
        if (tab.withoutHistory)
            ++quietCount;
        if (tab.withoutHistory != _withoutHistory)
            continue;
        if (query.length && [[tab displayTitle] rangeOfString:query options:NSCaseInsensitiveSearch].location == NSNotFound &&
            (!tab.url.length || [tab.url rangeOfString:query options:NSCaseInsensitiveSearch].location == NSNotFound))
            continue;
        if (_showGroups && (!tab.groupID || (_group && tab.groupID != _group)))
            continue;
        if (create && [seen containsIndex:tab.groupID])
            continue;
        [seen addIndex:tab.groupID];
        YKTabCard *card = [[[YKTabCard alloc] initWithTab:tab theme:_theme
                                               selected:_grouping ? [_chosen containsObject:tab] : tab == _browser.selectedTab] autorelease];
        if (create) {
            NSUInteger count = 0;
            for (YKTab *member in tabs)
                if (member.groupID == tab.groupID && !member.withoutHistory)
                    ++count;
            [card showGroupCount:count];
        }
        card.close.hidden = create || _grouping;
        [card addTarget:self action:@selector(cardTapped:) forControlEvents:UIControlEventTouchUpInside];
        [card.close addTarget:self action:@selector(closeTapped:) forControlEvents:UIControlEventTouchUpInside];
        UIPanGestureRecognizer *pan = [[[UIPanGestureRecognizer alloc]
            initWithTarget:self action:@selector(swipe:)] autorelease];
        pan.delegate = self;
        pan.maximumNumberOfTouches = 1;
        [card addGestureRecognizer:pan];
        UILongPressGestureRecognizer *hold = [[[UILongPressGestureRecognizer alloc]
            initWithTarget:self action:@selector(drag:)] autorelease];
        hold.minimumPressDuration = 0.35;
        hold.delegate = self;
        [card addGestureRecognizer:hold];
        [_scroll addSubview:card];
        [_cards addObject:card];
    }
    for (UIButton *button in @[_regular, _quiet, _groups]) {
        BOOL quiet = button == _quiet;
        BOOL active = _showGroups ? button == _groups : button != _groups && quiet == _withoutHistory;
        button.backgroundColor = active ? _theme.surfaceHigh : [UIColor clearColor];
        button.layer.cornerRadius = _theme.isClassic ? 5 : 12;
        NSString *icon = button == _groups ? @"groups" : quiet ? @"mask" : @"tabs";
        [button setImage:[_theme icon:icon color:_theme.text] forState:UIControlStateNormal];
        button.accessibilityLabel = button == _groups ? YKText(@"Tab groups") :
            quiet ? YKText(@"Anonymous tab") : YKText(@"Tabs");
        if (button != _groups)
            button.accessibilityValue = [NSString stringWithFormat:@"%lu", (unsigned long)(quiet ? quietCount : tabs.count - quietCount)];
        button.accessibilityTraits = UIAccessibilityTraitButton | (active ? UIAccessibilityTraitSelected : 0);
    }
    _empty.hidden = _cards.count != 0;
    if (_group && !_cards.count && !query.length) {
        _group = 0;
        [self reload];
        return;
    }
    if (!_empty.hidden)
        _empty.text = query.length ? YKText(@"No results") : create ? YKText(@"Tab groups appear here") : YKText(@"No open tabs");
    if (_grouping) {
        _note.hidden = NO;
        _note.text = YKText(@"Select tabs to group");
    }
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    UIEdgeInsets safe = YKSafeInsets(self);
    CGRect area = UIEdgeInsetsInsetRect(self.bounds, safe);
    CGFloat center = CGRectGetMidX(area);
    CGFloat top = CGRectGetMinY(area) + 6;
    CGFloat bottom = CGRectGetMaxY(area);
    _newTab.frame = CGRectMake(safe.left + 12, top + 2, 44, 44);
    _more.frame = CGRectMake(CGRectGetMaxX(area) - 48, top + 2, 44, 44);
    _modes.frame = CGRectMake(center - 69, top, 138, 48);
    _modes.layer.cornerRadius = _theme.isClassic ? 7 : 15;
    _regular.frame = CGRectMake(3, 3, 44, 42);
    _quiet.frame = CGRectMake(47, 3, 44, 42);
    _groups.frame = CGRectMake(91, 3, 44, 42);
    top += 56;
    _done.frame = CGRectMake(safe.left + 4, top, 44, 42);
    _search.frame = CGRectMake(safe.left + 50, top, area.size.width - 66, 42);
    top += 48;
    _note.frame = CGRectMake(safe.left + 12, top, area.size.width - 24, 34);
    if (!_note.hidden)
        top += 34;
    _scroll.frame = CGRectMake(safe.left, top, area.size.width, MAX(0, bottom - top));
    CGFloat middle = CGRectGetMidY(_scroll.frame);
    _empty.frame = CGRectMake(safe.left + 18, middle - 34, area.size.width - 36, 68);
    CGFloat width = _scroll.bounds.size.width;
    NSUInteger columns = yk_grid_columns(width);
    CGFloat gap = 12;
    CGFloat cardWidth = floor((width - gap * (columns + 1)) / columns);
    CGFloat cardHeight = 48 + floor((cardWidth - 8) * 1.2);
    NSUInteger index = 0;
    CGRect selected = CGRectZero;
    for (YKTabCard *card in _cards) {
        if (card != _dragged)
            card.frame = CGRectMake(gap + (index % columns) * (cardWidth + gap),
                                    gap + (index / columns) * (cardHeight + gap), cardWidth, cardHeight);
        if (card.tab == _browser.selectedTab)
            selected = card.frame;
        ++index;
    }
    NSUInteger rows = (_cards.count + columns - 1) / columns;
    _scroll.contentSize = CGSizeMake(width, gap + rows * (cardHeight + gap));
    if (_revealSelection) {
        _revealSelection = NO;
        _scroll.contentOffset = CGPointZero;
        if (!CGRectIsEmpty(selected))
            [_scroll scrollRectToVisible:selected animated:NO];
    }
}

- (void)animateFromPage {
    if (YKReducedMotion())
        return;
    [self layoutIfNeeded];
    for (YKTabCard *card in _cards) {
        if (card.tab != _browser.selectedTab || !card.bounds.size.width)
            continue;
        [_scroll bringSubviewToFront:card];
        CGPoint center = [_scroll convertPoint:self.center fromView:self.superview];
        CGFloat scale = self.bounds.size.width / card.bounds.size.width;
        card.transform = CGAffineTransformMake(scale, 0, 0, scale,
            center.x - card.center.x, center.y - card.center.y);
        [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionCurveEaseOut
            animations:^{ card.transform = CGAffineTransformIdentity; } completion:nil];
        return;
    }
}

- (void)cardTapped:(YKTabCard *)card {
    [self endSearch];
    if (_grouping) {
        if ([_chosen containsObject:card.tab])
            [_chosen removeObject:card.tab];
        else
            [_chosen addObject:card.tab];
        [self reload];
    } else if (_showGroups && !_group) {
        _group = card.tab.groupID;
        _search.text = @"";
        [self filterChanged];
    } else {
        [_scroll bringSubviewToFront:card];
        [UIView animateWithDuration:YKReducedMotion() ? 0 : 0.18 animations:^{
            card.transform = CGAffineTransformMakeScale(1.16, 1.16);
            self.alpha = 0;
        } completion:^(BOOL finished) {
            if (self.superview && [_browser.tabs containsObject:card.tab])
                [_browser selectTab:card.tab];
            else
                self.alpha = 1;
        }];
    }
}

- (void)closeTapped:(UIButton *)button {
    [self dismissCard:(YKTabCard *)button.superview direction:0];
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (_closing && [self pointInside:point withEvent:event])
        return self;
    return [super hitTest:point withEvent:event];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    return !_closing && !_dragged && ![touch.view isKindOfClass:[UIButton class]];
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    if (_dragged || _closing || _grouping || (_showGroups && !_group))
        return NO;
    if ([gesture isKindOfClass:[UIPanGestureRecognizer class]]) {
        CGPoint speed = [(UIPanGestureRecognizer *)gesture velocityInView:_scroll];
        return fabs(speed.x) > fabs(speed.y);
    }
    return !_showGroups && !_search.text.length && _cards.count > 1;
}

- (void)dismissCard:(YKTabCard *)card direction:(CGFloat)direction {
    if (_closing || ![_cards containsObject:card])
        return;
    _closing = YES;
    [_cards removeObjectIdenticalTo:card];
    [_scroll bringSubviewToFront:card];
    [self setNeedsLayout];
    [UIView animateWithDuration:YKReducedMotion() ? 0 : 0.21 animations:^{
        card.alpha = 0;
        card.transform = direction ? CGAffineTransformMakeTranslation(direction * MAX(card.bounds.size.width, fabs(card.transform.tx)), 0)
                                   : CGAffineTransformMakeScale(0.74, 0.74);
        [self layoutIfNeeded];
    } completion:^(BOOL finished) {
        [card removeFromSuperview];
        _closing = NO;
        [_browser closeTab:card.tab];
    }];
}

- (void)swipe:(UIPanGestureRecognizer *)pan {
    YKTabCard *card = (YKTabCard *)pan.view;
    if (pan.state == UIGestureRecognizerStateBegan) {
        _dragged = card;
        [_scroll bringSubviewToFront:card];
    }
    if (_dragged != card)
        return;
    CGFloat dx = [pan translationInView:_scroll].x;
    CGFloat width = card.bounds.size.width;
    if (pan.state == UIGestureRecognizerStateBegan || pan.state == UIGestureRecognizerStateChanged) {
        card.transform = CGAffineTransformMakeTranslation(dx, 0);
        card.alpha = MAX(0.15, 1 - fabs(dx) / MAX(1, width));
        return;
    }
    _dragged = nil;
    if (pan.state == UIGestureRecognizerStateEnded &&
        yk_tab_dismiss(width, dx, [pan velocityInView:_scroll].x)) {
        [self dismissCard:card direction:dx < 0 ? -1 : 1];
        return;
    }
    [UIView animateWithDuration:YKReducedMotion() ? 0 : 0.18 animations:^{
        card.alpha = 1;
        card.transform = CGAffineTransformIdentity;
    }];
}

- (void)drag:(UILongPressGestureRecognizer *)hold {
    YKTabCard *card = (YKTabCard *)hold.view;
    CGPoint point = [hold locationInView:_scroll];
    if (hold.state == UIGestureRecognizerStateBegan) {
        _dragged = card;
        _grab = CGPointMake(point.x - card.center.x, point.y - card.center.y);
        [_scroll bringSubviewToFront:card];
        if (!YKReducedMotion())
            card.transform = CGAffineTransformMakeScale(1.05, 1.05);
        return;
    }
    if (_dragged != card)
        return;
    if (hold.state == UIGestureRecognizerStateChanged) {
        CGFloat edge = point.y - _scroll.contentOffset.y;
        CGFloat dy = edge < 32 ? -10 : edge > _scroll.bounds.size.height - 32 ? 10 : 0;
        if (dy) {
            CGFloat limit = MAX(0, _scroll.contentSize.height - _scroll.bounds.size.height);
            _scroll.contentOffset = CGPointMake(0, MAX(0, MIN(limit, _scroll.contentOffset.y + dy)));
            point = [hold locationInView:_scroll];
        }
        card.center = CGPointMake(point.x - _grab.x, point.y - _grab.y);
        for (NSUInteger i = 0; i < _cards.count; ++i) {
            YKTabCard *other = [_cards objectAtIndex:i];
            if (other == card || !CGRectContainsPoint(CGRectInset(other.frame, 10, 10), card.center))
                continue;
            [_cards removeObjectIdenticalTo:card];
            [_cards insertObject:card atIndex:i];
            [self setNeedsLayout];
            [UIView animateWithDuration:YKReducedMotion() ? 0 : 0.16 delay:0
                options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                animations:^{ [self layoutIfNeeded]; } completion:nil];
            break;
        }
        return;
    }
    _dragged = nil;
    if (hold.state != UIGestureRecognizerStateEnded) {
        [self reload];
        return;
    }
    NSUInteger target = [_cards indexOfObjectIdenticalTo:card];
    for (YKTab *tab in _browser.tabs) {
        if (tab.withoutHistory != _withoutHistory)
            continue;
        if (!target) {
            [_browser moveTab:card.tab toTab:tab];
            break;
        }
        --target;
    }
    [self setNeedsLayout];
    [UIView animateWithDuration:YKReducedMotion() ? 0 : 0.18 animations:^{
        card.transform = CGAffineTransformIdentity;
        [self layoutIfNeeded];
    }];
}

- (void)doneTapped {
    if (_group) {
        [self modeTapped:_groups];
    } else if (_grouping) {
        [self modeTapped:_regular];
    } else {
        [_browser hideTabSwitcher];
    }
}

- (void)newTabTapped {
    if (_grouping) {
        NSArray *tabs = [_chosen allObjects];
        [_browser groupTabs:tabs];
        [self modeTapped:_groups];
    } else if (_showGroups && !_group) {
        [self beginGrouping];
    } else {
        YKBrowserController *browser = _browser;
        NSUInteger group = _group;
        YKTab *old = browser.selectedTab;
        [browser newTabWithoutHistory:_withoutHistory];
        if (group && old != browser.selectedTab)
            browser.selectedTab.groupID = group;
    }
}

- (void)closeAllTapped {
    YKBrowserController *browser = _browser;
    BOOL quiet = _withoutHistory;
    NSString *message = quiet ? YKText(@"These tabs will not appear in Recent tabs.")
                              : YKText(@"The tabs stay in Recent tabs.");
    [YKPopup showIn:self theme:_theme title:YKText(@"Close all tabs?")
            message:message actions:@[ YKText(@"Close all") ]
           selected:-1 destructive:YES completion:^(NSInteger index) {
        if (index == 0) {
            [browser closeTabsWithoutHistory:quiet];
            [browser showTabSwitcher];
        }
    }];
}
@end
