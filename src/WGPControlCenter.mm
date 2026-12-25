#import "WGPControlCenter.h"
#import "WGPCommon.h"
#import "WGPWeChatBridge.h"
#import "WGPAICopilot.h"
#import "WGPDiagnostics.h"
#import "WGPBackupManager.h"
#import "WGPBubbleEngine.h"
#import "WGPBubbleStudio.h"
#import "WGPBackdropEngine.h"
#import "WGPMotionHaptics.h"
#import "WGPPrivacyGuard.h"
#import "WGPExportAndCalendar.h"
#import "WGPSystemTools.h"
#import "WGPSubPages.h"

@interface WGPControlCenterViewController ()
@property (nonatomic, copy) NSString *searchQuery;
@end

@implementation WGPControlCenterViewController

+ (void)presentControlCenter {
    dispatch_async(dispatch_get_main_queue(), ^{
        WGPControlCenterViewController *vc = [[WGPControlCenterViewController alloc] init];
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
        nav.modalPresentationStyle = UIModalPresentationPageSheet;
        [WGPCommon presentViewControllerSafely:nav];
    });
}

- (instancetype)init {
    return [super initWithPageTitle:@"WCGlass Plus" rightTitle:@"日志" showSearchBar:YES];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.searchQuery = @"";
    [self rebuildMainContent];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self rebuildMainContent];
}

- (void)onNavRightTapped {
    [WGPCommon hapticLight];
    [self pushDiagnosticReportPage];
}

- (void)onSearchQueryChanged:(NSString *)query {
    self.searchQuery = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    [self rebuildMainContent];
}

#pragma mark - Status Header Card

- (UIView *)buildLiquidStatusBanner {
    UIVisualEffectView *card = [WGPCommon makeGlassCardWithCornerRadius:22.0];
    card.translatesAutoresizingMaskIntoConstraints = NO;

    double memMB = [WGPCommon currentMemoryFootprintMB];
    NSString *therm = [WGPCommon thermalStateLabel];
    NSUInteger pluginCount = [WGPDiagnostics loadedThirdPartyDylibs].count;
    BOOL hasWCGlass = [WGPDiagnostics isWCGlassLoaded];
    BOOL hasXiuTu   = [WGPDiagnostics isWCGlassXiuTuPresentOnDiskOrLoaded];
    WGPCertificateInfo *cert = [WGPSystemTools inspectEmbeddedCertificate];
    NSString *certBadge = [WGPSystemTools certificateShortBadgeText];

    UILabel *titleLbl = [[UILabel alloc] init];
    titleLbl.text = [NSString stringWithFormat:@"WCGlass Plus v%@", kWGPVersion];
    titleLbl.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightBold];
    titleLbl.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *certPill = [[UILabel alloc] init];
    certPill.text = [NSString stringWithFormat:@"  %@  ", certBadge];
    certPill.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
    certPill.layer.cornerRadius = 10.0;
    certPill.clipsToBounds = YES;
    if (cert.isExpired || cert.isExpiringSoon) {
        certPill.backgroundColor = [[UIColor systemOrangeColor] colorWithAlphaComponent:0.20];
        certPill.textColor = [UIColor systemOrangeColor];
    } else {
        certPill.backgroundColor = [[UIColor systemGreenColor] colorWithAlphaComponent:0.16];
        certPill.textColor = [UIColor systemGreenColor];
    }
    certPill.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *metricLbl = [[UILabel alloc] init];
    metricLbl.text = [NSString stringWithFormat:@"内存 %.0f MB · 温控 %@ · %lu 插件 · 模型 %@",
                      memMB, therm, (unsigned long)pluginCount,
                      [WGPCommon stringForKey:kWGPPrefAIModel defaultValue:@"未选"]];
    metricLbl.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
    metricLbl.textColor = [UIColor secondaryLabelColor];
    metricLbl.lineBreakMode = NSLineBreakByTruncatingTail;
    metricLbl.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *statusLbl = [[UILabel alloc] init];
    statusLbl.text = [NSString stringWithFormat:@"WCGlass 主核: %@   |   修图模块: %@",
                      hasWCGlass ? @"运行中" : @"未检出",
                      hasXiuTu ? @"就绪" : @"缺失"];
    statusLbl.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightRegular];
    statusLbl.textColor = (hasWCGlass && hasXiuTu) ? [UIColor systemGreenColor] : [UIColor systemOrangeColor];
    statusLbl.translatesAutoresizingMaskIntoConstraints = NO;

    [card.contentView addSubview:titleLbl];
    [card.contentView addSubview:certPill];
    [card.contentView addSubview:metricLbl];
    [card.contentView addSubview:statusLbl];

    [NSLayoutConstraint activateConstraints:@[
        [titleLbl.topAnchor constraintEqualToAnchor:card.contentView.topAnchor constant:14],
        [titleLbl.leadingAnchor constraintEqualToAnchor:card.contentView.leadingAnchor constant:16],

        [certPill.centerYAnchor constraintEqualToAnchor:titleLbl.centerYAnchor],
        [certPill.trailingAnchor constraintEqualToAnchor:card.contentView.trailingAnchor constant:-14],
        [certPill.heightAnchor constraintEqualToConstant:22],
        [titleLbl.trailingAnchor constraintLessThanOrEqualToAnchor:certPill.leadingAnchor constant:-8],

        [metricLbl.topAnchor constraintEqualToAnchor:titleLbl.bottomAnchor constant:6],
        [metricLbl.leadingAnchor constraintEqualToAnchor:titleLbl.leadingAnchor],
        [metricLbl.trailingAnchor constraintEqualToAnchor:card.contentView.trailingAnchor constant:-16],

        [statusLbl.topAnchor constraintEqualToAnchor:metricLbl.bottomAnchor constant:5],
        [statusLbl.leadingAnchor constraintEqualToAnchor:titleLbl.leadingAnchor],
        [statusLbl.bottomAnchor constraintEqualToAnchor:card.contentView.bottomAnchor constant:-14],
    ]];

    return card;
}

#pragma mark - All Modules (WCGlass 5.0.0 Mirror Hierarchy)

- (NSArray<NSDictionary *> *)buildSectionSpecs {
    __weak WGPControlCenterViewController *weakSelf = self;

    // Group 1: Visual & Chat Atmosphere
    WGPGlassRowItem *bubbleRow = [WGPGlassRowItem navItemWithIcon:@"bubble.left.and.bubble.right.fill"
                                                            title:@"液态玻璃气泡"
                                                         subtitle:@"25色果冻 / 本地PNG导入 / 按人专属配色"
                                                           detail:[[WGPBubbleEngine shared] briefStatusSummary]
                                                         keywords:@"气泡 果冻 jellydot png 相册 导入 颜色 按人 专属 液态玻璃"
                                                            onTap:^{
        WGPBubbleStudioViewController *vc = [[WGPBubbleStudioViewController alloc] init];
        [weakSelf.navigationController pushViewController:vc animated:YES];
    }];

    WGPGlassRowItem *backdropRow = [WGPGlassRowItem navItemWithIcon:@"sparkles"
                                                              title:@"动态极光背景"
                                                           subtitle:@"7套流体极光 / 自定义壁纸模糊 / 暗角压暗"
                                                             detail:[[WGPBackdropEngine shared] briefStatusSummary]
                                                           keywords:@"背景 极光 动态 壁纸 模糊 暗角 aurora 流体"
                                                              onTap:^{
        [weakSelf.navigationController pushViewController:[[WGPBackdropStudioViewController alloc] init] animated:YES];
    }];

    WGPGlassRowItem *motionRow = [WGPGlassRowItem navItemWithIcon:@"wand.and.stars"
                                                            title:@"微交互与触感"
                                                         subtitle:@"气泡弹簧动效 / Taptic触感 / 输入栏流光"
                                                           detail:[[WGPMotionHaptics shared] briefStatusSummary]
                                                         keywords:@"动效 弹簧 震动 触感 taptic 马达 输入框 流光 呼吸"
                                                            onTap:^{
        [weakSelf.navigationController pushViewController:[[WGPMotionPageViewController alloc] init] animated:YES];
    }];

    // Group 2: AI Copilot 2.0 & Productivity
    NSString *curModel = [WGPCommon stringForKey:kWGPPrefAIModel defaultValue:@"deepseek-chat"];
    NSString *shortModel = curModel.length > 16 ? [[curModel substringToIndex:15] stringByAppendingString:@"…"] : curModel;
    WGPGlassRowItem *aiRow = [WGPGlassRowItem navItemWithIcon:@"cpu"
                                                        title:@"AI 聊天副驾"
                                                     subtitle:@"一键拉取模型 / 流式输出 / 识图 / 快捷人设"
                                                       detail:shortModel
                                                     keywords:@"ai 模型 拉取 models key api deepseek openai gemini 流式 识图 vision 人设 翻译 润色 帮回 总结"
                                                        onTap:^{
        [weakSelf.navigationController pushViewController:[[WGPAIPageViewController alloc] init] animated:YES];
    }];

    WGPGlassRowItem *fetchModelRow = [WGPGlassRowItem navItemWithIcon:@"arrow.triangle.2.circlepath.circle"
                                                                title:@"AI 一键拉取模型"
                                                             subtitle:@"直连接口拉取全部可用模型，支持关键词秒搜切换"
                                                               detail:[NSString stringWithFormat:@"%lu 缓存", (unsigned long)[[WGPAICopilot shared] cachedModelList].count]
                                                             keywords:@"ai 拉取 模型 列表 切换 search models"
                                                                onTap:^{
        [[WGPAICopilot shared] presentModelPickerFromViewController:weakSelf onSelected:^(__unused NSString *m) {
            [weakSelf rebuildMainContent];
        }];
    }];

    WGPGlassRowItem *exportRow = [WGPGlassRowItem navItemWithIcon:@"calendar.badge.clock"
                                                            title:@"导出与日程待办"
                                                         subtitle:@"液态玻璃长图 / Markdown归档 / AI提取日程"
                                                           detail:[NSString stringWithFormat:@"%lu 待办", (unsigned long)[[WGPExportAndCalendar shared] savedTodos].count]
                                                         keywords:@"导出 聊天记录 长图 markdown txt 日程 待办 日历 calendar ics"
                                                            onTap:^{
        [weakSelf.navigationController pushViewController:[[WGPExportTodoPageViewController alloc] init] animated:YES];
    }];

    // Group 3: Privacy & Anti-Mis-send
    WGPGlassRowItem *privacyRow = [WGPGlassRowItem navItemWithIcon:@"lock.shield.fill"
                                                             title:@"隐私与防误发护盾"
                                                          subtitle:@"防发错群锁 / Face ID单聊锁 / 脱敏截图"
                                                            detail:[[WGPPrivacyGuard shared] briefStatusSummary]
                                                          keywords:@"隐私 防错群 二次确认 面容 faceid 锁 脱敏 截图 打码"
                                                             onTap:^{
        [weakSelf.navigationController pushViewController:[[WGPPrivacyPageViewController alloc] init] animated:YES];
    }];

    BOOL stealth = [[WGPBackupManager shared] isStealthModeActive];
    WGPGlassRowItem *stealthRow = [WGPGlassRowItem switchItemWithIcon:@"eye.slash.fill"
                                                                title:@"一键纯净伪装模式"
                                                             subtitle:stealth ? @"伪装中：关闭后立即无损恢复全部皮肤与气泡" : @"防社死：暂存全部美化一键切回纯净原生微信"
                                                                 isOn:stealth
                                                             keywords:@"伪装 社死 纯净 隐藏 恢复 原生"
                                                             onChange:^(__unused BOOL isOn) {
        [[WGPBackupManager shared] toggleStealthMode];
        [[WGPBubbleEngine shared] refreshVisibleChatBubbles];
        [[WGPBackdropEngine shared] refreshActiveBackdrop];
        [[WGPMotionHaptics shared] refreshInputBarGlow];
        [weakSelf rebuildMainContent];
    }];
    if (stealth) {
        stealthRow.iconTintColor = [UIColor systemOrangeColor];
        stealthRow.titleColor = [UIColor systemOrangeColor];
    }

    // Group 4: Backup, Cert & Maintenance
    WGPGlassRowItem *backupRow = [WGPGlassRowItem navItemWithIcon:@"icloud.and.arrow.up.fill"
                                                            title:@"备份 / 恢复 / 主题快照"
                                                         subtitle:@"昼夜自动切肤 / 本地 .wgpbackup / WebDAV 云同步"
                                                           detail:[NSString stringWithFormat:@"%lu 套", (unsigned long)[WGPBackupManager shared].savedPresetNames.count]
                                                         keywords:@"备份 恢复 快照 预设 昼夜 深色 浅色 webdav 坚果云 icloud"
                                                            onTap:^{
        [weakSelf.navigationController pushViewController:[[WGPBackupPageViewController alloc] init] animated:YES];
    }];

    WGPGlassRowItem *sysRow = [WGPGlassRowItem navItemWithIcon:@"checkmark.seal.fill"
                                                         title:@"证书、缓存与冲突雷达"
                                                      subtitle:@"自签证书倒计时 / 安全清垃圾 / 多插件冲突审计"
                                                        detail:[WGPSystemTools certificateShortBadgeText]
                                                      keywords:@"证书 到期 倒计时 自签 lcsign 缓存 清理 垃圾 冲突 雷达 插件 诊断"
                                                         onTap:^{
        [weakSelf.navigationController pushViewController:[[WGPSystemToolsPageViewController alloc] init] animated:YES];
    }];

    WGPGlassRowItem *generalRow = [WGPGlassRowItem navItemWithIcon:@"gearshape.2.fill"
                                                             title:@"呼出入口与稳定守护"
                                                          subtitle:@"AI+悬浮胶囊 / 三指双击 / 发热降帧 / 崩溃看门狗"
                                                            detail:nil
                                                          keywords:@"悬浮 胶囊 三指 双击 手势 发热 内存 崩溃 安全模式 看门狗"
                                                             onTap:^{
        [weakSelf.navigationController pushViewController:[[WGPGeneralPageViewController alloc] init] animated:YES];
    }];

    return @[
        @{@"title": @"视觉与聊天气氛", @"items": @[bubbleRow, backdropRow, motionRow]},
        @{@"title": @"AI 副驾与效率", @"items": @[aiRow, fetchModelRow, exportRow]},
        @{@"title": @"隐私与防社死", @"items": @[privacyRow, stealthRow]},
        @{@"title": @"关于与维护", @"items": @[backupRow, sysRow, generalRow], @"footer": @"全局任意页面三指双击可随时呼出；进入单聊/群聊后，点击右侧 AI+ 悬浮胶囊直达 AI 摘要、人设秒回、识图、导出与脱敏截图。"},
    ];
}

- (void)rebuildMainContent {
    [self clearContentStack];
    NSString *q = self.searchQuery.lowercaseString;

    if (q.length == 0) {
        [self addCustomCardView:[self buildLiquidStatusBanner]];
        for (NSDictionary *sec in [self buildSectionSpecs]) {
            WGPGlassCardGroup *g = [[WGPGlassCardGroup alloc] initWithTitle:sec[@"title"]
                                                                     footer:sec[@"footer"]
                                                                      items:sec[@"items"]];
            [self addCardGroup:g];
        }
    } else {
        NSMutableArray<WGPGlassRowItem *> *matched = [NSMutableArray array];
        for (NSDictionary *sec in [self buildSectionSpecs]) {
            for (WGPGlassRowItem *it in sec[@"items"]) {
                NSString *hay = [NSString stringWithFormat:@"%@ %@ %@ %@",
                                 it.title ?: @"", it.subtitle ?: @"", it.detailText ?: @"", it.searchKeywords ?: @""].lowercaseString;
                if ([hay rangeOfString:q].location != NSNotFound) {
                    [matched addObject:it];
                }
            }
        }
        if (matched.count == 0) {
            [matched addObject:[WGPGlassRowItem navItemWithIcon:@"magnifyingglass"
                                                          title:[NSString stringWithFormat:@"未找到包含「%@」的设置项", self.searchQuery]
                                                       subtitle:@"试试搜索：气泡 / 模型 / 极光 / 证书 / 缓存 / 截图 / 面容 / 触感"
                                                         detail:nil
                                                       keywords:nil
                                                          onTap:^{}]];
        }
        [self addCardGroup:[[WGPGlassCardGroup alloc] initWithTitle:[NSString stringWithFormat:@"搜索结果 (%lu)", (unsigned long)matched.count]
                                                             footer:nil
                                                              items:matched]];
    }
}

#pragma mark - Diagnostics Report Subpage (Right "日志" Capsule)

- (void)pushDiagnosticReportPage {
    WGPGlassPageViewController *vc = [[WGPGlassPageViewController alloc] initWithPageTitle:@"运行日志与诊断" rightTitle:@"复制" showSearchBar:NO];
    NSString *rep = [WGPDiagnostics generateFullDiagnosticReport];

    UITextView *tv = [[UITextView alloc] init];
    tv.editable = NO;
    tv.scrollEnabled = NO;
    tv.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    tv.layer.cornerRadius = 20.0;
    tv.font = [UIFont monospacedSystemFontOfSize:12.0 weight:UIFontWeightRegular];
    tv.textColor = [UIColor labelColor];
    tv.textContainerInset = UIEdgeInsetsMake(16, 14, 16, 14);
    tv.text = rep;

    [vc loadViewIfNeeded];
    [vc addCustomCardView:tv];
    [vc.glassNavBar.rightButton addAction:[UIAction actionWithHandler:^(__unused UIAction *action) {
        [UIPasteboard generalPasteboard].string = rep;
        [WGPCommon hapticLight];
        [WGPCommon showToast:@"完整诊断日志已复制到剪贴板"];
    }] forControlEvents:UIControlEventTouchUpInside];

    [self.navigationController pushViewController:vc animated:YES];
}

@end
