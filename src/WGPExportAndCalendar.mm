#import "WGPExportAndCalendar.h"
#import "WGPCommon.h"
#import "WGPWeChatBridge.h"
#import "WGPAICopilot.h"
#import "WGPBubbleEngine.h"
#import <EventKit/EventKit.h>

@implementation WGPExportAndCalendar

+ (instancetype)shared {
    static WGPExportAndCalendar *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[WGPExportAndCalendar alloc] init];
    });
    return inst;
}

- (NSString *)exportsDirectory {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [docs stringByAppendingPathComponent:@"WCGlassPlus_Exports"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

#pragma mark - 1. Chat Export (Markdown / TXT / Liquid Glass Long Image)

- (void)presentExportMenuForChatVC:(nullable UIViewController *)chatVC {
    UIViewController *active = chatVC ?: [WGPWeChatBridge currentChatViewController];
    if (!active) {
        [WGPCommon showToast:@"请先进入任意微信单聊或群聊页面"];
        return;
    }
    NSString *title = [WGPWeChatBridge chatTitleForViewController:active];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"导出会话「%@」", title]
                                                              message:@"文件自动保存在 文件 App → 微信 → WCGlassPlus_Exports"
                                                       preferredStyle:UIAlertControllerStyleActionSheet];
    [ac addAction:[UIAlertAction actionWithTitle:@"导出为液态玻璃精美长图（最近 30 条）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [self exportChat:active asLongImageLimit:30];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"导出为 Markdown 文档（最近 120 条）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [self exportChat:active asMarkdown:YES limit:120];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"导出为纯文本 TXT（最近 200 条）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [self exportChat:active asMarkdown:NO limit:200];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [WGPCommon presentViewControllerSafely:ac];
}

- (NSString *)safeFileSlug:(NSString *)raw {
    NSString *s = [[raw componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/\\:?*\"<>| "]] componentsJoinedByString:@"_"];
    return s.length > 0 ? s : @"WeChat";
}

- (void)exportChat:(UIViewController *)chatVC asMarkdown:(BOOL)markdown limit:(NSInteger)limit {
    NSArray<WGPChatMessageItem *> *items = [WGPWeChatBridge recentMessagesInChatVC:chatVC limit:limit];
    if (items.count == 0) {
        [WGPCommon showToast:@"当前会话未提取到文本消息"];
        return;
    }
    NSString *title = [WGPWeChatBridge chatTitleForViewController:chatVC];
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"yyyy-MM-dd HH:mm";
    NSMutableString *sb = [NSMutableString string];

    if (markdown) {
        [sb appendFormat:@"# 微信会话归档：%@\n\n", title];
        [sb appendFormat:@"> 导出时间：%@  |  消息数：%lu  |  由 WCGlass Plus v%@ 生成\n\n---\n\n",
         [df stringFromDate:[NSDate date]], (unsigned long)items.count, kWGPVersion];
        for (WGPChatMessageItem *it in items) {
            NSString *ts = it.timestamp > 0 ? [df stringFromDate:[NSDate dateWithTimeIntervalSince1970:it.timestamp]] : @"";
            [sb appendFormat:@"**%@** `%@`\n\n%@\n\n", it.senderName, ts, it.content];
        }
    } else {
        [sb appendFormat:@"=== 微信会话归档：%@ (%lu 条) ===\n\n", title, (unsigned long)items.count];
        for (WGPChatMessageItem *it in items) {
            NSString *ts = it.timestamp > 0 ? [df stringFromDate:[NSDate dateWithTimeIntervalSince1970:it.timestamp]] : @"";
            [sb appendFormat:@"[%@ %@]\n%@\n\n", ts, it.senderName, it.content];
        }
    }

    NSDateFormatter *fdf = [[NSDateFormatter alloc] init];
    fdf.dateFormat = @"yyyyMMdd_HHmmss";
    NSString *fname = [NSString stringWithFormat:@"%@_%@.%@", [self safeFileSlug:title], [fdf stringFromDate:[NSDate date]], markdown ? @"md" : @"txt"];
    NSURL *url = [NSURL fileURLWithPath:[[self exportsDirectory] stringByAppendingPathComponent:fname]];
    if ([sb writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:nil]) {
        [WGPCommon hapticMedium];
        UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
        [WGPCommon presentViewControllerSafely:share];
        [WGPCommon showToast:[NSString stringWithFormat:@"已导出 %lu 条消息到 %@", (unsigned long)items.count, fname]];
    }
}

- (void)exportChat:(UIViewController *)chatVC asLongImageLimit:(NSInteger)limit {
    NSArray<WGPChatMessageItem *> *items = [WGPWeChatBridge recentMessagesInChatVC:chatVC limit:limit];
    if (items.count == 0) {
        [WGPCommon showToast:@"当前会话未提取到文本消息"];
        return;
    }

    NSString *title = [WGPWeChatBridge chatTitleForViewController:chatVC];
    CGFloat W = 400.0;
    CGFloat pad = 18.0;
    CGFloat maxBubbleW = W - pad * 2.0 - 54.0;
    UIFont *msgFont = [UIFont systemFontOfSize:14.5 weight:UIFontWeightRegular];
    UIFont *nameFont = [UIFont systemFontOfSize:11.0 weight:UIFontWeightMedium];

    // Pre-measure total height (cap at 4200pt so memory stays safe)
    NSMutableArray<NSValue *> *bubbleRects = [NSMutableArray array];
    NSMutableArray<WGPChatMessageItem *> *fittedItems = [NSMutableArray array];
    CGFloat curY = 74.0;

    for (WGPChatMessageItem *it in items) {
        CGRect textR = [it.content boundingRectWithSize:CGSizeMake(maxBubbleW - 26.0, 600.0)
                                                options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                                             attributes:@{NSFontAttributeName: msgFont}
                                                context:nil];
        CGFloat bw = MAX(56.0, MIN(maxBubbleW, ceil(textR.size.width) + 28.0));
        CGFloat bh = MAX(38.0, ceil(textR.size.height) + 18.0);
        CGFloat blockH = (it.isFromSelf ? 0.0 : 16.0) + bh + 12.0;
        if (curY + blockH > 4100.0) break;

        CGFloat bx = it.isFromSelf ? (W - pad - bw) : pad;
        CGFloat by = curY + (it.isFromSelf ? 0.0 : 16.0);
        [bubbleRects addObject:[NSValue valueWithCGRect:CGRectMake(bx, by, bw, bh)]];
        [fittedItems addObject:it];
        curY += blockH;
    }
    CGFloat totalH = curY + 46.0;

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 2.0;
    fmt.opaque = YES;
    UIImage *longImg = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(W, totalH) format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef cg = ctx.CGContext;
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[] = {
            0.91, 0.94, 0.99, 1.0,
            0.95, 0.92, 0.98, 1.0,
            0.89, 0.96, 0.96, 1.0
        };
        CGFloat locs[] = { 0.0, 0.5, 1.0 };
        CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, locs, 3);
        CGContextDrawLinearGradient(cg, g, CGPointZero, CGPointMake(W, totalH), 0);
        CGGradientRelease(g);
        CGColorSpaceRelease(cs);

        // Header glass pill
        UIBezierPath *hdr = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(pad, 16, W - pad * 2.0, 42) cornerRadius:21];
        [[UIColor colorWithWhite:1.0 alpha:0.78] setFill];
        [hdr fill];
        [[UIColor colorWithWhite:1.0 alpha:0.95] setStroke];
        hdr.lineWidth = 1.0;
        [hdr stroke];

        NSDictionary *titleAttr = @{
            NSFontAttributeName: [UIFont systemFontOfSize:15.5 weight:UIFontWeightBold],
            NSForegroundColorAttributeName: [UIColor colorWithWhite:0.12 alpha:1.0]
        };
        CGSize ts = [title sizeWithAttributes:titleAttr];
        [title drawAtPoint:CGPointMake((W - ts.width) * 0.5, 27) withAttributes:titleAttr];

        // Bubbles rendered with our native Liquid Glass engine
        WGPBubbleEngine *eng = [WGPBubbleEngine shared];
        for (NSUInteger i = 0; i < fittedItems.count; i++) {
            WGPChatMessageItem *it = fittedItems[i];
            CGRect br = [bubbleRects[i] CGRectValue];
            if (!it.isFromSelf) {
                [it.senderName drawAtPoint:CGPointMake(br.origin.x + 6, br.origin.y - 15)
                            withAttributes:@{NSFontAttributeName: nameFont, NSForegroundColorAttributeName: [UIColor colorWithWhite:0.35 alpha:0.9]}];
            }
            UIImage *bImg = [eng renderBubbleForSize:br.size isSender:it.isFromSelf isDark:NO isHighlighted:NO];
            [bImg drawInRect:br];

            CGRect textBox = CGRectInset(br, 14, 9);
            [it.content drawInRect:textBox withAttributes:@{
                NSFontAttributeName: msgFont,
                NSForegroundColorAttributeName: [UIColor colorWithWhite:0.10 alpha:0.95]
            }];
        }

        // Footer watermark
        NSString *foot = [NSString stringWithFormat:@"WCGlass Plus v%@ · Liquid Glass Archive (%lu msgs)", kWGPVersion, (unsigned long)fittedItems.count];
        NSDictionary *fAttr = @{NSFontAttributeName: [UIFont systemFontOfSize:11.0 weight:UIFontWeightMedium], NSForegroundColorAttributeName: [UIColor colorWithWhite:0.38 alpha:0.8]};
        CGSize fs = [foot sizeWithAttributes:fAttr];
        [foot drawAtPoint:CGPointMake((W - fs.width) * 0.5, totalH - 28) withAttributes:fAttr];
    }];

    if (!longImg) {
        [WGPCommon showToast:@"长图渲染失败"];
        return;
    }

    NSDateFormatter *fdf = [[NSDateFormatter alloc] init];
    fdf.dateFormat = @"yyyyMMdd_HHmmss";
    NSString *fname = [NSString stringWithFormat:@"%@_LongCard_%@.png", [self safeFileSlug:title], [fdf stringFromDate:[NSDate date]]];
    NSURL *url = [NSURL fileURLWithPath:[[self exportsDirectory] stringByAppendingPathComponent:fname]];
    [UIImagePNGRepresentation(longImg) writeToURL:url atomically:YES];

    [WGPCommon hapticMedium];
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[longImg] applicationActivities:nil];
    [WGPCommon presentViewControllerSafely:share];
    [WGPCommon showToast:[NSString stringWithFormat:@"已生成 %lu 条液态玻璃长图并备份至文件", (unsigned long)fittedItems.count]];
}

#pragma mark - 2. Local Todos Persistence

- (NSArray<NSDictionary<NSString *, id> *> *)savedTodos {
    NSArray *arr = [[NSUserDefaults standardUserDefaults] arrayForKey:kWGPPrefSavedTodos];
    return [arr isKindOfClass:[NSArray class]] ? arr : @[];
}

- (void)addLocalTodoTitle:(NSString *)title due:(nullable NSString *)due note:(nullable NSString *)note {
    if (title.length == 0) return;
    NSMutableArray *arr = [[self savedTodos] mutableCopy];
    [arr insertObject:@{
        @"title": title,
        @"due": due ?: @"",
        @"note": note ?: @"",
        @"done": @NO,
        @"created": @((long long)[[NSDate date] timeIntervalSince1970])
    } atIndex:0];
    [[NSUserDefaults standardUserDefaults] setObject:arr forKey:kWGPPrefSavedTodos];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (void)toggleTodoDoneAtIndex:(NSUInteger)idx {
    NSMutableArray *arr = [[self savedTodos] mutableCopy];
    if (idx >= arr.count) return;
    NSMutableDictionary *d = [arr[idx] mutableCopy];
    d[@"done"] = @(![d[@"done"] boolValue]);
    arr[idx] = d;
    [[NSUserDefaults standardUserDefaults] setObject:arr forKey:kWGPPrefSavedTodos];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (void)deleteTodoAtIndex:(NSUInteger)idx {
    NSMutableArray *arr = [[self savedTodos] mutableCopy];
    if (idx >= arr.count) return;
    [arr removeObjectAtIndex:idx];
    [[NSUserDefaults standardUserDefaults] setObject:arr forKey:kWGPPrefSavedTodos];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

#pragma mark - 3. Safe System Calendar / RFC 5545 .ics Export (Zero TCC Crash)

- (NSString *)escapeICS:(NSString *)s {
    NSString *out = [s stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"];
    out = [out stringByReplacingOccurrencesOfString:@"," withString:@"\\,"];
    out = [out stringByReplacingOccurrencesOfString:@";" withString:@"\\;"];
    out = [out stringByReplacingOccurrencesOfString:@"\n" withString:@"\\n"];
    return out;
}

- (void)shareICSForTitle:(NSString *)title startDate:(NSDate *)startDate location:(nullable NSString *)location notes:(nullable NSString *)notes {
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.timeZone = [NSTimeZone timeZoneWithAbbreviation:@"UTC"];
    df.dateFormat = @"yyyyMMdd'T'HHmmss'Z'";
    NSDate *end = [startDate dateByAddingTimeInterval:3600];

    NSString *ics = [NSString stringWithFormat:
        @"BEGIN:VCALENDAR\r\n"
        @"VERSION:2.0\r\n"
        @"PRODID:-//WCGlassPlus//Schedule//CN\r\n"
        @"BEGIN:VEVENT\r\n"
        @"UID:%@@wcglassplus\r\n"
        @"DTSTAMP:%@\r\n"
        @"DTSTART:%@\r\n"
        @"DTEND:%@\r\n"
        @"SUMMARY:%@\r\n"
        @"LOCATION:%@\r\n"
        @"DESCRIPTION:%@\r\n"
        @"END:VEVENT\r\n"
        @"END:VCALENDAR\r\n",
        [NSUUID UUID].UUIDString,
        [df stringFromDate:[NSDate date]],
        [df stringFromDate:startDate],
        [df stringFromDate:end],
        [self escapeICS:title ?: @"微信日程"],
        [self escapeICS:location ?: @""],
        [self escapeICS:notes ?: @"由 WCGlass Plus AI 提取"]];

    NSURL *url = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"WCGlassPlus_Event.ics"]];
    [ics writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:nil];
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    [WGPCommon presentViewControllerSafely:share];
    [WGPCommon showToast:@"已生成标准 .ics 日程，可点「日历」一键添加"];
}

- (void)exportEventToCalendarOrICSWithTitle:(NSString *)title
                                  startDate:(NSDate *)startDate
                                   location:(nullable NSString *)location
                                      notes:(nullable NSString *)notes {
    // CRITICAL TCC SAFETY: only invoke EventKit authorization if host Info.plist declares usage description
    NSDictionary *info = [NSBundle mainBundle].infoDictionary;
    BOOL hasCalKey = (info[@"NSCalendarsUsageDescription"] != nil || info[@"NSCalendarsWriteOnlyAccessUsageDescription"] != nil || info[@"NSCalendarsFullAccessUsageDescription"] != nil);

    if (!hasCalKey) {
        [self shareICSForTitle:title startDate:startDate location:location notes:notes];
        return;
    }

    EKEventStore *store = [[EKEventStore alloc] init];
    void (^writeEvent)(BOOL) = ^(BOOL granted) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!granted) {
                [self shareICSForTitle:title startDate:startDate location:location notes:notes];
                return;
            }
            EKEvent *ev = [EKEvent eventWithEventStore:store];
            ev.title = title;
            ev.startDate = startDate;
            ev.endDate = [startDate dateByAddingTimeInterval:3600];
            ev.location = location;
            ev.notes = notes;
            ev.calendar = store.defaultCalendarForNewEvents;
            NSError *err = nil;
            if ([store saveEvent:ev span:EKSpanThisEvent error:&err]) {
                [WGPCommon hapticMedium];
                [WGPCommon showToast:[NSString stringWithFormat:@"已写入 iOS 系统日历：%@", title]];
            } else {
                [self shareICSForTitle:title startDate:startDate location:location notes:notes];
            }
        });
    };

    if (@available(iOS 17.0, *)) {
        [store requestWriteOnlyAccessToEventsWithCompletion:^(BOOL granted, __unused NSError * _Nullable error) {
            writeEvent(granted);
        }];
    } else {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        [store requestAccessToEntityType:EKEntityTypeEvent completion:^(BOOL granted, __unused NSError * _Nullable error) {
            writeEvent(granted);
        }];
#pragma clang diagnostic pop
    }
}

#pragma mark - 4. AI Extract Schedule & Todos from Active Chat

- (void)extractTodosAndScheduleFromChatVC:(nullable UIViewController *)chatVC {
    UIViewController *active = chatVC ?: [WGPWeChatBridge currentChatViewController];
    if (!active) {
        [WGPCommon showToast:@"请先进入需要提取日程的聊天页面"];
        return;
    }
    NSString *transcript = [WGPWeChatBridge formattedTranscriptForChatVC:active limit:50];
    if (transcript.length == 0) {
        [WGPCommon showToast:@"未读取到近期聊天文本"];
        return;
    }

    NSDateFormatter *nowFmt = [[NSDateFormatter alloc] init];
    nowFmt.dateFormat = @"yyyy-MM-dd HH:mm (EEEE)";
    NSString *nowStr = [nowFmt stringFromDate:[NSDate date]];

    [WGPCommon showToast:@"AI 正在提取日程与待办事项..."];
    NSString *sys = @"你是一个严谨的日程与待办提取器。严格只输出合法 JSON 数组（不要 Markdown 代码块，不要任何多余解释），格式：[{\"title\":\"事项标题\",\"time\":\"YYYY-MM-DD HH:mm 或空字符串\",\"location\":\"地点或空字符串\",\"note\":\"简短备注\"}]。若无明确待办则输出 []。";
    NSString *user = [NSString stringWithFormat:@"当前时间：%@\n请从以下微信聊天中提取待办事项或约定日程：\n\n%@", nowStr, transcript];

    [[WGPAICopilot shared] sendMessages:@[
        @{@"role": @"system", @"content": sys},
        @{@"role": @"user", @"content": user}
    ] completion:^(NSString * _Nullable reply, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error || reply.length == 0) {
                [WGPCommon showToast:[NSString stringWithFormat:@"提取失败：%@", error.localizedDescription ?: @"空响应"]];
                return;
            }
            // Strip potential markdown fences
            NSString *clean = reply;
            NSRange sR = [clean rangeOfString:@"["];
            NSRange eR = [clean rangeOfString:@"]" options:NSBackwardsSearch];
            if (sR.location != NSNotFound && eR.location != NSNotFound && eR.location > sR.location) {
                clean = [clean substringWithRange:NSMakeRange(sR.location, eR.location - sR.location + 1)];
            }
            id parsed = [NSJSONSerialization JSONObjectWithData:[clean dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
            if (![parsed isKindOfClass:[NSArray class]] || ((NSArray *)parsed).count == 0) {
                [WGPCommon showToast:@"近期聊天中未发现明确的待办或日程"];
                return;
            }

            NSArray *items = (NSArray *)parsed;
            UIAlertController *ac = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"提取到 %lu 条待办/日程", (unsigned long)items.count]
                                                                      message:@"点击任意事项存入本地待办并写入系统日历"
                                                               preferredStyle:UIAlertControllerStyleActionSheet];
            NSDateFormatter *df = [[NSDateFormatter alloc] init];
            df.dateFormat = @"yyyy-MM-dd HH:mm";

            for (id obj in items) {
                if (![obj isKindOfClass:[NSDictionary class]]) continue;
                NSDictionary *d = (NSDictionary *)obj;
                NSString *t = [d[@"title"] isKindOfClass:[NSString class]] ? d[@"title"] : @"待办事项";
                NSString *tm = [d[@"time"] isKindOfClass:[NSString class]] ? d[@"time"] : @"";
                NSString *loc = [d[@"location"] isKindOfClass:[NSString class]] ? d[@"location"] : @"";
                NSString *nt = [d[@"note"] isKindOfClass:[NSString class]] ? d[@"note"] : @"";

                NSString *label = tm.length > 0 ? [NSString stringWithFormat:@"%@（%@）", t, tm] : t;
                [ac addAction:[UIAlertAction actionWithTitle:label style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
                    [self addLocalTodoTitle:t due:tm note:nt];
                    NSDate *dt = (tm.length > 0 ? [df dateFromString:tm] : nil) ?: [[NSDate date] dateByAddingTimeInterval:3600];
                    [self exportEventToCalendarOrICSWithTitle:t startDate:dt location:loc notes:nt];
                }]];
            }
            [ac addAction:[UIAlertAction actionWithTitle:@"全部仅存入 WCGlass Plus 本地待办" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
                for (id obj in items) {
                    if (![obj isKindOfClass:[NSDictionary class]]) continue;
                    NSDictionary *d = (NSDictionary *)obj;
                    [self addLocalTodoTitle:(d[@"title"] ?: @"待办") due:d[@"time"] note:d[@"note"]];
                }
                [WGPCommon hapticMedium];
                [WGPCommon showToast:[NSString stringWithFormat:@"已保存 %lu 条本地待办", (unsigned long)items.count]];
            }]];
            [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
            [WGPCommon presentViewControllerSafely:ac];
        });
    }];
}

@end
