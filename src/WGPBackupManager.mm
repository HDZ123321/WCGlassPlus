#import "WGPBackupManager.h"
#import "WGPCommon.h"
#import "WGPWeChatBridge.h"

static NSString * const kWGPPresetsDirName       = @"WCGlassPlus_Presets";
static NSString * const kWGPStealthSavedKey      = @"wgp_stealth_saved_snapshot_json";
static UIUserInterfaceStyle gLastAppliedStyle    = UIUserInterfaceStyleUnspecified;

@implementation WGPBackupManager

+ (instancetype)shared {
    static WGPBackupManager *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[WGPBackupManager alloc] init];
    });
    return inst;
}

- (NSString *)presetsDirectory {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [docs stringByAppendingPathComponent:kWGPPresetsDirName];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

- (BOOL)isWCGlassManagedKey:(NSString *)key {
    if ([key isEqualToString:kWGPStealthSavedKey]) return NO;
    return [key hasPrefix:@"xg_"] ||
           [key hasPrefix:@"wclg_"] ||
           [key hasPrefix:@"WCLG"] ||
           [key hasPrefix:@"FLG"] ||
           [key hasPrefix:@"wgp_bubble_"] ||
           [key hasPrefix:@"wgp_per_chat_"] ||
           [key hasPrefix:@"wgp_backdrop_"] ||
           [key hasPrefix:@"wgp_motion_"] ||
           [key hasPrefix:@"wgp_haptics_"] ||
           [key hasPrefix:@"wgp_input_bar_"];
}

- (id)jsonSafeValue:(id)val {
    if ([val isKindOfClass:[NSString class]] || [val isKindOfClass:[NSNumber class]]) {
        return val;
    }
    if ([val isKindOfClass:[NSData class]]) {
        return @{@"__wgp_type__": @"data", @"b64": [(NSData *)val base64EncodedStringWithOptions:0]};
    }
    if ([val isKindOfClass:[NSDate class]]) {
        return @{@"__wgp_type__": @"date", @"ts": @([(NSDate *)val timeIntervalSince1970])};
    }
    if ([val isKindOfClass:[NSArray class]]) {
        NSMutableArray *arr = [NSMutableArray array];
        for (id item in (NSArray *)val) {
            id s = [self jsonSafeValue:item];
            if (s) [arr addObject:s];
        }
        return arr;
    }
    if ([val isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        [(NSDictionary *)val enumerateKeysAndObjectsUsingBlock:^(id k, id obj, BOOL *stop) {
            if ([k isKindOfClass:[NSString class]]) {
                id s = [self jsonSafeValue:obj];
                if (s) d[k] = s;
            }
        }];
        return d;
    }
    return nil;
}

- (id)restoreValueFromJSON:(id)val {
    if ([val isKindOfClass:[NSDictionary class]]) {
        NSDictionary *d = (NSDictionary *)val;
        NSString *tag = d[@"__wgp_type__"];
        if ([tag isEqualToString:@"data"] && [d[@"b64"] isKindOfClass:[NSString class]]) {
            return [[NSData alloc] initWithBase64EncodedString:d[@"b64"] options:0];
        }
        if ([tag isEqualToString:@"date"] && [d[@"ts"] isKindOfClass:[NSNumber class]]) {
            return [NSDate dateWithTimeIntervalSince1970:[d[@"ts"] doubleValue]];
        }
        NSMutableDictionary *outD = [NSMutableDictionary dictionary];
        [d enumerateKeysAndObjectsUsingBlock:^(id k, id obj, BOOL *stop) {
            outD[k] = [self restoreValueFromJSON:obj];
        }];
        return outD;
    }
    if ([val isKindOfClass:[NSArray class]]) {
        NSMutableArray *outA = [NSMutableArray array];
        for (id it in (NSArray *)val) {
            [outA addObject:[self restoreValueFromJSON:it]];
        }
        return outA;
    }
    return val;
}

- (NSDictionary<NSString *, id> *)captureCurrentWCGlassSnapshot {
    NSDictionary<NSString *, id> *all = [[NSUserDefaults standardUserDefaults] dictionaryRepresentation];
    NSMutableDictionary<NSString *, id> *captured = [NSMutableDictionary dictionary];
    [all enumerateKeysAndObjectsUsingBlock:^(NSString *key, id obj, BOOL *stop) {
        if ([self isWCGlassManagedKey:key]) {
            id safe = [self jsonSafeValue:obj];
            if (safe) captured[key] = safe;
        }
    }];
    return @{
        @"format": @"WCGlassPlusBackup",
        @"version": kWGPVersion,
        @"timestamp": @((long long)[[NSDate date] timeIntervalSince1970]),
        @"count": @(captured.count),
        @"prefs": captured
    };
}

- (NSInteger)applyWCGlassSnapshot:(NSDictionary<NSString *, id> *)snapshot {
    NSDictionary *prefs = snapshot[@"prefs"];
    if (![prefs isKindOfClass:[NSDictionary class]]) return 0;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    __block NSInteger applied = 0;
    [prefs enumerateKeysAndObjectsUsingBlock:^(id key, id obj, BOOL *stop) {
        if ([key isKindOfClass:[NSString class]] && [self isWCGlassManagedKey:(NSString *)key]) {
            id restored = [self restoreValueFromJSON:obj];
            if (restored) {
                [ud setObject:restored forKey:(NSString *)key];
                applied++;
            }
        }
    }];
    [ud synchronize];
    [WGPWeChatBridge notifyWCGlassRefreshMirrors];
    return applied;
}

- (NSArray<NSString *> *)savedPresetNames {
    NSArray<NSString *> *files = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:[self presetsDirectory] error:nil];
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSString *f in files) {
        if ([f hasSuffix:@".wgpbackup"]) {
            [names addObject:[f stringByDeletingPathExtension]];
        }
    }
    [names sortUsingSelector:@selector(localizedStandardCompare:)];
    return names;
}

- (NSString *)pathForPresetNamed:(NSString *)name {
    NSString *safe = [[name componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/\\:?*\"<>|"]] componentsJoinedByString:@"_"];
    return [[self presetsDirectory] stringByAppendingPathComponent:[safe stringByAppendingString:@".wgpbackup"]];
}

- (BOOL)saveCurrentAsPresetNamed:(NSString *)name {
    if (name.length == 0) return NO;
    NSDictionary *snap = [self captureCurrentWCGlassSnapshot];
    NSData *json = [NSJSONSerialization dataWithJSONObject:snap options:NSJSONWritingPrettyPrinted error:nil];
    if (!json) return NO;
    return [json writeToFile:[self pathForPresetNamed:name] atomically:YES];
}

- (BOOL)applyPresetNamed:(NSString *)name {
    NSData *data = [NSData dataWithContentsOfFile:[self pathForPresetNamed:name]];
    if (!data) return NO;
    NSDictionary *snap = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![snap isKindOfClass:[NSDictionary class]]) return NO;
    return [self applyWCGlassSnapshot:snap] >= 0;
}

- (BOOL)deletePresetNamed:(NSString *)name {
    return [[NSFileManager defaultManager] removeItemAtPath:[self pathForPresetNamed:name] error:nil];
}

- (void)handleInterfaceStyleChange:(UIUserInterfaceStyle)style {
    if (![WGPCommon boolForKey:kWGPPrefAutoThemeSwitchEnabled defaultValue:NO]) return;
    if (style == UIUserInterfaceStyleUnspecified || style == gLastAppliedStyle) return;
    gLastAppliedStyle = style;

    NSString *presetName = (style == UIUserInterfaceStyleDark)
        ? [WGPCommon stringForKey:kWGPPrefDarkPresetName defaultValue:@""]
        : [WGPCommon stringForKey:kWGPPrefLightPresetName defaultValue:@""];
    if (presetName.length > 0) {
        if ([self applyPresetNamed:presetName]) {
            [WGPCommon showToast:[NSString stringWithFormat:@"已自动切换至%@预设「%@」",
                style == UIUserInterfaceStyleDark ? @"暗黑" : @"浅色", presetName]];
        }
    }
}

- (BOOL)isStealthModeActive {
    return [WGPCommon boolForKey:kWGPPrefStealthModeActive defaultValue:NO];
}

- (void)toggleStealthMode {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if (![self isStealthModeActive]) {
        // Save current WCGlass prefs before entering Stealth Mode
        NSDictionary *snap = [self captureCurrentWCGlassSnapshot];
        NSData *data = [NSJSONSerialization dataWithJSONObject:snap options:0 error:nil];
        if (data) {
            NSString *str = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            [ud setObject:str forKey:kWGPStealthSavedKey];
        }
        // Temporarily reset obvious visual customizations to clean native look
        NSDictionary<NSString *, id> *all = [ud dictionaryRepresentation];
        for (NSString *key in all.allKeys) {
            if ([key isEqualToString:@"xg_liquid_glass_enabled"]) continue;
            if ([self isWCGlassManagedKey:key]) {
                id v = all[key];
                if ([v isKindOfClass:[NSNumber class]] && ([key containsString:@"Enabled"] || [key containsString:@"enabled"] || [key containsString:@"Bubble"] || [key containsString:@"Flow"] || [key containsString:@"Card"])) {
                    [ud setBool:NO forKey:key];
                }
            }
        }
        [ud setBool:YES forKey:kWGPPrefStealthModeActive];
        [ud synchronize];
        [WGPWeChatBridge notifyWCGlassRefreshMirrors];
        [[NSNotificationCenter defaultCenter] postNotificationName:@"WGPPreferencesDidChange" object:nil];
        [WGPCommon hapticMedium];
        [WGPCommon showToast:@"已进入纯净伪装模式（原配置已安全暂存）"];
    } else {
        NSString *saved = [ud stringForKey:kWGPStealthSavedKey];
        if (saved.length > 0) {
            NSData *data = [saved dataUsingEncoding:NSUTF8StringEncoding];
            NSDictionary *snap = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([snap isKindOfClass:[NSDictionary class]]) {
                [self applyWCGlassSnapshot:snap];
            }
        }
        [ud setBool:NO forKey:kWGPPrefStealthModeActive];
        [ud removeObjectForKey:kWGPStealthSavedKey];
        [ud synchronize];
        [[NSNotificationCenter defaultCenter] postNotificationName:@"WGPPreferencesDidChange" object:nil];
        [WGPCommon hapticMedium];
        [WGPCommon showToast:@"已退出伪装，原美化配置已无损恢复"];
    }
}

- (void)applySafeModeFallback {
    [self saveCurrentAsPresetNamed:@"崩溃前自动保护快照"];
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSDictionary<NSString *, id> *all = [ud dictionaryRepresentation];
    for (NSString *key in all.allKeys) {
        if ([self isWCGlassManagedKey:key] && ([key containsString:@"Video"] || [key containsString:@"WebView"] || [key containsString:@"HTML"] || [key containsString:@"Flow"] || [key containsString:@"MiniPhone"])) {
            if ([all[key] isKindOfClass:[NSNumber class]]) {
                [ud setBool:NO forKey:key];
            }
        }
    }
    [ud synchronize];
    [WGPWeChatBridge notifyWCGlassRefreshMirrors];
}

- (nullable NSURL *)exportBackupFileToTemp {
    NSDictionary *snap = [self captureCurrentWCGlassSnapshot];
    NSData *json = [NSJSONSerialization dataWithJSONObject:snap options:NSJSONWritingPrettyPrinted error:nil];
    if (!json) return nil;
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"yyyyMMdd_HHmmss";
    NSString *fname = [NSString stringWithFormat:@"WCGlass_Backup_%@.wgpbackup", [df stringFromDate:[NSDate date]]];
    NSURL *url = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:fname]];
    return [json writeToURL:url atomically:YES] ? url : nil;
}

- (BOOL)importBackupFromURL:(NSURL *)fileURL error:(NSError * _Nullable * _Nullable)error {
    BOOL access = [fileURL startAccessingSecurityScopedResource];
    NSData *data = [NSData dataWithContentsOfURL:fileURL options:0 error:error];
    if (access) [fileURL stopAccessingSecurityScopedResource];
    if (!data) return NO;
    NSDictionary *snap = [NSJSONSerialization JSONObjectWithData:data options:0 error:error];
    if (![snap isKindOfClass:[NSDictionary class]] || ![snap[@"prefs"] isKindOfClass:[NSDictionary class]]) {
        if (error) {
            *error = [NSError errorWithDomain:@"WGP" code:-10 userInfo:@{NSLocalizedDescriptionKey: @"不是有效的 .wgpbackup 备份文件"}];
        }
        return NO;
    }
    [self applyWCGlassSnapshot:snap];
    return YES;
}

- (nullable NSMutableURLRequest *)webDAVRequestWithMethod:(NSString *)method errorMsg:(NSString * _Nullable * _Nullable)errMsg {
    NSString *urlStr = [[WGPCommon stringForKey:kWGPPrefWebDAVURL defaultValue:@""] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *user   = [WGPCommon stringForKey:kWGPPrefWebDAVUser defaultValue:@""];
    NSString *pass   = [WGPCommon stringForKey:kWGPPrefWebDAVPass defaultValue:@""];
    if (urlStr.length == 0) {
        if (errMsg) *errMsg = @"请先配置 WebDAV 地址（例如 https://dav.jianguoyun.com/dav/WCGlass/backup.wgpbackup）";
        return nil;
    }
    if (![urlStr hasSuffix:@".wgpbackup"] && ![urlStr hasSuffix:@".json"]) {
        if (![urlStr hasSuffix:@"/"]) urlStr = [urlStr stringByAppendingString:@"/"];
        urlStr = [urlStr stringByAppendingString:@"wcglass_latest.wgpbackup"];
    }
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) {
        if (errMsg) *errMsg = @"WebDAV URL 无效";
        return nil;
    }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = method;
    req.timeoutInterval = 30.0;
    if (user.length > 0 || pass.length > 0) {
        NSString *cred = [NSString stringWithFormat:@"%@:%@", user, pass];
        NSString *b64 = [[cred dataUsingEncoding:NSUTF8StringEncoding] base64EncodedStringWithOptions:0];
        [req setValue:[NSString stringWithFormat:@"Basic %@", b64] forHTTPHeaderField:@"Authorization"];
    }
    return req;
}

- (void)uploadBackupToWebDAVWithCompletion:(WGPBackupCompletion)completion {
    NSString *errMsg = nil;
    NSMutableURLRequest *req = [self webDAVRequestWithMethod:@"PUT" errorMsg:&errMsg];
    if (!req) {
        completion(NO, errMsg ?: @"配置错误");
        return;
    }
    NSDictionary *snap = [self captureCurrentWCGlassSnapshot];
    NSData *json = [NSJSONSerialization dataWithJSONObject:snap options:NSJSONWritingPrettyPrinted error:nil];
    req.HTTPBody = json;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];

    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData * _Nullable data, NSURLResponse * _Nullable response, NSError * _Nullable error) {
        if (error) {
            completion(NO, error.localizedDescription);
            return;
        }
        NSInteger code = ((NSHTTPURLResponse *)response).statusCode;
        if (code >= 200 && code < 300) {
            completion(YES, [NSString stringWithFormat:@"云端同步成功（共 %@ 项配置，HTTP %ld）", snap[@"count"], (long)code]);
        } else {
            completion(NO, [NSString stringWithFormat:@"WebDAV 上传失败（HTTP %ld），请确认目录已创建且账号密码正确", (long)code]);
        }
    }] resume];
}

- (void)restoreBackupFromWebDAVWithCompletion:(WGPBackupCompletion)completion {
    NSString *errMsg = nil;
    NSMutableURLRequest *req = [self webDAVRequestWithMethod:@"GET" errorMsg:&errMsg];
    if (!req) {
        completion(NO, errMsg ?: @"配置错误");
        return;
    }
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData * _Nullable data, NSURLResponse * _Nullable response, NSError * _Nullable error) {
        if (error) {
            completion(NO, error.localizedDescription);
            return;
        }
        NSInteger code = ((NSHTTPURLResponse *)response).statusCode;
        if (code < 200 || code >= 300 || data.length == 0) {
            completion(NO, [NSString stringWithFormat:@"WebDAV 拉取失败（HTTP %ld）", (long)code]);
            return;
        }
        NSDictionary *snap = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![snap isKindOfClass:[NSDictionary class]]) {
            completion(NO, @"云端文件格式错误");
            return;
        }
        NSInteger n = [self applyWCGlassSnapshot:snap];
        completion(YES, [NSString stringWithFormat:@"已从云端还原 %ld 项配置（部分底栏/输入框样式重启微信后生效）", (long)n]);
    }] resume];
}

@end
