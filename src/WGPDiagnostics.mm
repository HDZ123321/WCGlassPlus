#import "WGPDiagnostics.h"
#import "WGPCommon.h"
#import "WGPSystemTools.h"
#import <mach-o/dyld.h>
#import <dlfcn.h>
#import <objc/runtime.h>

static NSString * const kWGPCrashCounterKey = @"wgp_launch_crash_counter";
static NSString * const kWGPLaunchPendingKey = @"wgp_launch_in_progress";
static BOOL gSafeModeTriggered = NO;

@implementation WGPInjectedPluginInfo
@end

@implementation WGPHookAuditItem
@end

@implementation WGPDiagnostics

+ (void)beginLaunchWatchdog {
    if (![WGPCommon boolForKey:kWGPPrefSafeModeEnabled defaultValue:YES]) return;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    BOOL prevUnfinished = [ud boolForKey:kWGPLaunchPendingKey];
    NSInteger count = [ud integerForKey:kWGPCrashCounterKey];
    if (prevUnfinished) {
        count += 1;
        [ud setInteger:count forKey:kWGPCrashCounterKey];
    }
    [ud setBool:YES forKey:kWGPLaunchPendingKey];
    [ud synchronize];

    if (count >= 2) {
        gSafeModeTriggered = YES;
    }

    // Auto-mark stable 8 seconds after launch if app stays alive
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self markLaunchStable];
    });
}

+ (void)markLaunchStable {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setBool:NO forKey:kWGPLaunchPendingKey];
    if (!gSafeModeTriggered) {
        [ud setInteger:0 forKey:kWGPCrashCounterKey];
    }
    [ud synchronize];
}

+ (BOOL)didTriggerSafeModeThisLaunch {
    return gSafeModeTriggered;
}

+ (NSInteger)consecutiveCrashCount {
    return [[NSUserDefaults standardUserDefaults] integerForKey:kWGPCrashCounterKey];
}

+ (void)resetCrashCounter {
    gSafeModeTriggered = NO;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setInteger:0 forKey:kWGPCrashCounterKey];
    [ud setBool:NO forKey:kWGPLaunchPendingKey];
    [ud synchronize];
}

+ (NSArray<WGPInjectedPluginInfo *> *)loadedThirdPartyDylibs {
    NSMutableArray<WGPInjectedPluginInfo *> *list = [NSMutableArray array];
    uint32_t count = _dyld_image_count();
    NSString *appBundlePath = [NSBundle mainBundle].bundlePath;
    for (uint32_t i = 0; i < count; i++) {
        const char *cname = _dyld_get_image_name(i);
        if (!cname) continue;
        NSString *path = [NSString stringWithUTF8String:cname];
        if (!path) continue;
        // Skip system libraries and main WeChat executable / official frameworks
        if ([path hasPrefix:@"/System/"] || [path hasPrefix:@"/usr/lib/"] || [path hasPrefix:@"/Developer/"]) {
            continue;
        }
        NSString *base = path.lastPathComponent;
        if ([base isEqualToString:@"WeChat"]) continue;
        // Include Frameworks/*.dylib injected by sideloaders & /var/jb or /Library tweaks
        BOOL isDylib = [base hasSuffix:@".dylib"] || [path containsString:@"DynamicLibraries"] || [path containsString:@"CydiaSubstrate"] || [path containsString:@"ellekit"];
        if (!isDylib) continue;
        // Filter out official WeChat embedded frameworks if obvious
        if ([path hasPrefix:appBundlePath] && ([base hasPrefix:@"mars"] || [base hasPrefix:@"matrix"] || [base hasPrefix:@"ProtobufLite"] || [base hasPrefix:@"MMCommon"] || [base hasPrefix:@"WCDB"])) {
            continue;
        }
        WGPInjectedPluginInfo *info = [[WGPInjectedPluginInfo alloc] init];
        info.name = base;
        info.path = path;
        info.isWCGlassCore = [base isEqualToString:@"WCGlass.dylib"];
        info.isWCGlassXiuTu = [base isEqualToString:@"WCGlassXiuTu.dylib"];
        [list addObject:info];
    }
    return list;
}

+ (BOOL)isWCGlassLoaded {
    for (WGPInjectedPluginInfo *p in [self loadedThirdPartyDylibs]) {
        if (p.isWCGlassCore) return YES;
    }
    return NO;
}

+ (BOOL)isWCGlassXiuTuPresentOnDiskOrLoaded {
    for (WGPInjectedPluginInfo *p in [self loadedThirdPartyDylibs]) {
        if (p.isWCGlassXiuTu) return YES;
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *fwPath = [[NSBundle mainBundle].privateFrameworksPath stringByAppendingPathComponent:@"WCGlassXiuTu.dylib"];
    NSArray<NSString *> *candidates = @[
        fwPath ?: @"",
        @"/var/jb/Library/Application Support/WCGlass/WCGlassXiuTu.dylib",
        @"/Library/Application Support/WCGlass/WCGlassXiuTu.dylib"
    ];
    for (NSString *c in candidates) {
        if (c.length > 0 && [fm fileExistsAtPath:c]) return YES;
    }
    return NO;
}

+ (NSArray<WGPHookAuditItem *> *)auditCriticalWeChatHooks {
    NSArray<NSArray<NSString *> *> *targets = @[
        @[@"NewMainFrameViewController", @"viewDidLoad"],
        @[@"NewMainFrameViewController", @"viewWillAppear:"],
        @[@"BaseMsgContentViewController", @"viewDidLoad"],
        @[@"BaseMsgContentViewController", @"viewWillLayoutSubviews"],
        @[@"MMInputToolView", @"layoutSubviews"],
        @[@"MMTabBarController", @"viewDidLayoutSubviews"],
        @[@"CommonMessageCellView", @"updateBgImageView:"],
        @[@"CMessageMgr", @"AsyncOnAddMsg:MsgWrap:"]
    ];
    NSMutableArray<WGPHookAuditItem *> *items = [NSMutableArray array];
    for (NSArray<NSString *> *pair in targets) {
        Class cls = objc_getClass(pair[0].UTF8String);
        if (!cls) continue;
        SEL sel = NSSelectorFromString(pair[1]);
        Method m = class_getInstanceMethod(cls, sel);
        if (!m) continue;
        IMP imp = method_getImplementation(m);
        Dl_info dli;
        NSString *owner = @"未知";
        BOOL thirdParty = NO;
        if (dladdr((const void *)imp, &dli) && dli.dli_fname) {
            NSString *p = [NSString stringWithUTF8String:dli.dli_fname];
            owner = p.lastPathComponent;
            if (![owner isEqualToString:@"WeChat"] && ![p hasPrefix:@"/System/"]) {
                thirdParty = YES;
            }
        }
        WGPHookAuditItem *it = [[WGPHookAuditItem alloc] init];
        it.targetClass = pair[0];
        it.selectorName = pair[1];
        it.ownerImage = owner;
        it.isHookedByThirdParty = thirdParty;
        [items addObject:it];
    }
    return items;
}

+ (NSString *)generateFullDiagnosticReport {
    NSMutableString *sb = [NSMutableString string];
    NSString *appVer = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?";
    [sb appendFormat:@"=== WCGlass Plus %@ 运行诊断报告 ===\n", kWGPVersion];
    [sb appendFormat:@"微信版本: %@ | iOS: %@\n", appVer, [UIDevice currentDevice].systemVersion];
    [sb appendFormat:@"内存占用: %.1f MB | 热状态: %@ | 低电量: %@\n",
        [WGPCommon currentMemoryFootprintMB],
        [WGPCommon thermalStateLabel],
        [WGPCommon isLowPowerMode] ? @"开" : @"关"];
    [sb appendFormat:@"WCGlass.dylib: %@ | 修图扩展 WCGlassXiuTu.dylib: %@\n",
        [self isWCGlassLoaded] ? @"已加载" : @"未检测到",
        [self isWCGlassXiuTuPresentOnDiskOrLoaded] ? @"就绪" : @"缺失 (请随主插件一同注入)"];
    [sb appendFormat:@"自签证书状态: %@\n\n", [WGPSystemTools certificateShortBadgeText]];

    NSArray<NSString *> *risks = [WGPSystemTools analyzeMultiPluginConflictRisks];
    [sb appendString:@"--- 多插件冲突雷达 ---\n"];
    for (NSString *r in risks) {
        [sb appendFormat:@"• %@\n", r];
    }
    [sb appendString:@"\n"];

    NSArray<WGPInjectedPluginInfo *> *plugins = [self loadedThirdPartyDylibs];
    [sb appendFormat:@"--- 同进程第三方插件 (%lu) ---\n", (unsigned long)plugins.count];
    for (WGPInjectedPluginInfo *p in plugins) {
        [sb appendFormat:@"• %@\n  %@\n", p.name, p.path];
    }

    NSArray<WGPHookAuditItem *> *hooks = [self auditCriticalWeChatHooks];
    [sb appendFormat:@"\n--- 核心微信 Hook 归属审计 (%lu) ---\n", (unsigned long)hooks.count];
    for (WGPHookAuditItem *h in hooks) {
        [sb appendFormat:@"• -[%@ %@] -> %@%@\n",
            h.targetClass, h.selectorName, h.ownerImage,
            h.isHookedByThirdParty ? @" [已接管]" : @" [原生]"];
    }
    return sb;
}

@end
