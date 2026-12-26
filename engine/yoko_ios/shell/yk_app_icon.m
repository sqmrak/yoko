#import "yoko_ios/shell/yk_app_icon.h"

#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <dispatch/dispatch.h>
#include <string.h>

#include <errno.h>
#include <fcntl.h>
#include <spawn.h>
#include <sys/stat.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>
#include "yoko_ios/core/yk_icon_environment.h"

// the app is an executable, so the environment is a symbol it links against, the sdk headers do not declare it
extern char **environ;

static NSString *const YKIconErrorDomain = @"YKAppIcon";
// the name of the chosen icon sits in the plist beside the files it chose, so the two cannot disagree
static NSString *const YKIconNameKey = @"YokoIconName";
// the icon entries of the packaged plist, saved before the first rewrite so the icon of the app can come back
static NSString *const YKIconOriginalKey = @"YokoOriginalIcons";
// the folder of the bundle that keeps the icon files of the app itself, for the installs that overwrite them
static NSString *const YKOriginalIconsFolder = @"yoko-original-icons";
// the choice apart from the bundle: the name of the alternate icon, or an empty string for the icon of the app
static NSString *const YKIconChoiceKey = @"yoko.icon";

static BOOL YKNativeIconsSupported(void) {
    UIApplication *application = [UIApplication sharedApplication];
    SEL supports = NSSelectorFromString(@"supportsAlternateIcons");
    SEL set = NSSelectorFromString(@"setAlternateIconName:completionHandler:");
    if (![application respondsToSelector:supports] || ![application respondsToSelector:set])
        return NO;
    return ((BOOL (*)(id, SEL))(void *)objc_msgSend)(application, supports);
}

static NSString *YKBundlePlistPath(void) {
    return [[[NSBundle mainBundle] bundlePath] stringByAppendingPathComponent:@"Info.plist"];
}

// the plist is replaced by a new file, which needs the folder. access() does not see what the sandbox denies: a
// bundle installed by the system lets access() say yes while the write fails with permErr (-54) on ios 6, so the
// folder is tried with a real file once per run
static BOOL YKBundleWritable(void) {
    static BOOL writable;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *bundle = [[NSBundle mainBundle] bundlePath];
        if (access([bundle fileSystemRepresentation], W_OK) != 0 || access([YKBundlePlistPath() fileSystemRepresentation], W_OK) != 0)
            return;
        NSString *probe = [bundle stringByAppendingPathComponent:@".yoko-write-probe"];
        int fd = open([probe fileSystemRepresentation], O_WRONLY | O_CREAT | O_EXCL, 0644);
        if (fd < 0)
            return;
        close(fd);
        writable = unlink([probe fileSystemRepresentation]) == 0;
    });
    return writable;
}

static const char *YKKillallPath(void) {
    if (access("/usr/bin/killall", X_OK) == 0)
        return "/usr/bin/killall";
    if (access("/bin/killall", X_OK) == 0)
        return "/bin/killall";
    return NULL;
}

BOOL YKAppIconCanRewrite(void) {
    return YKBundleWritable() && access("/usr/bin/uicache", X_OK) == 0 && YKKillallPath() != NULL;
}

static dispatch_queue_t YKIconQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("yoko.icon", DISPATCH_QUEUE_SERIAL); });
    return queue;
}

YKAppIconMode YKAppIconCurrentMode(void) {
    if ([YKAlternateIconNames() count] == 0)
        return YKAppIconUnavailable;
    NSDictionary *plist = [NSDictionary dictionaryWithContentsOfFile:YKBundlePlistPath()];
    if ([plist objectForKey:YKIconOriginalKey] && YKAppIconCanRewrite())
        return YKAppIconRewrite;
    if (YKNativeIconsSupported())
        return YKAppIconNative;
    return YKAppIconCanRewrite() ? YKAppIconRewrite : YKAppIconUnavailable;
}

static NSError *YKIconFailure(NSInteger code, NSString *reason);

// the step and errno go in the error with the path, owners and modes: a refused write does not say which of them refused it
static NSError *YKIconWriteFailure(NSString *path, const char *step, int code) {
    struct stat info;
    NSString *folder = [path stringByDeletingLastPathComponent];
    NSString *state = stat([path fileSystemRepresentation], &info) == 0
        ? [NSString stringWithFormat:@"file uid %u mode %o", (unsigned)info.st_uid, (unsigned)info.st_mode & 0777]
        : @"file absent";
    NSString *folderState = stat([folder fileSystemRepresentation], &info) == 0
        ? [NSString stringWithFormat:@"folder uid %u mode %o", (unsigned)info.st_uid, (unsigned)info.st_mode & 0777]
        : @"folder absent";
    NSString *text = [NSString stringWithFormat:@"%@ was not written, %s failed: %s (%d) (%@, %@, process uid %u)", [path lastPathComponent], step, strerror(code), code,
        state, folderState, (unsigned)getuid()];
    NSLog(@"yoko: icon: %@", text);
    return YKIconFailure(code, text);
}

// replaces a file with a new one made beside it. NSDataWritingAtomic does the same but also gives the new file the owner of the old
// one, and a plist installed by root in a folder of mobile fails that fchown on ios 6 with Cocoa error 513 (NSFileWriteNoPermissionError)
// although the folder accepts the write. here the new file belongs to the process, which is all the rename needs
static NSError *YKReplaceFile(NSData *data, NSString *path) {
    struct stat old;
    mode_t mode = stat([path fileSystemRepresentation], &old) == 0 ? (old.st_mode & 0777) : 0644;
    NSString *temporary = [path stringByAppendingString:@".yoko-new"];
    const char *name = [temporary fileSystemRepresentation];
    unlink(name);
    int fd = open(name, O_WRONLY | O_CREAT | O_EXCL, 0600);
    if (fd < 0)
        return YKIconWriteFailure(path, "open", errno);
    const uint8_t *bytes = [data bytes];
    size_t done = 0, total = [data length];
    while (done < total) {
        ssize_t n = write(fd, bytes + done, total - done);
        if (n < 0 && errno == EINTR)
            continue;
        if (n <= 0) {
            int code = n < 0 ? errno : EIO;
            close(fd);
            unlink(name);
            return YKIconWriteFailure(path, "write", code);
        }
        done += (size_t)n;
    }
    if (fchmod(fd, mode) != 0 || fsync(fd) != 0) {
        int code = errno;
        close(fd);
        unlink(name);
        return YKIconWriteFailure(path, "fchmod or fsync", code);
    }
    if (close(fd) != 0) {
        int code = errno;
        unlink(name);
        return YKIconWriteFailure(path, "close", code);
    }
    if (rename(name, [path fileSystemRepresentation]) != 0) {
        int code = errno;
        unlink(name);
        return YKIconWriteFailure(path, "rename", code);
    }
    return nil;
}

static NSError *YKIconFailure(NSInteger code, NSString *reason) {
    return [NSError errorWithDomain:YKIconErrorDomain code:code userInfo:[NSDictionary dictionaryWithObject:reason forKey:NSLocalizedDescriptionKey]];
}

// runs a program with an argument vector and waits for it, nil when it exited with status 0
static NSError *YKRunProgram(const char *path, char *const argv[], BOOL mobileHome) {
    pid_t pid = 0;
    char **environment = environ;
    if (mobileHome) {
        size_t count = 0;
        while (count < 4096 && environ[count])
            ++count;
        if (count == 4096)
            return YKIconFailure(8, @"the environment is too large for uicache");
        environment = calloc(count + 3, sizeof(*environment));
        if (!environment)
            return YKIconFailure(ENOMEM, @"the uicache environment could not be allocated");
        if (!yk_icon_cache_environment(environ, environment, count + 3)) {
            free(environment);
            return YKIconFailure(8, @"the uicache environment could not be prepared");
        }
    }
    int started = posix_spawn(&pid, path, NULL, NULL, argv, environment);
    if (mobileHome)
        free(environment);
    if (started != 0)
        return YKIconFailure(started, [NSString stringWithFormat:@"%s did not start (%d)", path, started]);
    int status = 0;
    while (waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR)
            return YKIconFailure(errno, [NSString stringWithFormat:@"%s was not waited for (%d)", path, errno]);
    }
    if (WIFEXITED(status) && WEXITSTATUS(status) == 0)
        return nil;
    return YKIconFailure(status, [NSString stringWithFormat:@"%s ended with status %d", path, status]);
}

// the home screen reads icons from its own cache of the app, which only uicache fills again, and SpringBoard shows
// the new icon after it starts again
static NSError *YKRefreshHomeScreen(void) {
    char *cache[] = {"uicache", NULL};
    char *restart[] = {"killall", "SpringBoard", NULL};
    NSError *error = YKRunProgram("/usr/bin/uicache", cache, YES);
    if (error)
        return error;
    const char *killall = YKKillallPath();
    return killall ? YKRunProgram(killall, restart, NO) : YKIconFailure(4, @"SpringBoard cannot be restarted");
}

// the icon entries a plist keeps: the iphone and ipad dictionaries and the flat lists of the oldest systems
static NSArray *YKIconEntryKeys(void) {
    return [NSArray arrayWithObjects:@"CFBundleIcons", @"CFBundleIcons~ipad", @"CFBundleIconFiles", @"CFBundleIconFiles~ipad", nil];
}

static id YKDeepCopy(id plist) {
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:plist format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    return data ? [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListMutableContainers format:NULL error:NULL] : nil;
}

static NSMutableDictionary *YKReadBundlePlist(NSError **error) {
    NSData *data = [NSData dataWithContentsOfFile:YKBundlePlistPath()];
    NSMutableDictionary *plist = data ? [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListMutableContainers format:NULL error:error] : nil;
    return [plist isKindOfClass:[NSMutableDictionary class]] ? plist : nil;
}

static NSError *YKWriteBundlePlist(NSDictionary *plist) {
    NSError *error = nil;
    NSData *out = [NSPropertyListSerialization dataWithPropertyList:plist format:NSPropertyListXMLFormat_v1_0 options:0 error:&error];
    if (!out)
        return error ? error : YKIconFailure(2, @"the Info.plist could not be made");
    return YKReplaceFile(out, YKBundlePlistPath());
}

// the plist with the primary icon of every entry swapped for the files of the named alternate icon, or put back as
// the package had it for nil
static NSError *YKRewriteIconPlist(NSString *name) {
    NSError *error = nil;
    NSMutableDictionary *plist = YKReadBundlePlist(&error);
    if (!plist)
        return error ? error : YKIconFailure(1, @"the Info.plist could not be read");
    if (![plist objectForKey:YKIconOriginalKey]) {
        NSMutableDictionary *saved = [NSMutableDictionary dictionary];
        for (NSString *key in YKIconEntryKeys()) {
            id entry = [plist objectForKey:key];
            id copy = entry ? YKDeepCopy(entry) : nil;
            if (copy)
                [saved setObject:copy forKey:key];
        }
        // ios 5 reads the pre-rendered flag of the flat file list from the top of the plist, so it is kept with the rest
        if ([plist objectForKey:@"UIPrerenderedIcon"])
            [saved setObject:[plist objectForKey:@"UIPrerenderedIcon"] forKey:@"UIPrerenderedIcon"];
        [plist setObject:saved forKey:YKIconOriginalKey];
    }
    NSMutableDictionary *original = [plist objectForKey:YKIconOriginalKey];
    if (!name && [original objectForKey:@"UIPrerenderedIcon"])
        [plist setObject:[original objectForKey:@"UIPrerenderedIcon"] forKey:@"UIPrerenderedIcon"];
    for (NSString *key in YKIconEntryKeys()) {
        id saved = [original objectForKey:key];
        if (!saved)
            continue;
        if (!name) {
            // a copy, because the alternate icons of the dictionary entries must stay in the plist whole
            id copy = YKDeepCopy(saved);
            if (copy)
                [plist setObject:copy forKey:key];
            continue;
        }
        BOOL flat = [saved isKindOfClass:[NSArray class]];
        NSDictionary *source = flat ? [original objectForKey:[key hasSuffix:@"~ipad"] ? @"CFBundleIcons~ipad" : @"CFBundleIcons"] : saved;
        NSDictionary *alternates = [source isKindOfClass:[NSDictionary class]] ? [source objectForKey:@"CFBundleAlternateIcons"] : nil;
        NSDictionary *icon = [alternates objectForKey:name];
        NSArray *files = [icon objectForKey:@"CFBundleIconFiles"];
        // an entry without files for this alternate keeps its primary icon
        if (![files count])
            continue;
        if (flat) {
            [plist setObject:files forKey:key];
            id flatFlag = [icon objectForKey:@"UIPrerenderedIcon"];
            if (flatFlag)
                [plist setObject:flatFlag forKey:@"UIPrerenderedIcon"];
            continue;
        }
        NSMutableDictionary *primary = [[plist objectForKey:key] objectForKey:@"CFBundlePrimaryIcon"];
        [primary setObject:files forKey:@"CFBundleIconFiles"];
        id prerendered = [icon objectForKey:@"UIPrerenderedIcon"];
        if (prerendered)
            [primary setObject:prerendered forKey:@"UIPrerenderedIcon"];
    }
    if (name)
        [plist setObject:name forKey:YKIconNameKey];
    else
        [plist removeObjectForKey:YKIconNameKey];
    return YKWriteBundlePlist(plist);
}

NSString *YKAlternateIconName(void) {
    if (YKAppIconCurrentMode() == YKAppIconNative) {
        SEL current = NSSelectorFromString(@"alternateIconName");
        UIApplication *application = [UIApplication sharedApplication];
        if (![application respondsToSelector:current])
            return nil;
        return ((NSString *(*)(id, SEL))(void *)objc_msgSend)(application, current);
    }
    // the file, not the dictionary the bundle loaded at launch, which does not change until the app starts again
    NSDictionary *plist = [NSDictionary dictionaryWithContentsOfFile:YKBundlePlistPath()];
    NSString *name = [plist objectForKey:YKIconNameKey];
    return [name isKindOfClass:[NSString class]] ? name : nil;
}

static void YKKeepIconChoice(NSString *name) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:name ? name : @"" forKey:YKIconChoiceKey];
    // SpringBoard starts again right after and takes the app with it, so the value is written out at once
    [defaults synchronize];
}

// an install from a user ipa on ios 7 and older: uicache rebuilds the entries of system apps but leaves the icon
// names of such an app in the installation cache, so the icon files themselves are written over the primary names
static BOOL YKUsesCachedUserIcons(void) {
    NSString *bundle = [[[NSBundle mainBundle] bundlePath] stringByResolvingSymlinksInPath];
    return ([bundle hasPrefix:@"/private/var/mobile/Applications/"] || [bundle hasPrefix:@"/var/mobile/Applications/"]) &&
        [[NSFileManager defaultManager] fileExistsAtPath:@"/var/mobile/Library/Caches/com.apple.mobile.installation.plist"];
}

static NSError *YKWriteUserIconFiles(NSString *name) {
    NSString *bundle = [[NSBundle mainBundle] bundlePath];
    NSString *originals = [bundle stringByAppendingPathComponent:YKOriginalIconsFolder];
    NSError *error = nil;
    NSArray *files = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:originals error:&error];
    if (![files count])
        return error ? error : YKIconFailure(9, @"the original app icons are missing");
    for (NSString *file in files) {
        if (![file hasPrefix:@"Icon"] || ![file hasSuffix:@".png"] || ![file.lastPathComponent isEqualToString:file])
            return YKIconFailure(9, @"invalid original icon name");
        NSString *source = [originals stringByAppendingPathComponent:file];
        if (name) {
            NSString *alternate = [name stringByAppendingString:[file substringFromIndex:4]];
            source = [bundle stringByAppendingPathComponent:alternate];
        }
        NSData *data = [NSData dataWithContentsOfFile:source options:0 error:&error];
        if (!data.length)
            return error ?: YKIconFailure(9, @"empty app icon");
        error = YKReplaceFile(data, [bundle stringByAppendingPathComponent:file]);
        if (error)
            return error;
    }
    return nil;
}

static NSError *YKRewriteSelectedIcon(NSString *name) {
    if (!YKUsesCachedUserIcons())
        return YKRewriteIconPlist(name);
    NSString *previous = [[YKAlternateIconName() copy] autorelease];
    NSData *previousPlist = [NSData dataWithContentsOfFile:YKBundlePlistPath()];
    if (!previousPlist)
        return YKIconFailure(1, @"the Info.plist could not be read");
    NSError *error = YKWriteUserIconFiles(name);
    if (!error) {
        // the plist keeps the packaged icon names here, only the name of the choice is added
        error = YKRewriteIconPlist(nil);
        if (!error && name) {
            NSMutableDictionary *plist = YKReadBundlePlist(&error);
            if (!plist)
                error = error ? error : YKIconFailure(1, @"the Info.plist could not be read");
            else {
                [plist setObject:name forKey:YKIconNameKey];
                error = YKWriteBundlePlist(plist);
            }
        }
    }
    if (error) {
        NSError *rollback = YKWriteUserIconFiles(previous);
        if (rollback)
            NSLog(@"yoko: the previous app icon files could not be restored: %@", rollback);
        NSError *plistError = YKReplaceFile(previousPlist, YKBundlePlistPath());
        if (plistError)
            NSLog(@"yoko: the previous app icon plist could not be restored: %@", plistError);
    }
    return error;
}

void YKAppIconRestore(void) {
    if (YKAppIconCurrentMode() != YKAppIconRewrite)
        return;
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSString *shown = YKAlternateIconName();
    id kept = [defaults objectForKey:YKIconChoiceKey];
    NSString *wanted = shown;
    if (![kept isKindOfClass:[NSString class]]) {
        if (shown)
            YKKeepIconChoice(shown);
    } else {
        wanted = [(NSString *)kept length] ? kept : nil;
        if (wanted && ![YKAlternateIconNames() containsObject:wanted]) {
            // an icon this version no longer has
            [defaults removeObjectForKey:YKIconChoiceKey];
            [defaults synchronize];
            wanted = shown;
        }
    }
    if (wanted == shown || [wanted isEqualToString:shown])
        return;
    NSString *chosen = [[wanted copy] autorelease];
    dispatch_async(YKIconQueue(), ^{
        @autoreleasepool {
            NSError *error = YKRewriteSelectedIcon(chosen);
            if (error) {
                NSLog(@"yoko: the chosen icon was not put back: %@", error);
                return;
            }
            // restoring after an upgrade must not restart SpringBoard at launch
            char *cache[] = {"uicache", NULL};
            error = YKRunProgram("/usr/bin/uicache", cache, YES);
            if (error)
                NSLog(@"yoko: the home screen did not read the icon again: %@", error);
        }
    });
}

static void YKFinishIcon(void (^done)(NSError *), NSError *error) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (done)
            done(error);
        [done release];
    });
}

void YKRewriteAppIcon(NSString *name, void (^completion)(NSError *)) {
    void (^done)(NSError *) = [completion copy];
    if (name && ![YKAlternateIconNames() containsObject:name]) {
        YKFinishIcon(done, YKIconFailure(7, @"the selected icon is absent from this app bundle"));
        return;
    }
    if (!YKAppIconCanRewrite()) {
        YKFinishIcon(done, YKIconFailure(4, @"the app bundle or the home screen cache cannot be updated"));
        return;
    }
    NSString *chosen = [[name copy] autorelease];
    NSString *previous = [[YKAlternateIconName() copy] autorelease];
    dispatch_async(YKIconQueue(), ^{
        @autoreleasepool {
            NSError *error = YKRewriteSelectedIcon(chosen);
            if (!error)
                YKKeepIconChoice(chosen);
            if (!error) {
                error = YKRefreshHomeScreen();
                if (error) {
                    NSError *rollback = YKRewriteSelectedIcon(previous);
                    if (rollback) {
                        NSLog(@"yoko: the previous icon could not be restored: %@", rollback);
                    } else {
                        YKKeepIconChoice(previous);
                        char *cache[] = {"uicache", NULL};
                        NSError *refresh = YKRunProgram("/usr/bin/uicache", cache, YES);
                        if (refresh)
                            NSLog(@"yoko: the restored icon cache was not refreshed: %@", refresh);
                    }
                }
            }
            YKFinishIcon(done, error);
        }
    });
}

void YKSetAlternateIcon(NSString *name, void (^completion)(NSError *)) {
    void (^done)(NSError *) = [completion copy];
    YKAppIconMode mode = YKAppIconCurrentMode();
    if (mode == YKAppIconRewrite) {
        [done release];
        YKRewriteAppIcon(name, completion);
        return;
    }
    if (mode != YKAppIconNative) {
        YKFinishIcon(done, YKIconFailure(4, @"this system cannot change the icon"));
        return;
    }
    UIApplication *application = [UIApplication sharedApplication];
    SEL set = NSSelectorFromString(@"setAlternateIconName:completionHandler:");
    ((void (*)(id, SEL, NSString *, void (^)(NSError *)))(void *)objc_msgSend)(application, set, name, ^(NSError *error) {
        if (!error)
            YKKeepIconChoice(name);
        YKFinishIcon(done, error);
    });
}

NSArray *YKAlternateIconNames(void) {
    NSDictionary *icons = [[[NSBundle mainBundle] infoDictionary] objectForKey:@"CFBundleIcons"];
    NSDictionary *alternates = [icons objectForKey:@"CFBundleAlternateIcons"];
    return [alternates objectForKey:@"Foxium"] ? @[@"Foxium"] : @[];
}
