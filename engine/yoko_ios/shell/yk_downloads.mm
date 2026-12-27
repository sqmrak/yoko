#import "yoko_ios/shell/yk_downloads.h"
#import "yoko_ios/shell/yk_browser.h"
#import "yoko_ios/shell/yk_icons.h"
#import "yoko_ios/shell/yk_strings.h"
#import "yoko_ios/shell/yk_ui_internal.h"

#include <algorithm>
#include <set>
#include "base/functional/bind.h"
#include "base/strings/sys_string_conversions.h"
#include "components/download/public/common/download_item.h"
#include "components/download/public/common/download_path_reservation_tracker.h"
#include "components/download/public/common/download_target_info.h"
#include "content/public/browser/browser_context.h"
#include "content/public/browser/download_manager.h"
#include "content/public/browser/download_manager_delegate.h"
#include "net/base/filename_util.h"

using Item = download::DownloadItem;
using Tracker = download::DownloadPathReservationTracker;

static NSString *const YKDownloadsChanged = @"YKDownloadsChanged";

@interface YKDownloads ()
@property(nonatomic, readonly) NSString *directory;
- (void)changed:(Item *)item;
- (NSArray *)active;
- (Item *)itemForKey:(NSString *)key;
@end

namespace {

NSString *FileName(Item *item) {
    auto name = item->GetTargetFilePath().BaseName();
    if (name.empty())
        name = item->GetFileNameToReportUser().BaseName();
    return name.empty() ? YKText(@"Downloading") : base::SysUTF8ToNSString(name.value());
}

class YKDownloadDelegate final : public content::DownloadManagerDelegate,
                                 public Item::Observer {
public:
    YKDownloadDelegate(content::DownloadManager *manager, YKDownloads *owner)
        : manager_(manager), owner_(owner) {
        // the shell's path picker returns an empty filename on iOS
        if (manager_->GetDelegate())
            manager_->GetDelegate()->Shutdown();
        manager_->SetDelegate(this);
    }

    ~YKDownloadDelegate() override {
        if (manager_)
            manager_->SetDelegate(nullptr);
        Shutdown();
    }

    void Shutdown() override {
        for (auto *item : active_)
            item->RemoveObserver(this);
        active_.clear();
        announced_.clear();
        manager_ = nullptr;
    }

    void GetNextId(content::DownloadIdCallback callback) override {
        std::move(callback).Run(next_id_++);
    }

    bool DetermineDownloadTarget(Item *item, download::DownloadTargetCallback *callback) override {
        if (active_.insert(item).second)
            item->AddObserver(this);
        [owner_ changed:item];
        base::FilePath root([owner_.directory fileSystemRepresentation]);
        auto name = net::GenerateFileName(item->GetURL(), item->GetContentDisposition(), "",
            item->GetSuggestedFilename(), item->GetMimeType(), "download").BaseName();
        if (name.empty() || name.ReferencesParent() || name.value()[0] == '.' ||
            name.MatchesExtension(".crdownload") || item->IsDangerous() || item->IsInsecure()) {
            download::DownloadTargetInfo rejected;
            rejected.interrupt_reason = download::DOWNLOAD_INTERRUPT_REASON_FILE_BLOCKED;
            std::move(*callback).Run(std::move(rejected));
            return true;
        }
        Tracker::GetReservedPath(item, root.Append(name), root, base::FilePath(), true,
            Tracker::UNIQUIFY, base::BindOnce([](download::DownloadTargetCallback done,
                base::FilePath root, download::PathValidationResult result, const base::FilePath& path) {
                download::DownloadTargetInfo target;
                if (download::IsPathValidationSuccessful(result) && path.DirName() == root) {
                    target.target_path = path;
                    target.intermediate_path = path.AddExtension(".crdownload");
                } else {
                    target.interrupt_reason = download::DOWNLOAD_INTERRUPT_REASON_FILE_FAILED;
                }
                std::move(done).Run(std::move(target));
            }, std::move(*callback), root), root);
        return true;
    }

    void OnDownloadUpdated(Item *item) override {
        if (item->GetState() != Item::IN_PROGRESS) {
            item->RemoveObserver(this);
            active_.erase(item);
            announced_.erase(item);
        }
        [owner_ changed:item];
    }

    void OnDownloadDestroyed(Item *item) override {
        item->RemoveObserver(this);
        active_.erase(item);
        announced_.erase(item);
        [owner_ changed:nullptr];
    }

    bool TakeStartNotice(Item *item) {
        return item && item->GetState() == Item::IN_PROGRESS && !item->IsPaused() &&
               !item->GetTargetFilePath().empty() && !item->GetFullPath().empty() &&
               !item->IsDangerous() && !item->IsInsecure() && announced_.insert(item).second;
    }

    const std::set<Item *>& active() const { return active_; }

private:
    content::DownloadManager *manager_;
    YKDownloads *owner_;
    std::set<Item *> active_;
    std::set<Item *> announced_;
    uint32_t next_id_ = Item::kInvalidId + 1;
};

NSString *SizeText(int64_t bytes) {
    if (bytes < 1024)
        return [NSString stringWithFormat:@"%lld B", (long long)bytes];
    if (bytes < 1024 * 1024)
        return [NSString stringWithFormat:@"%.1f KB", bytes / 1024.0];
    return [NSString stringWithFormat:@"%.1f MB", bytes / 1048576.0];
}

NSString *DownloadDetail(Item *item) {
    NSString *size = SizeText(item->GetReceivedBytes());
    if (item->GetTotalBytes() > 0)
        size = [size stringByAppendingFormat:@" / %@", SizeText(item->GetTotalBytes())];
    NSString *status = item->IsPaused() ? YKText(@"Paused") :
        [NSString stringWithFormat:@"%@/s", SizeText(item->CurrentSpeed())];
    return [NSString stringWithFormat:@"%@ · %@", size, status];
}

}  // namespace

@interface YKDownloadPopup : YKPopup
- (void)follow:(NSString *)key downloads:(YKDownloads *)downloads;
@end

@implementation YKDownloadPopup {
    NSString *_key;
}

- (void)follow:(NSString *)key downloads:(YKDownloads *)downloads {
    _key = [key copy];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updated:)
        name:YKDownloadsChanged object:downloads];
}

- (void)updated:(NSNotification *)note {
    NSString *changed = [note.userInfo objectForKey:@"key"];
    if (changed && ![changed isEqualToString:_key])
        return;
    // chromium can destroy the item while the popup is still visible
    Item *item = [(YKDownloads *)note.object itemForKey:_key];
    if (!item) {
        [self cancel];
        return;
    }
    [self updateMessage:DownloadDetail(item)];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_key release];
    [super dealloc];
}

@end

@interface YKTransferButton : UIControl
@property(nonatomic, copy) NSString *key;
@property(nonatomic, retain) UIColor *ink;
@property(nonatomic, assign) NSInteger percent;
@end

@implementation YKTransferButton

- (void)dealloc {
    [_key release];
    [_ink release];
    [super dealloc];
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.55 : 1;
}

- (void)drawRect:(CGRect)rect {
    CGPoint center = CGPointMake(22, 22);
    UIBezierPath *track = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(5, 5, 34, 34)];
    track.lineWidth = 2;
    [[_ink colorWithAlphaComponent:0.22] setStroke];
    [track stroke];
    [_ink set];
    if (_percent > 0) {
        UIBezierPath *arc = [UIBezierPath bezierPathWithArcCenter:center radius:17
            startAngle:-M_PI_2 endAngle:-M_PI_2 + 2 * M_PI * _percent / 100 clockwise:YES];
        arc.lineWidth = 2;
        arc.lineCapStyle = kCGLineCapRound;
        [arc stroke];
    }
    if (self.selected) {
        UIBezierPath *play = [UIBezierPath bezierPath];
        [play moveToPoint:CGPointMake(18, 15)];
        [play addLineToPoint:CGPointMake(29, 22)];
        [play addLineToPoint:CGPointMake(18, 29)];
        [play closePath];
        [play fill];
    } else {
        UIRectFill(CGRectMake(17, 16, 3, 12));
        UIRectFill(CGRectMake(24, 16, 3, 12));
    }
}

@end

@interface YKDownloadCell : UITableViewCell
@property(nonatomic, assign) YKTransferButton *transfer;
@end

@implementation YKDownloadCell

- (void)layoutSubviews {
    [super layoutSubviews];
    // iOS 7 can give the subtitle no space under a long filename
    // looking at you, final_final_REAL_final (7).zip
    CGFloat y = floor(CGRectGetMidY(self.contentView.bounds));
    _transfer.frame = CGRectMake(12, y - 22, 44, 44);
    if (self.imageView.image)
        self.imageView.frame = CGRectMake(22, y - 12, 24, 24);
    CGFloat left = 68;
    CGFloat width = MAX(0, self.contentView.bounds.size.width - left - 12);
    self.textLabel.frame = CGRectMake(left, 8, width, 24);
    self.detailTextLabel.frame = CGRectMake(left, 33, width, 20);
}

@end

@interface YKDownloadsController : YKTableController <UITableViewDataSource, UIDocumentInteractionControllerDelegate>
@property(nonatomic, retain) YKDownloads *downloads;
@end

@implementation YKDownloads {
    YKBrowserController *_browser;
    YKDownloadDelegate *_delegate;
    UIView *_line;
    CGFloat _fraction;
    BOOL _asked;
}

- (instancetype)initWithBrowser:(YKBrowserController *)browser context:(content::BrowserContext *)context {
    self = [super init];
    if (!self)
        return nil;
    _browser = browser;
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *documents = paths.count ? [paths objectAtIndex:0] : nil;
    if (!context || !documents.length) {
        [self release];
        return nil;
    }
    if ([NSHomeDirectory().lastPathComponent isEqualToString:@"mobile"])
        documents = [documents stringByAppendingPathComponent:@"Yoko"];
    _directory = [[documents stringByAppendingPathComponent:@"Downloads"] copy];
    _delegate = new YKDownloadDelegate(context->GetDownloadManager(), self);
    _line = [[UIView alloc] initWithFrame:CGRectZero];
    _line.userInteractionEnabled = NO;
    _line.hidden = YES;
    [browser.view addSubview:_line];
    [browser.view setNeedsLayout];
    [UIApplication sharedApplication].applicationIconBadgeNumber = 0;
    return self;
}

- (void)dealloc {
    delete _delegate;
    [_directory release];
    [_line removeFromSuperview];
    [_line release];
    [super dealloc];
}

- (void)layoutInView:(UIView *)view top:(CGFloat)top color:(UIColor *)color {
    _line.backgroundColor = color;
    _line.frame = CGRectMake(0, MAX(0, top - 2), view.bounds.size.width * _fraction, 2);
}

- (void)changed:(Item *)item {
    UIApplication *app = [UIApplication sharedApplication];
    NSUInteger count = _delegate->active().size();
    if (count && !_asked) {
        _asked = YES;
        // ios 5 through 7 deliver local notifications without registration
        Class settings = NSClassFromString(@"UIUserNotificationSettings");
        if ([settings respondsToSelector:@selector(settingsForTypes:categories:)] &&
            [app respondsToSelector:@selector(registerUserNotificationSettings:)]) {
            [app registerUserNotificationSettings:[settings settingsForTypes:
                UIUserNotificationTypeAlert | UIUserNotificationTypeBadge | UIUserNotificationTypeSound categories:nil]];
        }
    }
    if (app.applicationIconBadgeNumber != (NSInteger)count)
        app.applicationIconBadgeNumber = count;
    if ([app respondsToSelector:@selector(setNetworkActivityIndicatorVisible:)] &&
        app.networkActivityIndicatorVisible != (count > 0))
        app.networkActivityIndicatorVisible = count > 0;
    double received = 0, total = 0;
    for (auto *task : _delegate->active()) {
        if (task->GetTotalBytes() <= 0)
            continue;
        received += std::min(task->GetReceivedBytes(), task->GetTotalBytes());
        total += task->GetTotalBytes();
    }
    CGFloat fraction = total ? MAX(0.04, received / total) : 0.04;
    if (_fraction != fraction) {
        _fraction = fraction;
        CGRect frame = _line.frame;
        frame.size.width = _line.superview.bounds.size.width * fraction;
        _line.frame = frame;
    }
    _line.hidden = count == 0;
    if (app.applicationState != UIApplicationStateBackground && _delegate->TakeStartNotice(item)) {
        [_browser showNotice:[NSString stringWithFormat:@"%@: %@", YKText(@"Download started"), FileName(item)]];
    }
    BOOL done = item && item->GetState() == Item::COMPLETE;
    if (done || (item && item->GetState() == Item::INTERRUPTED)) {
        NSString *message = [NSString stringWithFormat:@"%@: %@", done ? YKText(@"Downloaded") :
            YKText(@"Download failed"), FileName(item)];
        if (app.applicationState == UIApplicationStateActive) {
            [_browser showNotice:message];
        } else {
            UILocalNotification *note = [[[UILocalNotification alloc] init] autorelease];
            note.alertBody = message;
            note.soundName = UILocalNotificationDefaultSoundName;
            [app presentLocalNotificationNow:note];
        }
    }
    NSDictionary *change = item && item->GetState() == Item::IN_PROGRESS
        ? @{@"key": base::SysUTF8ToNSString(item->GetGuid())}
        : @{@"completed": @(done)};
    [[NSNotificationCenter defaultCenter] postNotificationName:YKDownloadsChanged object:self userInfo:change];
}

- (NSArray *)active {
    NSMutableArray *rows = [NSMutableArray array];
    for (auto *item : _delegate->active()) {
        [rows addObject:@{@"key": base::SysUTF8ToNSString(item->GetGuid()), @"name": FileName(item),
            @"detail": DownloadDetail(item)}];
    }
    return rows;
}

- (Item *)itemForKey:(NSString *)key {
    const std::string guid = base::SysNSStringToUTF8(key);
    for (auto *item : _delegate->active())
        if (item->GetGuid() == guid)
            return item;
    return nullptr;
}

- (UIViewController *)controller {
    YKDownloadsController *list = [[[YKDownloadsController alloc] initWithBrowser:_browser
        style:UITableViewStylePlain] autorelease];
    list.downloads = self;
    list.title = YKText(@"Downloads");
    return list;
}

@end

@implementation YKDownloadsController {
    NSArray *_files;
    NSMutableArray *_rows;
    UIDocumentInteractionController *_document;
    NSUInteger _scan;
    BOOL _readFailed;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    _document.delegate = nil;
    [_document release];
    [_downloads release];
    [_files release];
    [_rows release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.rowHeight = 64;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updated:)
        name:YKDownloadsChanged object:_downloads];
    [self readFiles];
}

- (void)reloadRows {
    NSMutableArray *rows = [NSMutableArray arrayWithArray:[_downloads active]];
    if (_files)
        [rows addObjectsFromArray:_files];
    [_rows release];
    _rows = [rows retain];
    [self setEmptyText:_rows.count ? nil : _readFailed ? YKText(@"Could not read downloads") :
        _files ? YKText(@"No downloads") : nil];
    [self.tableView reloadData];
}

- (void)readFiles {
    NSUInteger scan = ++_scan;
    NSString *directory = _downloads.directory;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        @autoreleasepool {
            NSFileManager *manager = [[[NSFileManager alloc] init] autorelease];
            NSError *error = nil;
            NSArray *names = [manager contentsOfDirectoryAtPath:directory error:&error];
            BOOL failed = !names && error.code != NSFileReadNoSuchFileError;
            NSMutableArray *files = [NSMutableArray array];
            for (NSString *name in names) {
                if ([name hasPrefix:@"."] || [name hasSuffix:@".crdownload"])
                    continue;
                NSString *path = [directory stringByAppendingPathComponent:name];
                NSDictionary *attr = [manager attributesOfItemAtPath:path error:&error];
                if (!attr) {
                    failed = YES;
                    continue;
                }
                if (![attr.fileType isEqualToString:NSFileTypeRegular])
                    continue;
                [files addObject:@{@"name": name, @"path": path, @"date": attr.fileModificationDate,
                    @"detail": SizeText(attr.fileSize)}];
            }
            [files sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"date" ascending:NO]]];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (scan != _scan)
                    return;
                [_files release];
                _files = [files copy];
                _readFailed = failed;
                [self reloadRows];
                if (failed && _rows.count)
                    [self.browser showNotice:YKText(@"Could not read downloads")];
            });
        }
    });
}

- (void)toggleTransfer:(YKTransferButton *)button {
    Item *item = [_downloads itemForKey:button.key];
    if (!item)
        return;
    if (item->IsPaused())
        item->Resume(true);
    else
        item->Pause();
}

- (void)updateButton:(YKDownloadCell *)cell key:(NSString *)key item:(Item *)item {
    if (!cell)
        return;
    if (!item) {
        cell.transfer.hidden = YES;
        cell.transfer.key = nil;
        return;
    }
    YKTransferButton *button = cell.transfer;
    if (!button) {
        button = [[[YKTransferButton alloc] initWithFrame:CGRectMake(0, 0, 44, 44)] autorelease];
        button.backgroundColor = [UIColor clearColor];
        button.isAccessibilityElement = YES;
        button.accessibilityTraits = UIAccessibilityTraitButton;
        [button addTarget:self action:@selector(toggleTransfer:) forControlEvents:UIControlEventTouchUpInside];
        [cell.contentView addSubview:button];
        cell.transfer = button;
    }
    button.hidden = NO;
    NSInteger percent = item->PercentComplete();
    if ([button.key isEqualToString:key] && button.selected == item->IsPaused() &&
        button.percent == percent && button.ink == self.theme.accent)
        return;
    button.key = key;
    button.ink = self.theme.accent;
    button.selected = item->IsPaused();
    button.percent = percent;
    button.accessibilityLabel = button.selected ? YKText(@"Resume") : YKText(@"Pause");
    button.accessibilityValue = percent < 0 ? nil : [NSString stringWithFormat:@"%ld%%", (long)percent];
    [button setNeedsDisplay];
}

- (BOOL)updateActiveRow:(NSString *)key {
    // active transfers precede saved files, only a new guid changes the list
    for (NSUInteger i = 0; i < _rows.count; ++i) {
        NSDictionary *row = [_rows objectAtIndex:i];
        NSString *guid = [row objectForKey:@"key"];
        if (!guid)
            break;
        if (![guid isEqualToString:key])
            continue;
        Item *item = [_downloads itemForKey:key];
        if (!item)
            break;
        NSIndexPath *index = [NSIndexPath indexPathForRow:i inSection:0];
        YKDownloadCell *cell = (YKDownloadCell *)[self.tableView cellForRowAtIndexPath:index];
        [self updateButton:cell key:key item:item];
        NSString *detail = DownloadDetail(item);
        NSString *name = FileName(item);
        if ([detail isEqualToString:[row objectForKey:@"detail"]] &&
            [name isEqualToString:[row objectForKey:@"name"]])
            return YES;
        [_rows replaceObjectAtIndex:i withObject:@{@"key": key, @"name": name, @"detail": detail}];
        cell.textLabel.text = name;
        cell.detailTextLabel.text = detail;
        return YES;
    }
    return NO;
}

- (void)updated:(NSNotification *)note {
    NSString *key = [note.userInfo objectForKey:@"key"];
    if (key && [self updateActiveRow:key])
        return;
    [self reloadRows];
    if ([[note.userInfo objectForKey:@"completed"] boolValue])
        [self readFiles];
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return _rows.count;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)index {
    YKDownloadCell *cell = (YKDownloadCell *)[table dequeueReusableCellWithIdentifier:@"download"];
    if (!cell)
        cell = [[[YKDownloadCell alloc] initWithStyle:UITableViewCellStyleSubtitle
            reuseIdentifier:@"download"] autorelease];
    NSDictionary *row = [_rows objectAtIndex:index.row];
    YKTheme *theme = self.theme;
    cell.backgroundColor = theme.surface;
    cell.textLabel.font = theme.bodyFont;
    cell.textLabel.textColor = theme.text;
    cell.textLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    cell.textLabel.text = [row objectForKey:@"name"];
    cell.detailTextLabel.font = [UIFont systemFontOfSize:13];
    cell.detailTextLabel.textColor = theme.secondaryText;
    cell.detailTextLabel.text = [row objectForKey:@"detail"];
    NSString *key = [row objectForKey:@"key"];
    cell.imageView.image = key ? nil : YKIcon(@"check", theme.accent);
    [self updateButton:cell key:key item:key ? [_downloads itemForKey:key] : nullptr];
    return cell;
}

- (void)showError:(NSString *)message {
    [YKPopup showIn:self.view theme:self.theme title:message message:nil actions:@[]
        selected:-1 destructive:NO completion:nil];
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)index {
    [table deselectRowAtIndexPath:index animated:YES];
    NSDictionary *row = [_rows objectAtIndex:index.row];
    NSString *key = [row objectForKey:@"key"];
    if (key) {
        Item *item = [_downloads itemForKey:key];
        if (!item)
            return;
        BOOL paused = item->IsPaused();
        YKDownloads *downloads = _downloads;
        YKDownloadPopup *popup = [YKDownloadPopup showIn:self.view theme:self.theme
            title:[row objectForKey:@"name"] message:DownloadDetail(item)
            actions:@[paused ? YKText(@"Resume") : YKText(@"Pause"), YKText(@"Stop")]
            selected:-1 destructive:NO completion:^(NSInteger choice) {
                Item *current = [downloads itemForKey:key];
                if (!current)
                    return;
                if (choice == 1)
                    current->Cancel(true);
                else if (choice == 0 && current->IsPaused())
                    current->Resume(true);
                else if (choice == 0)
                    current->Pause();
            }];
        [popup follow:key downloads:downloads];
        return;
    }
    NSString *path = [row objectForKey:@"path"];
    NSURL *file = [NSURL fileURLWithPath:path];
    NSString *ext = path.pathExtension.lowercaseString;
    BOOL package = [ext isEqualToString:@"deb"] || [ext isEqualToString:@"ipa"];
    CGRect anchor = [table rectForRowAtIndexPath:index];
    if (package && [[UIApplication sharedApplication] canOpenURL:[NSURL URLWithString:@"filza://view/"]]) {
        // iOS 7 crashes tearing down the Quick Look share collection after handing a package to Filza
        [YKPopup showIn:self.view theme:self.theme title:path.lastPathComponent message:nil
            actions:@[YKText(@"Open in Filza"), YKText(@"Other apps")] selected:-1 destructive:NO
            completion:^(NSInteger choice) {
                if (choice == 0) {
                    NSString *escaped = [(NSString *)CFURLCopyPath((CFURLRef)file) autorelease];
                    NSURL *target = escaped.length ? [NSURL URLWithString:[@"filza://view" stringByAppendingString:escaped]] : nil;
                    if (!target || ![[UIApplication sharedApplication] openURL:target])
                        [self showError:YKText(@"Could not open file")];
                } else if (choice == 1) {
                    [self openFile:file anchor:anchor preview:NO];
                }
            }];
        return;
    }
    [self openFile:file anchor:anchor preview:!package];
}

- (void)openFile:(NSURL *)file anchor:(CGRect)anchor preview:(BOOL)preview {
    _document.delegate = nil;
    [_document release];
    _document = [[UIDocumentInteractionController interactionControllerWithURL:file] retain];
    _document.delegate = self;
    CGRect visible = CGRectIntersection(anchor, self.tableView.bounds);
    if (CGRectIsEmpty(visible))
        visible = CGRectMake(CGRectGetMidX(self.tableView.bounds), CGRectGetMidY(self.tableView.bounds), 1, 1);
    if (preview) {
        if ([_document presentPreviewAnimated:YES] ||
            [_document presentOptionsMenuFromRect:visible inView:self.tableView animated:YES])
            return;
    } else if ([_document presentOpenInMenuFromRect:visible inView:self.tableView animated:YES]) {
        return;
    }
    [self showError:YKText(@"Could not open file")];
}

- (UIViewController *)documentInteractionControllerViewControllerForPreview:(UIDocumentInteractionController *)document {
    return self;
}

- (BOOL)tableView:(UITableView *)table canEditRowAtIndexPath:(NSIndexPath *)index {
    return [[_rows objectAtIndex:index.row] objectForKey:@"path"] != nil;
}

- (void)tableView:(UITableView *)table commitEditingStyle:(UITableViewCellEditingStyle)style
    forRowAtIndexPath:(NSIndexPath *)index {
    if (style != UITableViewCellEditingStyleDelete)
        return;
    NSDictionary *row = [_rows objectAtIndex:index.row];
    NSString *path = [row objectForKey:@"path"];
    [YKPopup showIn:self.view theme:self.theme title:[row objectForKey:@"name"] message:nil
        actions:@[YKText(@"Delete file")] selected:-1 destructive:YES completion:^(NSInteger choice) {
            if (choice != 0)
                return;
            NSFileManager *manager = [NSFileManager defaultManager];
            NSDictionary *attributes = [manager attributesOfItemAtPath:path error:NULL];
            if (![attributes.fileType isEqualToString:NSFileTypeRegular] ||
                ![manager removeItemAtPath:path error:NULL])
                [self showError:YKText(@"Could not delete file")];
            [self readFiles];
        }];
}

@end
