#import "WGPControlCenter.h"
#import "WGPCommon.h"
#import "WGPWeChatBridge.h"
#import "WGPAICopilot.h"
#import "WGPDiagnostics.h"
#import "WGPBackupManager.h"
#import "WGPBubbleEngine.h"
#import "WGPBubbleStudio.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

typedef NS_ENUM(NSInteger, WGPSection) {
    WGPSectionOverview = 0,
    WGPSectionBubbles,
    WGPSectionAI,
    WGPSectionPresetsAndBackup,
    WGPSectionStealthAndPerf,
    WGPSectionDiagnostics,
    WGPSectionCount
};

@implementation WGPControlCenterViewController

+ (void)presentControlCenter {
    dispatch_async(dispatch_get_main_queue(), ^{
        WGPControlCenterViewController *vc = [[WGPControlCenterViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
        nav.modalPresentationStyle = UIModalPresentationPageSheet;
        [WGPCommon presentViewControllerSafely:nav];
    });
}

- (instancetype)init {
    return [self initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"WCGlass Plus";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;

    // Show Close button when presented modally
    if (self.presentingViewController || self.navigationController.viewControllers.firstObject == self) {
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"完成"
                                                                                  style:UIBarButtonItemStyleDone
                                                                                 target:self
                                                                                 action:@selector(onClose)];
    }

    [self setupStatusHeader];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

- (void)setupStatusHeader {
    UIView *container = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 108)];
    UIVisualEffectView *card = [WGPCommon makeGlassCardWithCornerRadius:18.0];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:card];

    double memMB = [WGPCommon currentMemoryFootprintMB];
    NSString *therm = [WGPCommon thermalStateLabel];
    NSUInteger pluginCount = [WGPDiagnostics loadedThirdPartyDylibs].count;
    BOOL hasWCGlass = [WGPDiagnostics isWCGlassLoaded];
    BOOL hasXiuTu   = [WGPDiagnostics isWCGlassXiuTuPresentOnDiskOrLoaded];

    UILabel *titleLbl = [[UILabel alloc] init];
    titleLbl.text = [NSString stringWithFormat:@"WCGlass Plus v%@ · 液态增强引擎", kWGPVersion];
    titleLbl.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
    titleLbl.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *metricLbl = [[UILabel alloc] init];
    metricLbl.text = [NSString stringWithFormat:@"内存 %.0f MB · 温控 %@ · %lu 个插件", memMB, therm, (unsigned long)pluginCount];
    metricLbl.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    metricLbl.textColor = [UIColor secondaryLabelColor];
    metricLbl.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *statusLbl = [[UILabel alloc] init];
    statusLbl.text = [NSString stringWithFormat:@"主插件: %@   |   修图模块: %@",
                      hasWCGlass ? @"运行中" : @"未检出",
                      hasXiuTu ? @"就绪" : @"缺失"];
    statusLbl.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightRegular];
    statusLbl.textColor = (hasWCGlass && hasXiuTu) ? [UIColor systemGreenColor] : [UIColor systemOrangeColor];
    statusLbl.translatesAutoresizingMaskIntoConstraints = NO;

    [card.contentView addSubview:titleLbl];
    [card.contentView addSubview:metricLbl];
    [card.contentView addSubview:statusLbl];

    [NSLayoutConstraint activateConstraints:@[
        [card.topAnchor constraintEqualToAnchor:container.topAnchor constant:12],
        [card.bottomAnchor constraintEqualToAnchor:container.bottomAnchor constant:-6],
        [card.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:16],
        [card.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-16],

        [titleLbl.topAnchor constraintEqualToAnchor:card.contentView.topAnchor constant:14],
        [titleLbl.leadingAnchor constraintEqualToAnchor:card.contentView.leadingAnchor constant:16],
        [titleLbl.trailingAnchor constraintEqualToAnchor:card.contentView.trailingAnchor constant:-16],

        [metricLbl.topAnchor constraintEqualToAnchor:titleLbl.bottomAnchor constant:5],
        [metricLbl.leadingAnchor constraintEqualToAnchor:titleLbl.leadingAnchor],

        [statusLbl.topAnchor constraintEqualToAnchor:metricLbl.bottomAnchor constant:5],
        [statusLbl.leadingAnchor constraintEqualToAnchor:titleLbl.leadingAnchor],
    ]];

    self.tableView.tableHeaderView = container;
}

- (void)onClose {
    if (self.presentingViewController) {
        [self dismissViewControllerAnimated:YES completion:nil];
    } else {
        [self.navigationController popViewControllerAnimated:YES];
    }
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return WGPSectionCount;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case WGPSectionOverview:         return @"快捷开关";
        case WGPSectionBubbles:          return @"液态玻璃气泡工坊（独立零商店限制）";
        case WGPSectionAI:               return @"BYOK AI 聊天副驾";
        case WGPSectionPresetsAndBackup: return @"整套主题快照与云端备份";
        case WGPSectionStealthAndPerf:   return @"隐私防社死与性能守护";
        case WGPSectionDiagnostics:      return @"多插件冲突审计与安全模式";
        default: return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == WGPSectionOverview) {
        return @"全局任意页面三指双击即可唤起本控制台；进入单聊/群聊页面后，右侧贴边悬浮胶囊可直达 AI 摘要与润色。";
    }
    if (section == WGPSectionDiagnostics) {
        return @"纯原生 UIKit + Objective-C Runtime 实现，零 Substrate 强依赖，兼容 LCsign 自签与越狱环境。";
    }
    return nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case WGPSectionOverview:         return 2;
        case WGPSectionBubbles:          return 2;
        case WGPSectionAI:               return 5;
        case WGPSectionPresetsAndBackup: return 6;
        case WGPSectionStealthAndPerf:   return 3;
        case WGPSectionDiagnostics:      return 4;
        default: return 0;
    }
}

- (UISwitch *)makeSwitchForPref:(NSString *)prefKey defaultVal:(BOOL)defVal tag:(NSInteger)tag {
    UISwitch *sw = [[UISwitch alloc] init];
    sw.on = [WGPCommon boolForKey:prefKey defaultValue:defVal];
    sw.tag = tag;
    [sw addTarget:self action:@selector(onSwitchChanged:) forControlEvents:UIControlEventValueChanged];
    return sw;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;

    switch (indexPath.section) {
        case WGPSectionOverview: {
            if (indexPath.row == 0) {
                cell.textLabel.text = @"聊天页 AI 悬浮胶囊";
                cell.accessoryView = [self makeSwitchForPref:kWGPPrefFloatingPillEnabled defaultVal:YES tag:100];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
            } else {
                cell.textLabel.text = @"全局三指双击呼出控制台";
                cell.accessoryView = [self makeSwitchForPref:kWGPPrefGestureEnabled defaultVal:YES tag:101];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
            }
            break;
        }
        case WGPSectionBubbles: {
            if (indexPath.row == 0) {
                cell.textLabel.text = @"启用独立液态玻璃气泡";
                cell.accessoryView = [self makeSwitchForPref:kWGPPrefBubbleEnabled defaultVal:NO tag:105];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
            } else {
                cell.textLabel.text = @"打开气泡工坊（25色果冻 / 本地 PNG 导入）";
                cell.detailTextLabel.text = [[WGPBubbleEngine shared] briefStatusSummary];
            }
            break;
        }
        case WGPSectionAI: {
            if (indexPath.row == 0) {
                cell.textLabel.text = @"立即打开 AI 快捷面板";
                cell.detailTextLabel.text = @"摘要 / 润色 / 翻译";
            } else if (indexPath.row == 1) {
                cell.textLabel.text = @"一键选择常用模型预设";
                cell.detailTextLabel.text = @"DeepSeek / OpenAI / Gemini";
            } else if (indexPath.row == 2) {
                cell.textLabel.text = @"API 接口与 Key 配置";
                NSString *key = [WGPCommon stringForKey:kWGPPrefAIAPIKey defaultValue:@""];
                cell.detailTextLabel.text = key.length > 0 ? @"已配置" : @"未填写";
            } else if (indexPath.row == 3) {
                cell.textLabel.text = @"默认群聊总结条数";
                cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld 条", (long)[WGPCommon integerForKey:kWGPPrefAISummaryCount defaultValue:60]];
            } else {
                cell.textLabel.text = @"测试 AI 接口连通性";
                cell.detailTextLabel.text = [WGPCommon stringForKey:kWGPPrefAIModel defaultValue:@"deepseek-chat"];
            }
            break;
        }
        case WGPSectionPresetsAndBackup: {
            if (indexPath.row == 0) {
                cell.textLabel.text = @"保存当前 WCGlass 为命名快照";
                cell.detailTextLabel.text = [NSString stringWithFormat:@"已存 %lu 套", (unsigned long)[WGPBackupManager shared].savedPresetNames.count];
            } else if (indexPath.row == 1) {
                cell.textLabel.text = @"切换 / 管理已存主题快照";
                cell.detailTextLabel.text = @"一键换肤";
            } else if (indexPath.row == 2) {
                cell.textLabel.text = @"跟随系统浅色/深色自动切快照";
                cell.accessoryView = [self makeSwitchForPref:kWGPPrefAutoThemeSwitchEnabled defaultVal:NO tag:102];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
            } else if (indexPath.row == 3) {
                cell.textLabel.text = @"绑定日间 / 夜间预设";
                NSString *l = [WGPCommon stringForKey:kWGPPrefLightPresetName defaultValue:@"未设"];
                NSString *d = [WGPCommon stringForKey:kWGPPrefDarkPresetName defaultValue:@"未设"];
                cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ / %@", l, d];
            } else if (indexPath.row == 4) {
                cell.textLabel.text = @"本地导出 / 导入 .wgpbackup";
                cell.detailTextLabel.text = @"文件 App / iCloud";
            } else {
                cell.textLabel.text = @"WebDAV 云端配置同步";
                NSString *u = [WGPCommon stringForKey:kWGPPrefWebDAVURL defaultValue:@""];
                cell.detailTextLabel.text = u.length > 0 ? @"推送 / 拉取" : @"未配置";
            }
            break;
        }
        case WGPSectionStealthAndPerf: {
            if (indexPath.row == 0) {
                BOOL active = [[WGPBackupManager shared] isStealthModeActive];
                cell.textLabel.text = active ? @"退出纯净伪装模式（恢复原皮肤）" : @"一键进入纯净伪装模式（防社死）";
                cell.textLabel.textColor = active ? [UIColor systemOrangeColor] : [UIColor labelColor];
                cell.detailTextLabel.text = active ? @"伪装中" : @"关闭";
            } else if (indexPath.row == 1) {
                cell.textLabel.text = @"后台内存瘦身与发热守护";
                cell.accessoryView = [self makeSwitchForPref:kWGPPrefThermalGuardEnabled defaultVal:YES tag:103];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
            } else {
                cell.textLabel.text = @"立即清理 URL 与临时缓存";
                cell.detailTextLabel.text = [NSString stringWithFormat:@"当前 %.0f MB", [WGPCommon currentMemoryFootprintMB]];
            }
            break;
        }
        case WGPSectionDiagnostics: {
            if (indexPath.row == 0) {
                cell.textLabel.text = @"启动崩溃安全模式看门狗";
                cell.accessoryView = [self makeSwitchForPref:kWGPPrefSafeModeEnabled defaultVal:YES tag:104];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
            } else if (indexPath.row == 1) {
                cell.textLabel.text = @"查看完整多插件与 Hook 冲突报告";
                cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu 插件", (unsigned long)[WGPDiagnostics loadedThirdPartyDylibs].count];
            } else if (indexPath.row == 2) {
                cell.textLabel.text = @"复制诊断报告到剪贴板";
                cell.detailTextLabel.text = @"便于排障";
            } else {
                cell.textLabel.text = @"重置崩溃计数器";
                cell.detailTextLabel.text = [NSString stringWithFormat:@"计数 %ld", (long)[WGPDiagnostics consecutiveCrashCount]];
            }
            break;
        }
    }
    return cell;
}

- (void)onSwitchChanged:(UISwitch *)sw {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    switch (sw.tag) {
        case 100: [ud setBool:sw.isOn forKey:kWGPPrefFloatingPillEnabled]; break;
        case 101: [ud setBool:sw.isOn forKey:kWGPPrefGestureEnabled]; break;
        case 102: [ud setBool:sw.isOn forKey:kWGPPrefAutoThemeSwitchEnabled]; break;
        case 103: [ud setBool:sw.isOn forKey:kWGPPrefThermalGuardEnabled]; break;
        case 104: [ud setBool:sw.isOn forKey:kWGPPrefSafeModeEnabled]; break;
        case 105:
            [ud setBool:sw.isOn forKey:kWGPPrefBubbleEnabled];
            [[WGPBubbleEngine shared] refreshVisibleChatBubbles];
            break;
    }
    [ud synchronize];
    [WGPCommon hapticLight];
    [[NSNotificationCenter defaultCenter] postNotificationName:@"WGPPreferencesDidChange" object:nil];
    if (sw.tag == 105) {
        [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:WGPSectionBubbles] withRowAnimation:UITableViewRowAnimationNone];
    }
}

#pragma mark - UITableViewDelegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [WGPCommon hapticLight];

    switch (indexPath.section) {
        case WGPSectionBubbles:
            if (indexPath.row == 1) {
                WGPBubbleStudioViewController *studio = [[WGPBubbleStudioViewController alloc] init];
                [self.navigationController pushViewController:studio animated:YES];
            }
            break;

        case WGPSectionAI:
            if (indexPath.row == 0) {
                [[WGPAICopilot shared] presentChatActionSheetForChatVC:[WGPWeChatBridge currentChatViewController]];
            } else if (indexPath.row == 1) {
                [self showAIProviderTemplates];
            } else if (indexPath.row == 2) {
                [self showAIConfigDialog];
            } else if (indexPath.row == 3) {
                [self showSummaryCountPicker];
            } else {
                [WGPCommon showToast:@"正在测试 AI 连通性..."];
                [[WGPAICopilot shared] testConnectionWithCompletion:^(NSString * _Nullable reply, NSError * _Nullable error) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                        if (error) {
                            [self showAlert:@"连接失败" message:error.localizedDescription];
                        } else {
                            [self showAlert:@"连接成功" message:[NSString stringWithFormat:@"模型回复：%@", reply]];
                        }
                    });
                }];
            }
            break;

        case WGPSectionPresetsAndBackup:
            if (indexPath.row == 0) {
                [self showSavePresetDialog];
            } else if (indexPath.row == 1) {
                [self showManagePresetsSheet];
            } else if (indexPath.row == 3) {
                [self showBindDayNightPresetSheet];
            } else if (indexPath.row == 4) {
                [self showLocalBackupSheet];
            } else if (indexPath.row == 5) {
                [self showWebDAVSheet];
            }
            break;

        case WGPSectionStealthAndPerf:
            if (indexPath.row == 0) {
                [[WGPBackupManager shared] toggleStealthMode];
                [self.tableView reloadData];
            } else if (indexPath.row == 2) {
                [[NSURLCache sharedURLCache] removeAllCachedResponses];
                [self setupStatusHeader];
                [self.tableView reloadData];
                [WGPCommon showToast:@"已释放 URL 缓存"];
            }
            break;

        case WGPSectionDiagnostics:
            if (indexPath.row == 1) {
                [self showDiagnosticReportSheet];
            } else if (indexPath.row == 2) {
                [UIPasteboard generalPasteboard].string = [WGPDiagnostics generateFullDiagnosticReport];
                [WGPCommon showToast:@"诊断报告已复制"];
            } else if (indexPath.row == 3) {
                [WGPDiagnostics resetCrashCounter];
                [self.tableView reloadData];
                [WGPCommon showToast:@"崩溃计数器已清零"];
            }
            break;
    }
}

#pragma mark - Dialogs & Sheets

- (void)presentSafely:(UIViewController *)vc {
    if (vc.popoverPresentationController && !vc.popoverPresentationController.sourceView && !vc.popoverPresentationController.barButtonItem) {
        vc.popoverPresentationController.sourceView = self.view;
        vc.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width * 0.5, self.view.bounds.size.height * 0.5, 1, 1);
        vc.popoverPresentationController.permittedArrowDirections = 0;
    }
    [self presentViewController:vc animated:YES completion:nil];
}

- (void)showAlert:(NSString *)title message:(NSString *)msg {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:msg preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentSafely:ac];
}

- (void)showAIProviderTemplates {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"选择 AI 接口模板"
                                                              message:@"选择后自动填入 Base URL 与推荐模型，只需补充 API Key"
                                                       preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray<NSArray<NSString *> *> *providers = @[
        @[@"DeepSeek 官方", @"https://api.deepseek.com/v1", @"deepseek-chat"],
        @[@"OpenAI 官方", @"https://api.openai.com/v1", @"gpt-4o-mini"],
        @[@"Google Gemini (OpenAI 兼容)", @"https://generativelanguage.googleapis.com/v1beta/openai", @"gemini-2.5-flash"],
        @[@"硅基流动 SiliconFlow", @"https://api.siliconflow.cn/v1", @"Qwen/Qwen2.5-72B-Instruct"],
        @[@"局域网 Ollama (免 Key)", @"http://192.168.1.100:11434/v1", @"qwen2.5:14b"]
    ];
    for (NSArray<NSString *> *p in providers) {
        [ac addAction:[UIAlertAction actionWithTitle:p[0] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
            [ud setObject:p[1] forKey:kWGPPrefAIBaseURL];
            [ud setObject:p[2] forKey:kWGPPrefAIModel];
            [ud synchronize];
            [self.tableView reloadData];
            [WGPCommon showToast:[NSString stringWithFormat:@"已套用 %@，请继续填写 API Key", p[0]]];
            [self showAIConfigDialog];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentSafely:ac];
}

- (void)showAIConfigDialog {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"配置 AI 接口 (BYOK)"
                                                              message:@"支持任意 OpenAI 兼容接口"
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"Base URL (如 https://api.deepseek.com/v1)";
        tf.text = [WGPCommon stringForKey:kWGPPrefAIBaseURL defaultValue:@""];
        tf.keyboardType = UIKeyboardTypeURL;
    }];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"API Key (sk-...)";
        tf.text = [WGPCommon stringForKey:kWGPPrefAIAPIKey defaultValue:@""];
        tf.secureTextEntry = YES;
    }];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"模型名 (如 deepseek-chat / gpt-4o-mini)";
        tf.text = [WGPCommon stringForKey:kWGPPrefAIModel defaultValue:@""];
    }];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        [ud setObject:(ac.textFields[0].text ?: @"") forKey:kWGPPrefAIBaseURL];
        [ud setObject:(ac.textFields[1].text ?: @"") forKey:kWGPPrefAIAPIKey];
        [ud setObject:(ac.textFields[2].text ?: @"") forKey:kWGPPrefAIModel];
        [ud synchronize];
        [self.tableView reloadData];
        [WGPCommon showToast:@"AI 配置已保存"];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)showSummaryCountPicker {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"默认总结消息条数" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSNumber *n in @[@30, @60, @100, @150]) {
        [ac addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"最近 %@ 条", n] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            [[NSUserDefaults standardUserDefaults] setInteger:n.integerValue forKey:kWGPPrefAISummaryCount];
            [self.tableView reloadData];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentSafely:ac];
}

- (void)showSavePresetDialog {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"保存整套 WCGlass 快照"
                                                              message:@"自动保存当前全部顶栏/底栏/输入框/气泡/分组配置"
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"预设名称（如：日间极简 / 暗黑流光）";
    }];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *name = [ac.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (name.length == 0) return;
        if ([[WGPBackupManager shared] saveCurrentAsPresetNamed:name]) {
            [self.tableView reloadData];
            [WGPCommon showToast:[NSString stringWithFormat:@"已保存预设「%@」", name]];
        }
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)showManagePresetsSheet {
    NSArray<NSString *> *names = [[WGPBackupManager shared] savedPresetNames];
    if (names.count == 0) {
        [WGPCommon showToast:@"还没有已保存的快照，请先保存一套"];
        return;
    }
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"切换或删除主题快照" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *name in names) {
        [ac addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"应用「%@」", name] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            if ([[WGPBackupManager shared] applyPresetNamed:name]) {
                [WGPCommon showToast:[NSString stringWithFormat:@"已应用预设「%@」（部分布局重启微信生效）", name]];
            }
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"删除某个快照..." style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
        UIAlertController *del = [UIAlertController alertControllerWithTitle:@"选择要删除的快照" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
        for (NSString *name in names) {
            [del addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *da) {
                [[WGPBackupManager shared] deletePresetNamed:name];
                [self.tableView reloadData];
                [WGPCommon showToast:[NSString stringWithFormat:@"已删除「%@」", name]];
            }]];
        }
        [del addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [self presentSafely:del];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentSafely:ac];
}

- (void)showBindDayNightPresetSheet {
    NSArray<NSString *> *names = [[WGPBackupManager shared] savedPresetNames];
    if (names.count == 0) {
        [WGPCommon showToast:@"请先保存至少一套主题快照"];
        return;
    }
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"绑定浅色 / 深色自动预设" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [ac addAction:[UIAlertAction actionWithTitle:@"设置浅色（日间）预设" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [self pickPresetForKey:kWGPPrefLightPresetName title:@"选择浅色预设"];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"设置深色（夜间）预设" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [self pickPresetForKey:kWGPPrefDarkPresetName title:@"选择深色预设"];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentSafely:ac];
}

- (void)pickPresetForKey:(NSString *)key title:(NSString *)title {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *n in [[WGPBackupManager shared] savedPresetNames]) {
        [ac addAction:[UIAlertAction actionWithTitle:n style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            [[NSUserDefaults standardUserDefaults] setObject:n forKey:key];
            [self.tableView reloadData];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentSafely:ac];
}

- (void)showLocalBackupSheet {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"本地备份与恢复" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [ac addAction:[UIAlertAction actionWithTitle:@"导出 .wgpbackup 到文件 / iCloud / 分享" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSURL *url = [[WGPBackupManager shared] exportBackupFileToTemp];
        if (!url) {
            [WGPCommon showToast:@"导出失败"];
            return;
        }
        UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
        if (share.popoverPresentationController) {
            share.popoverPresentationController.sourceView = self.view;
            share.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width * 0.5, self.view.bounds.size.height * 0.5, 1, 1);
        }
        [self presentViewController:share animated:YES completion:nil];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"从文件 App 导入 .wgpbackup 恢复" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeItem]];
        picker.delegate = self;
        picker.allowsMultipleSelection = NO;
        [self presentViewController:picker animated:YES completion:nil];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentSafely:ac];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *u = urls.firstObject;
    if (!u) return;
    NSError *err = nil;
    if ([[WGPBackupManager shared] importBackupFromURL:u error:&err]) {
        [WGPCommon showToast:@"配置导入成功（部分样式重启微信后生效）"];
    } else {
        [self showAlert:@"导入失败" message:err.localizedDescription ?: @"未知错误"];
    }
}

- (void)showWebDAVSheet {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"WebDAV 云端配置同步"
                                                              message:@"支持坚果云 / Alist / Nextcloud / 群晖"
                                                       preferredStyle:UIAlertControllerStyleActionSheet];
    [ac addAction:[UIAlertAction actionWithTitle:@"配置 WebDAV 服务器地址与账号" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [self showWebDAVConfigDialog];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"立即上传备份到云端" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [WGPCommon showToast:@"正在上传到 WebDAV..."];
        [[WGPBackupManager shared] uploadBackupToWebDAVWithCompletion:^(BOOL ok, NSString *msg) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self showAlert:(ok ? @"上传成功" : @"上传失败") message:msg];
            });
        }];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"从云端拉取并还原配置" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [WGPCommon showToast:@"正在从 WebDAV 还原..."];
        [[WGPBackupManager shared] restoreBackupFromWebDAVWithCompletion:^(BOOL ok, NSString *msg) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self showAlert:(ok ? @"还原成功" : @"还原失败") message:msg];
            });
        }];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentSafely:ac];
}

- (void)showWebDAVConfigDialog {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"WebDAV 配置" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"URL (如 https://dav.jianguoyun.com/dav/WCGlass/)";
        tf.text = [WGPCommon stringForKey:kWGPPrefWebDAVURL defaultValue:@""];
        tf.keyboardType = UIKeyboardTypeURL;
    }];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"用户名 / 邮箱";
        tf.text = [WGPCommon stringForKey:kWGPPrefWebDAVUser defaultValue:@""];
    }];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"应用专用密码";
        tf.text = [WGPCommon stringForKey:kWGPPrefWebDAVPass defaultValue:@""];
        tf.secureTextEntry = YES;
    }];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        [ud setObject:(ac.textFields[0].text ?: @"") forKey:kWGPPrefWebDAVURL];
        [ud setObject:(ac.textFields[1].text ?: @"") forKey:kWGPPrefWebDAVUser];
        [ud setObject:(ac.textFields[2].text ?: @"") forKey:kWGPPrefWebDAVPass];
        [ud synchronize];
        [self.tableView reloadData];
        [WGPCommon showToast:@"WebDAV 配置已保存"];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)showDiagnosticReportSheet {
    NSString *report = [WGPDiagnostics generateFullDiagnosticReport];
    UIViewController *vc = [[UIViewController alloc] init];
    vc.title = @"运行诊断与冲突审计";
    vc.view.backgroundColor = [UIColor systemBackgroundColor];

    UITextView *tv = [[UITextView alloc] initWithFrame:vc.view.bounds];
    tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tv.editable = NO;
    tv.font = [UIFont monospacedSystemFontOfSize:12.5 weight:UIFontWeightRegular];
    tv.textContainerInset = UIEdgeInsetsMake(16, 14, 16, 14);
    tv.text = report;
    [vc.view addSubview:tv];

    [self.navigationController pushViewController:vc animated:YES];
}

@end
