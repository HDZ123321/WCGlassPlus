#import "WGPSystemTools.h"
#import "WGPCommon.h"
#import "WGPDiagnostics.h"
#import "WGPBubbleEngine.h"

@implementation WGPCertificateInfo
@end

@implementation WGPCacheBreakdown
@end

@implementation WGPSystemTools

#pragma mark - 1. embedded.mobileprovision Parser

+ (WGPCertificateInfo *)inspectEmbeddedCertificate {
    WGPCertificateInfo *info = [[WGPCertificateInfo alloc] init];
    info.profileName = @"未检出（越狱 / TrollStore）";
    info.teamName = @"-";
    info.teamID = @"-";

    NSString *path = [[NSBundle mainBundle] pathForResource:@"embedded" ofType:@"mobileprovision"];
    if (path.length == 0) return info;

    NSData *raw = [NSData dataWithContentsOfFile:path];
    if (raw.length < 64) return info;

    // Extract XML plist payload embedded inside PKCS#7 CMS envelope
    NSData *startTag = [@"<plist" dataUsingEncoding:NSASCIIStringEncoding];
    NSData *endTag   = [@"</plist>" dataUsingEncoding:NSASCIIStringEncoding];
    NSRange startR = [raw rangeOfData:startTag options:0 range:NSMakeRange(0, raw.length)];
    if (startR.location == NSNotFound) return info;
    NSRange endR = [raw rangeOfData:endTag options:0 range:NSMakeRange(startR.location, raw.length - startR.location)];
    if (endR.location == NSNotFound) return info;

    NSData *plistData = [raw subdataWithRange:NSMakeRange(startR.location, (endR.location + endR.length) - startR.location)];
    id obj = [NSPropertyListSerialization propertyListWithData:plistData options:NSPropertyListImmutable format:NULL error:nil];
    if (![obj isKindOfClass:[NSDictionary class]]) return info;

    NSDictionary *dict = (NSDictionary *)obj;
    info.found = YES;
    info.profileName = [dict[@"Name"] isKindOfClass:[NSString class]] ? dict[@"Name"] : @"自签描述文件";
    info.teamName = [dict[@"TeamName"] isKindOfClass:[NSString class]] ? dict[@"TeamName"] : @"-";
    NSArray *tids = dict[@"TeamIdentifier"];
    if ([tids isKindOfClass:[NSArray class]] && tids.count > 0) {
        info.teamID = [tids.firstObject description];
    }
    if ([dict[@"CreationDate"] isKindOfClass:[NSDate class]]) {
        info.creationDate = dict[@"CreationDate"];
    }
    if ([dict[@"ExpirationDate"] isKindOfClass:[NSDate class]]) {
        info.expirationDate = dict[@"ExpirationDate"];
        NSTimeInterval diff = [info.expirationDate timeIntervalSinceNow];
        if (diff <= 0) {
            info.isExpired = YES;
            info.remainingDays = 0;
            info.remainingHours = 0;
        } else {
            info.remainingDays = (NSInteger)(diff / 86400.0);
            info.remainingHours = (NSInteger)(fmod(diff, 86400.0) / 3600.0);
            NSInteger warnDays = [WGPCommon integerForKey:kWGPPrefCertExpiryWarnDays defaultValue:3];
            info.isExpiringSoon = (info.remainingDays <= warnDays);
        }
    }
    return info;
}

+ (NSString *)certificateShortBadgeText {
    WGPCertificateInfo *c = [self inspectEmbeddedCertificate];
    if (!c.found) return @"永久/无描述文件";
    if (c.isExpired) return @"证书已过期";
    if (c.remainingDays <= 0) return [NSString stringWithFormat:@"仅剩 %ld 小时", (long)c.remainingHours];
    return [NSString stringWithFormat:@"证书剩 %ld 天", (long)c.remainingDays];
}

+ (void)checkAndAlertExpiringCertificateOnLaunch {
    WGPCertificateInfo *c = [self inspectEmbeddedCertificate];
    if (!c.found || (!c.isExpiringSoon && !c.isExpired)) return;

    // Alert at most once per 12 hours
    NSString *key = @"wgp_last_cert_warn_ts";
    double lastTs = [[NSUserDefaults standardUserDefaults] doubleForKey:key];
    double now = [[NSDate date] timeIntervalSince1970];
    if (now - lastTs < 43200.0) return;
    [[NSUserDefaults standardUserDefaults] setDouble:now forKey:key];

    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"yyyy-MM-dd HH:mm";
    NSString *expStr = c.expirationDate ? [df stringFromDate:c.expirationDate] : @"即将到期";
    NSString *msg = [NSString stringWithFormat:@"当前自签证书「%@」剩余 %ld 天 %ld 小时（到期：%@），请尽快在 LCsign 中重签以免出门闪退。",
                     c.teamName, (long)c.remainingDays, (long)c.remainingHours, expStr];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"自签证书到期预警"
                                                              message:msg
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [WGPCommon presentViewControllerSafely:ac];
}

#pragma mark - 2. Safe Sandbox Cache Scanner & Cleaner (NEVER touches Documents / DB)

+ (unsigned long long)directorySizeAtPath:(NSString *)dirPath {
    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:dirPath isDirectory:&isDir] || !isDir) return 0;

    unsigned long long total = 0;
    NSDirectoryEnumerator<NSURL *> *en = [fm enumeratorAtURL:[NSURL fileURLWithPath:dirPath]
                                  includingPropertiesForKeys:@[NSURLFileSizeKey, NSURLIsRegularFileKey]
                                                     options:0
                                                errorHandler:nil];
    for (NSURL *u in en) {
        NSNumber *isFile = nil;
        [u getResourceValue:&isFile forKey:NSURLIsRegularFileKey error:nil];
        if (!isFile.boolValue) continue;
        NSNumber *sz = nil;
        [u getResourceValue:&sz forKey:NSURLFileSizeKey error:nil];
        total += sz.unsignedLongLongValue;
    }
    return total;
}

+ (void)scanCleanableCachesWithCompletion:(void (^)(WGPCacheBreakdown *result))completion {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        WGPCacheBreakdown *res = [[WGPCacheBreakdown alloc] init];
        NSString *tmpDir = NSTemporaryDirectory();
        NSString *cachesDir = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject ?: @"";
        NSString *libDir = NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES).firstObject ?: @"";
        NSString *wkDir = [libDir stringByAppendingPathComponent:@"WebKit"];

        res.tmpBytes = [self directorySizeAtPath:tmpDir];
        res.cachesBytes = [self directorySizeAtPath:cachesDir];
        res.webKitBytes = [self directorySizeAtPath:wkDir];
        res.totalCleanableBytes = res.tmpBytes + res.cachesBytes + res.webKitBytes;

        dispatch_async(dispatch_get_main_queue(), ^{
            completion(res);
        });
    });
}

+ (unsigned long long)safeCleanChildrenOfDirectory:(NSString *)dirPath skipPrefixes:(NSArray<NSString *> *)skips {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *items = [fm contentsOfDirectoryAtPath:dirPath error:nil];
    unsigned long long freed = 0;
    for (NSString *name in items) {
        BOOL skip = NO;
        for (NSString *p in skips) {
            if ([name.lowercaseString containsString:p.lowercaseString]) { skip = YES; break; }
        }
        if (skip) continue;
        NSString *full = [dirPath stringByAppendingPathComponent:name];
        NSDictionary *attr = [fm attributesOfItemAtPath:full error:nil];
        unsigned long long sz = [attr[NSFileType] isEqualToString:NSFileTypeDirectory]
            ? [self directorySizeAtPath:full]
            : [attr[NSFileSize] unsignedLongLongValue];
        if ([fm removeItemAtPath:full error:nil]) {
            freed += sz;
        }
    }
    return freed;
}

+ (void)cleanSafeCachesWithCompletion:(void (^)(unsigned long long freedBytes))completion {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        [[NSURLCache sharedURLCache] removeAllCachedResponses];
        [[WGPBubbleEngine shared] invalidateCachesAndBumpGeneration];

        NSString *tmpDir = NSTemporaryDirectory();
        NSString *cachesDir = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject ?: @"";
        NSString *libDir = NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES).firstObject ?: @"";
        NSString *wkDir = [libDir stringByAppendingPathComponent:@"WebKit/WebsiteData"];

        // Strictly never touch Documents / MMKV / WCDB / login sessions
        NSArray<NSString *> *safeSkips = @[@"mmkv", @"wcdb", @"sqlite", @"login", @"session", @"keychain", @"Snapshots"];
        unsigned long long freed = 0;
        freed += [self safeCleanChildrenOfDirectory:tmpDir skipPrefixes:safeSkips];
        freed += [self safeCleanChildrenOfDirectory:cachesDir skipPrefixes:safeSkips];
        if ([[NSFileManager defaultManager] fileExistsAtPath:wkDir]) {
            freed += [self safeCleanChildrenOfDirectory:wkDir skipPrefixes:safeSkips];
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            completion(freed);
        });
    });
}

+ (NSString *)formatByteCount:(unsigned long long)bytes {
    return [NSByteCountFormatter stringFromByteCount:(long long)bytes countStyle:NSByteCountFormatterCountStyleFile];
}

#pragma mark - 3. Multi-Plugin High-Risk Conflict Radar

+ (NSArray<NSString *> *)analyzeMultiPluginConflictRisks {
    NSMutableArray<NSString *> *risks = [NSMutableArray array];
    NSArray<WGPInjectedPluginInfo *> *plugins = [WGPDiagnostics loadedThirdPartyDylibs];
    NSMutableSet<NSString *> *names = [NSMutableSet set];
    for (WGPInjectedPluginInfo *p in plugins) {
        [names addObject:p.name.lowercaseString];
    }

    BOOL hasWCGlass = [WGPDiagnostics isWCGlassLoaded];
    BOOL hasWCRefine = NO, hasHBB = NO, hasEnhance = NO, hasThemeLab = NO;
    for (NSString *n in names) {
        if ([n containsString:@"wcrefine"]) hasWCRefine = YES;
        if ([n containsString:@"hbb"]) hasHBB = YES;
        if ([n containsString:@"enhance"]) hasEnhance = YES;
        if ([n containsString:@"themelab"]) hasThemeLab = YES;
    }

    if (hasWCGlass && ![WGPDiagnostics isWCGlassXiuTuPresentOnDiskOrLoaded]) {
        [risks addObject:@"[缺失模块] 检测到 WCGlass.dylib 但未找到 WCGlassXiuTu.dylib，修图模块将无法打开，请在 LCsign 中一并注入。"];
    }
    if ([WGPCommon boolForKey:kWGPPrefBubbleEnabled defaultValue:NO] && [WGPBubbleEngine isWCGlassNativeBubbleEnabled]) {
        [risks addObject:@"[气泡重叠] WCGlass 原生气泡开关与 WCGlassPlus 液态气泡引擎同时开启，建议在气泡工坊中一键关闭 WCGlass 原气泡。"];
    }
    if (hasWCGlass && hasWCRefine) {
        [risks addObject:@"[样式重叠风险] 同时加载了 WCGlass 与 WCRefine，两者均可能接管聊天气泡与底栏，请确保仅在一个插件内开启底栏/气泡美化。"];
    }
    if (hasWCGlass && hasThemeLab) {
        [risks addObject:@"[高危冲突] 同时加载了 WCGlass 与 ThemeLab，两者均深度接管主题与资源缓存，可能导致界面闪烁或内存暴涨。"];
    }
    if (hasHBB && hasEnhance) {
        [risks addObject:@"[功能重叠] 同时加载了 HBB 与 WeChatEnhance，请勿在两个插件中同时开启防撤回或自动抢红包功能。"];
    }
    if (risks.count == 0) {
        [risks addObject:@"[状态良好] 当前已加载插件组合未检出高危冲突项。"];
    }
    return risks;
}

@end
