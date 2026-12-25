#import "WGPSubPages.h"
#import "WGPCommon.h"
#import "WGPWeChatBridge.h"
#import "WGPBackdropEngine.h"
#import "WGPBubbleEngine.h"
#import "WGPAICopilot.h"
#import "WGPPrivacyGuard.h"
#import "WGPMotionHaptics.h"
#import "WGPExportAndCalendar.h"
#import "WGPBackupManager.h"
#import "WGPSystemTools.h"
#import "WGPDiagnostics.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

#pragma mark - 1. WGPBackdropStudioViewController

@interface WGPBackdropStudioViewController ()
@property (nonatomic, strong) UIView *previewHost;
@property (nonatomic, assign) BOOL previewDark;
@property (nonatomic, strong) UILabel *blurLbl;
@property (nonatomic, strong) UILabel *dimLbl;
@end

@implementation WGPBackdropStudioViewController

- (instancetype)init {
    return [super initWithPageTitle:@"动态极光背景" rightTitle:@"生效" showSearchBar:NO];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.previewDark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    [self rebuildUI];
}

- (void)onNavRightTapped {
    [[WGPBackdropEngine shared] refreshActiveBackdrop];
    [WGPCommon hapticMedium];
    [WGPCommon showToast:@"动态极光背景已应用到聊天页"];
}

- (void)refreshPreviewCard {
    for (UIView *sub in [self.previewHost.subviews copy]) [sub removeFromSuperview];
    NSInteger idx = [WGPCommon integerForKey:kWGPPrefBackdropPresetIdx defaultValue:0];
    BOOL anim = [WGPCommon boolForKey:kWGPPrefBackdropAnimate defaultValue:YES];
    CGFloat blur = (CGFloat)[WGPCommon doubleForKey:kWGPPrefBackdropBlur defaultValue:0.25];
    CGFloat dim  = (CGFloat)[WGPCommon doubleForKey:kWGPPrefBackdropDim defaultValue:0.12];

    UIView *aurora = [WGPBackdropEngine createAuroraPreviewViewWithPresetIndex:idx isDark:self.previewDark animate:anim blur:blur dim:dim];
    aurora.translatesAutoresizingMaskIntoConstraints = NO;
    [self.previewHost addSubview:aurora];

    // Overlay two sample JellyDot bubbles to show real translucency over the aurora backdrop
    WGPBubbleEngine *eng = [WGPBubbleEngine shared];
    UIImageView *b1 = [[UIImageView alloc] initWithImage:[eng renderBubbleForSize:CGSizeMake(190, 42) isSender:NO isDark:self.previewDark isHighlighted:NO]];
    b1.translatesAutoresizingMaskIntoConstraints = NO;
    UIImageView *b2 = [[UIImageView alloc] initWithImage:[eng renderBubbleForSize:CGSizeMake(210, 44) isSender:YES isDark:self.previewDark isHighlighted:NO]];
    b2.translatesAutoresizingMaskIntoConstraints = NO;

    UIButton *modeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [modeBtn setTitle:(self.previewDark ? @"暗黑预览" : @"浅色预览") forState:UIControlStateNormal];
    [modeBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    modeBtn.titleLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
    modeBtn.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.32];
    modeBtn.layer.cornerRadius = 11.0;
    modeBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [modeBtn addTarget:self action:@selector(onTogglePreviewDark) forControlEvents:UIControlEventTouchUpInside];

    [self.previewHost addSubview:b1];
    [self.previewHost addSubview:b2];
    [self.previewHost addSubview:modeBtn];

    [NSLayoutConstraint activateConstraints:@[
        [aurora.topAnchor constraintEqualToAnchor:self.previewHost.topAnchor],
        [aurora.bottomAnchor constraintEqualToAnchor:self.previewHost.bottomAnchor],
        [aurora.leadingAnchor constraintEqualToAnchor:self.previewHost.leadingAnchor],
        [aurora.trailingAnchor constraintEqualToAnchor:self.previewHost.trailingAnchor],

        [modeBtn.topAnchor constraintEqualToAnchor:self.previewHost.topAnchor constant:10],
        [modeBtn.trailingAnchor constraintEqualToAnchor:self.previewHost.trailingAnchor constant:-10],
        [modeBtn.widthAnchor constraintEqualToConstant:76],
        [modeBtn.heightAnchor constraintEqualToConstant:22],

        [b1.topAnchor constraintEqualToAnchor:self.previewHost.topAnchor constant:38],
        [b1.leadingAnchor constraintEqualToAnchor:self.previewHost.leadingAnchor constant:14],
        [b1.widthAnchor constraintEqualToConstant:190],
        [b1.heightAnchor constraintEqualToConstant:42],

        [b2.topAnchor constraintEqualToAnchor:b1.bottomAnchor constant:10],
        [b2.trailingAnchor constraintEqualToAnchor:self.previewHost.trailingAnchor constant:-14],
        [b2.widthAnchor constraintEqualToConstant:210],
        [b2.heightAnchor constraintEqualToConstant:44],
    ]];
}

- (void)onTogglePreviewDark {
    self.previewDark = !self.previewDark;
    [WGPCommon hapticLight];
    [self refreshPreviewCard];
}

- (void)rebuildUI {
    [self clearContentStack];
    __weak WGPBackdropStudioViewController *weakSelf = self;

    // Preview box
    UIView *host = [[UIView alloc] init];
    host.layer.cornerRadius = 22.0;
    host.clipsToBounds = YES;
    host.translatesAutoresizingMaskIntoConstraints = NO;
    [host.heightAnchor constraintEqualToConstant:156.0].active = YES;
    self.previewHost = host;
    [self addCustomCardView:host];
    [self refreshPreviewCard];

    // Master switches
    NSArray<WGPGlassRowItem *> *mainRows = @[
        [WGPGlassRowItem switchItemWithIcon:@"sparkles"
                                      title:@"启用聊天液态动态背景"
                                   subtitle:@"GPU 低功耗极光流体，发热或低电量时自动冻结省电"
                                       isOn:[WGPCommon boolForKey:kWGPPrefBackdropEnabled defaultValue:NO]
                                   keywords:nil
                                   onChange:^(BOOL isOn) {
            [[NSUserDefaults standardUserDefaults] setBool:isOn forKey:kWGPPrefBackdropEnabled];
            [[NSUserDefaults standardUserDefaults] synchronize];
            [[WGPBackdropEngine shared] refreshActiveBackdrop];
        }],
        [WGPGlassRowItem switchItemWithIcon:@"wind"
                                      title:@"启用极光流体呼吸动画"
                                   subtitle:@"关闭则保持柔和静态液态渐变，进一步省电"
                                       isOn:[WGPCommon boolForKey:kWGPPrefBackdropAnimate defaultValue:YES]
                                   keywords:nil
                                   onChange:^(BOOL isOn) {
            [[NSUserDefaults standardUserDefaults] setBool:isOn forKey:kWGPPrefBackdropAnimate];
            [[NSUserDefaults standardUserDefaults] synchronize];
            [weakSelf refreshPreviewCard];
            [[WGPBackdropEngine shared] refreshActiveBackdrop];
        }],
    ];
    [self addCardGroup:[[WGPGlassCardGroup alloc] initWithTitle:@"背景总控" footer:nil items:mainRows]];

    // Presets list
    NSInteger curIdx = [WGPCommon integerForKey:kWGPPrefBackdropPresetIdx defaultValue:0];
    NSArray<NSString *> *names = [WGPBackdropEngine presetNames];
    NSMutableArray<WGPGlassRowItem *> *presetRows = [NSMutableArray array];
    for (NSInteger i = 0; i < (NSInteger)names.count; i++) {
        BOOL sel = (i == curIdx);
        WGPGlassRowItem *it = [WGPGlassRowItem navItemWithIcon:(sel ? @"checkmark.circle.fill" : (i == 7 ? @"photo" : @"aqi.medium"))
                                                         title:names[i]
                                                      subtitle:(i == 7 ? ([[WGPBackdropEngine shared] hasCustomWallpaper] ? @"已导入本地壁纸" : @"尚未导入，点下方相册/文件导入") : nil)
                                                        detail:(sel ? @"当前使用" : nil)
                                                      keywords:nil
                                                         onTap:^{
            NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
            [ud setBool:YES forKey:kWGPPrefBackdropEnabled];
            [ud setInteger:i forKey:kWGPPrefBackdropPresetIdx];
            [ud synchronize];
            [[WGPBackdropEngine shared] refreshActiveBackdrop];
            [weakSelf rebuildUI];
        }];
        it.showChevron = NO;
        if (sel) it.iconTintColor = [UIColor systemBlueColor];
        [presetRows addObject:it];
    }
    [self addCardGroup:[[WGPGlassCardGroup alloc] initWithTitle:@"7 套极光流体 + 本地自定义壁纸" footer:nil items:presetRows]];

    // Custom wallpaper import + blur/dim sliders
    UIView *slCard = [[UIView alloc] init];
    slCard.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    slCard.layer.cornerRadius = 22.0;
    UIStackView *st = [[UIStackView alloc] init];
    st.axis = UILayoutConstraintAxisVertical;
    st.spacing = 12.0;
    st.translatesAutoresizingMaskIntoConstraints = NO;
    [slCard addSubview:st];
    [NSLayoutConstraint activateConstraints:@[
        [st.topAnchor constraintEqualToAnchor:slCard.topAnchor constant:14],
        [st.bottomAnchor constraintEqualToAnchor:slCard.bottomAnchor constant:-14],
        [st.leadingAnchor constraintEqualToAnchor:slCard.leadingAnchor constant:16],
        [st.trailingAnchor constraintEqualToAnchor:slCard.trailingAnchor constant:-16],
    ]];

    UIStackView *btnRow = [[UIStackView alloc] init];
    btnRow.axis = UILayoutConstraintAxisHorizontal;
    btnRow.distribution = UIStackViewDistributionFillEqually;
    btnRow.spacing = 8.0;
    UIButton *pBtn = [WGPCommon makeGlassPillButtonWithTitle:@"相册选壁纸" filled:YES];
    [pBtn addTarget:self action:@selector(onPickPhoto) forControlEvents:UIControlEventTouchUpInside];
    UIButton *fBtn = [WGPCommon makeGlassPillButtonWithTitle:@"文件 App 选图" filled:NO];
    [fBtn addTarget:self action:@selector(onPickFile) forControlEvents:UIControlEventTouchUpInside];
    UIButton *cBtn = [WGPCommon makeGlassPillButtonWithTitle:@"清除" filled:NO];
    [cBtn setTitleColor:[UIColor systemRedColor] forState:UIControlStateNormal];
    [cBtn addTarget:self action:@selector(onClearWallpaper) forControlEvents:UIControlEventTouchUpInside];
    [btnRow addArrangedSubview:pBtn];
    [btnRow addArrangedSubview:fBtn];
    [btnRow addArrangedSubview:cBtn];
    [st addArrangedSubview:btnRow];

    float blurV = (float)[WGPCommon doubleForKey:kWGPPrefBackdropBlur defaultValue:0.25];
    UILabel *bLbl = [[UILabel alloc] init];
    bLbl.text = [NSString stringWithFormat:@"景深毛玻璃模糊度：%.0f%%", blurV * 100.0];
    bLbl.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
    self.blurLbl = bLbl;
    UISlider *bSl = [[UISlider alloc] init];
    bSl.minimumValue = 0.0; bSl.maximumValue = 1.0; bSl.value = blurV;
    bSl.tag = 1;
    [bSl addTarget:self action:@selector(onBackdropSlider:) forControlEvents:UIControlEventValueChanged];
    [st addArrangedSubview:bLbl];
    [st addArrangedSubview:bSl];

    float dimV = (float)[WGPCommon doubleForKey:kWGPPrefBackdropDim defaultValue:0.12];
    UILabel *dLbl = [[UILabel alloc] init];
    dLbl.text = [NSString stringWithFormat:@"暗角压暗保护（防文字刺眼）：%.0f%%", dimV * 100.0];
    dLbl.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
    self.dimLbl = dLbl;
    UISlider *dSl = [[UISlider alloc] init];
    dSl.minimumValue = 0.0; dSl.maximumValue = 0.65; dSl.value = dimV;
    dSl.tag = 2;
    [dSl addTarget:self action:@selector(onBackdropSlider:) forControlEvents:UIControlEventValueChanged];
    [st addArrangedSubview:dLbl];
    [st addArrangedSubview:dSl];

    [self addCustomCardView:slCard];
}

- (void)onBackdropSlider:(UISlider *)sl {
    if (sl.tag == 1) {
        [[NSUserDefaults standardUserDefaults] setDouble:sl.value forKey:kWGPPrefBackdropBlur];
        self.blurLbl.text = [NSString stringWithFormat:@"景深毛玻璃模糊度：%.0f%%", sl.value * 100.0];
    } else {
        [[NSUserDefaults standardUserDefaults] setDouble:sl.value forKey:kWGPPrefBackdropDim];
        self.dimLbl.text = [NSString stringWithFormat:@"暗角压暗保护（防文字刺眼）：%.0f%%", sl.value * 100.0];
    }
    [self refreshPreviewCard];
    [[WGPBackdropEngine shared] refreshActiveBackdrop];
}

- (void)onPickPhoto {
    PHPickerConfiguration *cfg = [[PHPickerConfiguration alloc] init];
    cfg.filter = [PHPickerFilter imagesFilter];
    cfg.selectionLimit = 1;
    PHPickerViewController *p = [[PHPickerViewController alloc] initWithConfiguration:cfg];
    p.delegate = self;
    [self presentViewController:p animated:YES completion:nil];
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    PHPickerResult *r = results.firstObject;
    if (!r) return;
    __weak WGPBackdropStudioViewController *weakSelf = self;
    if ([r.itemProvider hasItemConformingToTypeIdentifier:UTTypeImage.identifier]) {
        [r.itemProvider loadDataRepresentationForTypeIdentifier:UTTypeImage.identifier completionHandler:^(NSData * _Nullable data, NSError * _Nullable error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                UIImage *img = data ? [UIImage imageWithData:data] : nil;
                if (img && [[WGPBackdropEngine shared] saveCustomWallpaper:img error:nil]) {
                    [weakSelf rebuildUI];
                    [WGPCommon showToast:@"自定义壁纸已导入并应用"];
                }
            });
        }];
    }
}

- (void)onPickFile {
    UIDocumentPickerViewController *dp = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeImage]];
    dp.delegate = self;
    [self presentViewController:dp animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *u = urls.firstObject;
    if (!u) return;
    if ([[WGPBackdropEngine shared] importCustomWallpaperFromURL:u error:nil]) {
        [self rebuildUI];
        [WGPCommon showToast:@"自定义壁纸已导入并应用"];
    }
}

- (void)onClearWallpaper {
    [[WGPBackdropEngine shared] removeCustomWallpaper];
    [self rebuildUI];
    [WGPCommon showToast:@"已清除自定义壁纸"];
}

@end

#pragma mark - 2. WGPAIPageViewController

@implementation WGPAIPageViewController

- (instancetype)init {
    return [super initWithPageTitle:@"AI 聊天副驾" rightTitle:@"拉取模型" showSearchBar:NO];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self rebuildUI];
}

- (void)onNavRightTapped {
    __weak WGPAIPageViewController *weakSelf = self;
    [[WGPAICopilot shared] presentModelPickerFromViewController:self onSelected:^(__unused NSString *modelID) {
        [weakSelf rebuildUI];
    }];
}

- (void)rebuildUI {
    [self clearContentStack];
    __weak WGPAIPageViewController *weakSelf = self;

    NSString *key = [WGPCommon stringForKey:kWGPPrefAIAPIKey defaultValue:@""];
    NSString *model = [WGPCommon stringForKey:kWGPPrefAIModel defaultValue:@"deepseek-chat"];
    NSUInteger cachedCnt = [[WGPAICopilot shared] cachedModelList].count;

    NSArray<WGPGlassRowItem *> *cfgRows = @[
        [WGPGlassRowItem navItemWithIcon:@"arrow.triangle.2.circlepath.circle"
                                   title:@"一键拉取并选择可用模型"
                                subtitle:@"自动请求 /models（兼容 OpenAI / Gemini / DeepSeek / Ollama），支持实时搜索"
                                  detail:(cachedCnt > 0 ? [NSString stringWithFormat:@"%lu 个", (unsigned long)cachedCnt] : @"点此拉取")
                                keywords:nil
                                   onTap:^{
            [weakSelf onNavRightTapped];
        }],
        [WGPGlassRowItem navItemWithIcon:@"key.fill"
                                   title:@"API 地址、Key 与当前模型"
                                subtitle:[WGPCommon stringForKey:kWGPPrefAIBaseURL defaultValue:@"未配置"]
                                  detail:(key.length > 0 ? model : @"未填 Key")
                                keywords:nil
                                   onTap:^{
            [weakSelf showAIConfigDialog];
        }],
        [WGPGlassRowItem navItemWithIcon:@"server.rack"
                                   title:@"常用模型厂商一键模板"
                                subtitle:@"DeepSeek / OpenAI / Gemini / 硅基流动 / OpenRouter / Ollama"
                                  detail:@"快填"
                                keywords:nil
                                   onTap:^{
            [weakSelf showProviderTemplates];
        }],
        [WGPGlassRowItem switchItemWithIcon:@"bolt.horizontal.fill"
                                      title:@"开启 SSE 逐字流式打字机输出"
                                   subtitle:@"首字秒出，兼容深度思考模型的思考过程展示与中途停止"
                                       isOn:[WGPCommon boolForKey:kWGPPrefAIStreamEnabled defaultValue:YES]
                                   keywords:nil
                                   onChange:^(BOOL isOn) {
            [[NSUserDefaults standardUserDefaults] setBool:isOn forKey:kWGPPrefAIStreamEnabled];
            [[NSUserDefaults standardUserDefaults] synchronize];
        }],
        [WGPGlassRowItem navItemWithIcon:@"antenna.radiowaves.left.and.right"
                                   title:@"测试当前接口连通性"
                                subtitle:@"发送极简探针验证 Key 与模型名是否可用"
                                  detail:@"测试"
                                keywords:nil
                                   onTap:^{
            [WGPCommon showToast:@"正在测试连通性..."];
            [[WGPAICopilot shared] testConnectionWithCompletion:^(NSString * _Nullable reply, NSError * _Nullable error) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (error) [weakSelf presentAlertWithTitle:@"连接失败" message:error.localizedDescription ?: @"未知错误"];
                    else [weakSelf presentAlertWithTitle:@"连接成功" message:[NSString stringWithFormat:@"模型回复：%@", reply]];
                });
            }];
        }],
    ];
    [self addCardGroup:[[WGPGlassCardGroup alloc] initWithTitle:@"接口与一键模型拉取" footer:nil items:cfgRows]];

    NSArray<WGPGlassRowItem *> *toolRows = @[
        [WGPGlassRowItem navItemWithIcon:@"sparkles.rectangle.stack"
                                   title:@"立即打开 AI 快捷面板"
                                subtitle:@"流式摘要 / 3条候选秒回 / 草稿润色翻译 / 日程提取"
                                  detail:nil
                                keywords:nil
                                   onTap:^{
            [[WGPAICopilot shared] presentChatActionSheetForChatVC:[WGPWeChatBridge currentChatViewController]];
        }],
        [WGPGlassRowItem navItemWithIcon:@"eye.circle"
                                   title:@"AI 多模态识图问答（Vision）"
                                subtitle:@"直接识别剪贴板或相册截图，支持外语翻译与长图总结"
                                  detail:nil
                                keywords:nil
                                   onTap:^{
            [[WGPAICopilot shared] presentVisionAnalysisMenuForChatVC:[WGPWeChatBridge currentChatViewController]];
        }],
        [WGPGlassRowItem navItemWithIcon:@"person.crop.circle.badge.plus"
                                   title:@"管理快捷人设与语气胶囊"
                                subtitle:[NSString stringWithFormat:@"当前共有 %lu 套秒回人设（支持自定义新增/删除）", (unsigned long)[[WGPAICopilot shared] allPersonas].count]
                                  detail:nil
                                keywords:nil
                                   onTap:^{
            [weakSelf showManagePersonasSheet];
        }],
        [WGPGlassRowItem navItemWithIcon:@"text.alignleft"
                                   title:@"默认群聊总结条数"
                                subtitle:@"摘要当前聊天时读取的近期消息数量"
                                  detail:[NSString stringWithFormat:@"%ld 条", (long)[WGPCommon integerForKey:kWGPPrefAISummaryCount defaultValue:60]]
                                keywords:nil
                                   onTap:^{
            [weakSelf showSummaryCountSheet];
        }],
    ];
    [self addCardGroup:[[WGPGlassCardGroup alloc] initWithTitle:@"AI 副驾 2.0 能力" footer:@"提示：配置好 Base URL 和 API Key 后，点右上角「拉取模型」可直接列出全部可用模型，免去手输模型 ID。" items:toolRows]];
}

- (void)showProviderTemplates {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"一键填入厂商 Base URL" message:@"选完后补充 API Key，再点「一键拉取模型」即可" preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray<NSArray<NSString *> *> *ps = @[
        @[@"DeepSeek 官方", @"https://api.deepseek.com/v1", @"deepseek-chat"],
        @[@"OpenAI 官方", @"https://api.openai.com/v1", @"gpt-4o-mini"],
        @[@"Google Gemini (OpenAI 兼容)", @"https://generativelanguage.googleapis.com/v1beta/openai", @"gemini-2.5-flash"],
        @[@"硅基流动 SiliconFlow", @"https://api.siliconflow.cn/v1", @"Qwen/Qwen2.5-72B-Instruct"],
        @[@"OpenRouter 聚合", @"https://openrouter.ai/api/v1", @"google/gemini-2.5-flash"],
        @[@"局域网 Ollama (免 Key)", @"http://192.168.1.100:11434/v1", @"qwen2.5:14b"],
    ];
    for (NSArray<NSString *> *p in ps) {
        [ac addAction:[UIAlertAction actionWithTitle:p[0] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
            [ud setObject:p[1] forKey:kWGPPrefAIBaseURL];
            [ud setObject:p[2] forKey:kWGPPrefAIModel];
            [ud synchronize];
            [self rebuildUI];
            [self showAIConfigDialog];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentControllerSafely:ac];
}

- (void)showAIConfigDialog {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"配置 AI 接口" message:@"填好后可点「保存并拉取模型」自动列出模型" preferredStyle:UIAlertControllerStyleAlert];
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
        tf.placeholder = @"当前模型名（可留空直接点拉取）";
        tf.text = [WGPCommon stringForKey:kWGPPrefAIModel defaultValue:@""];
    }];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"仅保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        [ud setObject:(ac.textFields[0].text ?: @"") forKey:kWGPPrefAIBaseURL];
        [ud setObject:(ac.textFields[1].text ?: @"") forKey:kWGPPrefAIAPIKey];
        if (ac.textFields[2].text.length > 0) [ud setObject:ac.textFields[2].text forKey:kWGPPrefAIModel];
        [ud synchronize];
        [self rebuildUI];
        [WGPCommon showToast:@"AI 配置已保存"];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"保存并一键拉取模型" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        [ud setObject:(ac.textFields[0].text ?: @"") forKey:kWGPPrefAIBaseURL];
        [ud setObject:(ac.textFields[1].text ?: @"") forKey:kWGPPrefAIAPIKey];
        if (ac.textFields[2].text.length > 0) [ud setObject:ac.textFields[2].text forKey:kWGPPrefAIModel];
        [ud synchronize];
        [self rebuildUI];
        [self onNavRightTapped];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)showSummaryCountSheet {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"默认总结消息条数" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSNumber *n in @[@30, @60, @100, @150, @200]) {
        [ac addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"最近 %@ 条", n] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            [[NSUserDefaults standardUserDefaults] setInteger:n.integerValue forKey:kWGPPrefAISummaryCount];
            [self rebuildUI];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentControllerSafely:ac];
}

- (void)showManagePersonasSheet {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"管理快捷秒回人设" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [ac addAction:[UIAlertAction actionWithTitle:@"新增自定义人设..." style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        UIAlertController *dlg = [UIAlertController alertControllerWithTitle:@"新增快捷人设" message:nil preferredStyle:UIAlertControllerStyleAlert];
        [dlg addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"人设名称（如：霸道总裁 / 温柔哄睡）"; }];
        [dlg addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"语气描述（如：言简意赅、宠溺自然）"; }];
        [dlg addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [dlg addAction:[UIAlertAction actionWithTitle:@"添加" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *ba) {
            [[WGPAICopilot shared] addCustomPersonaName:(dlg.textFields[0].text ?: @"") prompt:(dlg.textFields[1].text ?: @"")];
            [self rebuildUI];
            [WGPCommon showToast:@"已添加自定义人设"];
        }]];
        [self presentViewController:dlg animated:YES completion:nil];
    }]];
    NSArray *custom = [[NSUserDefaults standardUserDefaults] arrayForKey:kWGPPrefAICustomPersonas];
    if ([custom isKindOfClass:[NSArray class]] && custom.count > 0) {
        for (NSInteger i = 0; i < (NSInteger)custom.count; i++) {
            NSDictionary *d = custom[(NSUInteger)i];
            [ac addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"删除「%@」", d[@"name"] ?: @"自定义"] style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *da) {
                [[WGPAICopilot shared] removeCustomPersonaAtCustomIndex:i];
                [self rebuildUI];
            }]];
        }
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentControllerSafely:ac];
}

@end

#pragma mark - 3. WGPPrivacyPageViewController

@implementation WGPPrivacyPageViewController

- (instancetype)init {
    return [super initWithPageTitle:@"隐私与防误发护盾" rightTitle:nil showSearchBar:NO];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self rebuildUI];
}

- (void)rebuildUI {
    [self clearContentStack];
    __weak WGPPrivacyPageViewController *weakSelf = self;

    UIViewController *curChat = [WGPWeChatBridge currentChatViewController];
    NSString *curID = curChat ? [WGPWeChatBridge chatIDForViewController:curChat] : nil;
    NSString *curTitle = curChat ? [WGPWeChatBridge chatTitleForViewController:curChat] : nil;

    if (curID.length > 0) {
        BOOL sendOn = [[WGPPrivacyGuard shared] isSendConfirmEnabledForChatID:curID];
        BOOL lockOn = [[WGPPrivacyGuard shared] isFaceIDLockedForChatID:curID];
        NSArray<WGPGlassRowItem *> *curRows = @[
            [WGPGlassRowItem switchItemWithIcon:@"exclamationmark.shield"
                                          title:[NSString stringWithFormat:@"保护「%@」防发错群", curTitle]
                                       subtitle:@"发消息前弹窗二次确认，防止工作群/大群误发社死"
                                           isOn:sendOn
                                       keywords:nil
                                       onChange:^(BOOL isOn) {
                [[WGPPrivacyGuard shared] setSendConfirm:isOn forChatID:curID title:curTitle ?: curID];
                [weakSelf rebuildUI];
            }],
            [WGPGlassRowItem switchItemWithIcon:@"faceid"
                                          title:[NSString stringWithFormat:@"锁定「%@」需要面容解锁", curTitle]
                                       subtitle:@"进入该会话自动覆盖毛玻璃锁屏，离开或退后台自动重锁"
                                           isOn:lockOn
                                       keywords:nil
                                       onChange:^(BOOL isOn) {
                [[WGPPrivacyGuard shared] setFaceIDLocked:isOn forChatID:curID title:curTitle ?: curID];
                [weakSelf rebuildUI];
            }],
        ];
        [self addCardGroup:[[WGPGlassCardGroup alloc] initWithTitle:@"当前正在查看的会话" footer:nil items:curRows]];
    }

    NSArray<WGPGlassRowItem *> *shotRows = @[
        [WGPGlassRowItem navItemWithIcon:@"camera.viewfinder"
                                   title:@"立即生成脱敏隐私截图"
                                subtitle:@"自动抹除当前微信画面的头像与昵称，一键分享或存相册"
                                  detail:@"截屏"
                                keywords:nil
                                   onTap:^{
            [weakSelf dismissViewControllerAnimated:YES completion:^{
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    [[WGPPrivacyGuard shared] captureAnonymizedScreenshotFromChatVC:[WGPWeChatBridge currentChatViewController]];
                });
            }];
        }],
        [WGPGlassRowItem switchItemWithIcon:@"person.fill.questionmark"
                                      title:@"脱敏截图同时隐藏标题与群昵称"
                                   subtitle:@"关闭则仅对头像打码，保留文字昵称"
                                       isOn:[WGPCommon boolForKey:kWGPPrefPrivacyBlurNicknames defaultValue:YES]
                                   keywords:nil
                                   onChange:^(BOOL isOn) {
            [[NSUserDefaults standardUserDefaults] setBool:isOn forKey:kWGPPrefPrivacyBlurNicknames];
            [[NSUserDefaults standardUserDefaults] synchronize];
        }],
    ];
    [self addCardGroup:[[WGPGlassCardGroup alloc] initWithTitle:@"一键隐私脱敏截图" footer:nil items:shotRows]];

    // Manage existing protected lists
    NSDictionary<NSString *, NSString *> *sendMap = [[WGPPrivacyGuard shared] allSendConfirmChats];
    NSDictionary<NSString *, NSString *> *lockMap = [[WGPPrivacyGuard shared] allFaceIDLockedChats];
    NSMutableArray<WGPGlassRowItem *> *mgrRows = [NSMutableArray array];

    for (NSString *cid in sendMap.allKeys) {
        [mgrRows addObject:[WGPGlassRowItem navItemWithIcon:@"exclamationmark.triangle"
                                                      title:sendMap[cid]
                                                   subtitle:[NSString stringWithFormat:@"防发错群保护中（点此移除）· %@", cid]
                                                     detail:@"移除"
                                                   keywords:nil
                                                      onTap:^{
            [[WGPPrivacyGuard shared] setSendConfirm:NO forChatID:cid title:@""];
            [weakSelf rebuildUI];
        }]];
    }
    for (NSString *cid in lockMap.allKeys) {
        [mgrRows addObject:[WGPGlassRowItem navItemWithIcon:@"lock.fill"
                                                      title:lockMap[cid]
                                                   subtitle:[NSString stringWithFormat:@"面容 ID 加锁中（点此解除）· %@", cid]
                                                     detail:@"解除"
                                                   keywords:nil
                                                      onTap:^{
            [[WGPPrivacyGuard shared] setFaceIDLocked:NO forChatID:cid title:@""];
            [weakSelf rebuildUI];
        }]];
    }
    if (mgrRows.count == 0) {
        [mgrRows addObject:[WGPGlassRowItem navItemWithIcon:@"info.circle"
                                                      title:@"尚未添加受保护会话"
                                                   subtitle:@"请先进入任意微信单聊/群聊，再三指双击打开本页即可一键加入"
                                                     detail:nil
                                                   keywords:nil
                                                      onTap:^{}]];
    }
    [self addCardGroup:[[WGPGlassCardGroup alloc] initWithTitle:@"已受保护会话管理" footer:nil items:mgrRows]];
}

@end

#pragma mark - 4. WGPMotionPageViewController

@implementation WGPMotionPageViewController

- (instancetype)init {
    return [super initWithPageTitle:@"微交互与触感" rightTitle:nil showSearchBar:NO];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self rebuildUI];
}

- (void)rebuildUI {
    [self clearContentStack];
    __weak WGPMotionPageViewController *weakSelf = self;

    NSArray<NSString *> *popLabels = @[@"轻柔微弹", @"标准灵动", @"果冻Q弹"];
    NSInteger popStr = MAX(0, MIN(2, [WGPCommon integerForKey:kWGPPrefMotionPopStrength defaultValue:1]));
    NSArray<NSString *> *hapLabels = @[@"细腻 Soft", @"轻脆 Light", @"沉稳 Medium"];
    NSInteger hapStr = MAX(0, MIN(2, [WGPCommon integerForKey:kWGPPrefHapticsStyle defaultValue:0]));

    NSArray<WGPGlassRowItem *> *motionRows = @[
        [WGPGlassRowItem switchItemWithIcon:@"sparkles.tv"
                                      title:@"消息气泡弹簧入场动效"
                                   subtitle:@"收发或滚动入屏时呈现柔和的 iOS 弹簧缩放浮现（低电量自动关闭）"
                                       isOn:[WGPCommon boolForKey:kWGPPrefMotionBubblePop defaultValue:NO]
                                   keywords:nil
                                   onChange:^(BOOL isOn) {
            [[NSUserDefaults standardUserDefaults] setBool:isOn forKey:kWGPPrefMotionBubblePop];
            [[NSUserDefaults standardUserDefaults] synchronize];
        }],
        [WGPGlassRowItem navItemWithIcon:@"slider.horizontal.3"
                                   title:@"弹入动效阻尼强度"
                                subtitle:@"调整气泡弹簧缩放幅度与阻尼手感"
                                  detail:popLabels[popStr]
                                keywords:nil
                                   onTap:^{
            NSInteger nxt = (popStr + 1) % 3;
            [[NSUserDefaults standardUserDefaults] setInteger:nxt forKey:kWGPPrefMotionPopStrength];
            [[NSUserDefaults standardUserDefaults] synchronize];
            [weakSelf rebuildUI];
        }],
        [WGPGlassRowItem switchItemWithIcon:@"rectangle.and.pencil.and.ellipsis"
                                      title:@"底部输入栏呼吸流光细边"
                                   subtitle:@"自动取当前我方气泡主色调，给聊天输入框加上柔和液态光边"
                                       isOn:[WGPCommon boolForKey:kWGPPrefInputBarGlow defaultValue:NO]
                                   keywords:nil
                                   onChange:^(BOOL isOn) {
            [[NSUserDefaults standardUserDefaults] setBool:isOn forKey:kWGPPrefInputBarGlow];
            [[NSUserDefaults standardUserDefaults] synchronize];
            [[WGPMotionHaptics shared] refreshInputBarGlow];
        }],
    ];
    [self addCardGroup:[[WGPGlassCardGroup alloc] initWithTitle:@"液态动效与流光" footer:nil items:motionRows]];

    NSArray<WGPGlassRowItem *> *hapRows = @[
        [WGPGlassRowItem switchItemWithIcon:@"iphone.radiowaves.left.and.right"
                                      title:@"切换底部 Tab 线性马达触感"
                                   subtitle:@"在微信 / 通讯录 / 发现 / 我 之间切换时给予细腻震动"
                                       isOn:[WGPCommon boolForKey:kWGPPrefHapticsTabSwitch defaultValue:NO]
                                   keywords:nil
                                   onChange:^(BOOL isOn) {
            [[NSUserDefaults standardUserDefaults] setBool:isOn forKey:kWGPPrefHapticsTabSwitch];
            [[NSUserDefaults standardUserDefaults] synchronize];
            if (isOn) [[WGPMotionHaptics shared] triggerConfiguredHaptic];
        }],
        [WGPGlassRowItem switchItemWithIcon:@"paperplane.fill"
                                      title:@"发送聊天消息触感反馈"
                                   subtitle:@"每次点击发送键时伴随一次清脆 Taptic 震动"
                                       isOn:[WGPCommon boolForKey:kWGPPrefHapticsSendMsg defaultValue:NO]
                                   keywords:nil
                                   onChange:^(BOOL isOn) {
            [[NSUserDefaults standardUserDefaults] setBool:isOn forKey:kWGPPrefHapticsSendMsg];
            [[NSUserDefaults standardUserDefaults] synchronize];
            if (isOn) [[WGPMotionHaptics shared] triggerConfiguredHaptic];
        }],
        [WGPGlassRowItem navItemWithIcon:@"hand.tap.fill"
                                   title:@"Taptic 马达震动档位"
                                subtitle:@"点击循环切换并即时试震感受手感"
                                  detail:hapLabels[hapStr]
                                keywords:nil
                                   onTap:^{
            NSInteger nxt = (hapStr + 1) % 3;
            [[NSUserDefaults standardUserDefaults] setInteger:nxt forKey:kWGPPrefHapticsStyle];
            [[NSUserDefaults standardUserDefaults] synchronize];
            [[WGPMotionHaptics shared] triggerConfiguredHaptic];
            [weakSelf rebuildUI];
        }],
    ];
    [self addCardGroup:[[WGPGlassCardGroup alloc] initWithTitle:@"全局 Taptic Engine 触感" footer:nil items:hapRows]];
}

@end

#pragma mark - 5. WGPExportTodoPageViewController

@implementation WGPExportTodoPageViewController

- (instancetype)init {
    return [super initWithPageTitle:@"导出与日程待办" rightTitle:@"新增" showSearchBar:NO];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self rebuildUI];
}

- (void)onNavRightTapped {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"手动添加本地待办" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"待办标题"; }];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"时间备注（如 明天 19:00，可选）"; }];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [[WGPExportAndCalendar shared] addLocalTodoTitle:(ac.textFields[0].text ?: @"") due:(ac.textFields[1].text ?: @"") note:@""];
        [self rebuildUI];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)rebuildUI {
    [self clearContentStack];
    __weak WGPExportTodoPageViewController *weakSelf = self;

    NSArray<WGPGlassRowItem *> *actions = @[
        [WGPGlassRowItem navItemWithIcon:@"photo.on.rectangle.angled"
                                   title:@"导出当前聊天记录（长图 / MD / TXT）"
                                subtitle:@"支持生成液态玻璃排版分享长图，并自动留档在文件 App"
                                  detail:@"导出"
                                keywords:nil
                                   onTap:^{
            [[WGPExportAndCalendar shared] presentExportMenuForChatVC:[WGPWeChatBridge currentChatViewController]];
        }],
        [WGPGlassRowItem navItemWithIcon:@"calendar.badge.plus"
                                   title:@"AI 提取当前聊天日程与待办"
                                subtitle:@"智能识别约定时间地点，一键写入系统日历或导出 .ics"
                                  detail:@"提取"
                                keywords:nil
                                   onTap:^{
            [[WGPExportAndCalendar shared] extractTodosAndScheduleFromChatVC:[WGPWeChatBridge currentChatViewController]];
        }],
    ];
    [self addCardGroup:[[WGPGlassCardGroup alloc] initWithTitle:@"当前会话一键处理" footer:nil items:actions]];

    NSArray<NSDictionary<NSString *, id> *> *todos = [[WGPExportAndCalendar shared] savedTodos];
    NSMutableArray<WGPGlassRowItem *> *todoRows = [NSMutableArray array];
    for (NSUInteger i = 0; i < todos.count; i++) {
        NSDictionary *d = todos[i];
        BOOL done = [d[@"done"] boolValue];
        NSString *sub = [d[@"due"] length] > 0 ? [NSString stringWithFormat:@"%@ · %@", d[@"due"], d[@"note"] ?: @""] : (d[@"note"] ?: @"点击切换完成 / 写入日历");
        WGPGlassRowItem *it = [WGPGlassRowItem navItemWithIcon:(done ? @"checkmark.circle.fill" : @"circle")
                                                         title:d[@"title"] ?: @"待办"
                                                      subtitle:sub
                                                        detail:(done ? @"已完成" : @"待办")
                                                      keywords:nil
                                                         onTap:^{
            UIAlertController *ac = [UIAlertController alertControllerWithTitle:d[@"title"] message:sub preferredStyle:UIAlertControllerStyleActionSheet];
            [ac addAction:[UIAlertAction actionWithTitle:(done ? @"标为未完成" : @"标为已完成") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
                [[WGPExportAndCalendar shared] toggleTodoDoneAtIndex:i];
                [weakSelf rebuildUI];
            }]];
            [ac addAction:[UIAlertAction actionWithTitle:@"添加到 iOS 日历 / 导出 .ics" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
                [[WGPExportAndCalendar shared] exportEventToCalendarOrICSWithTitle:(d[@"title"] ?: @"待办")
                                                                         startDate:[[NSDate date] dateByAddingTimeInterval:3600]
                                                                          location:nil
                                                                             notes:d[@"note"]];
            }]];
            [ac addAction:[UIAlertAction actionWithTitle:@"删除此待办" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
                [[WGPExportAndCalendar shared] deleteTodoAtIndex:i];
                [weakSelf rebuildUI];
            }]];
            [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
            [weakSelf presentControllerSafely:ac];
        }];
        if (done) it.iconTintColor = [UIColor systemGreenColor];
        [todoRows addObject:it];
    }
    if (todoRows.count == 0) {
        [todoRows addObject:[WGPGlassRowItem navItemWithIcon:@"checklist"
                                                       title:@"暂无已保存的本地待办"
                                                    subtitle:@"在聊天页点 AI+ 提取日程，或点右上角「新增」手动记录"
                                                      detail:nil
                                                    keywords:nil
                                                       onTap:^{}]];
    }
    [self addCardGroup:[[WGPGlassCardGroup alloc] initWithTitle:[NSString stringWithFormat:@"本地待办清单 (%lu)", (unsigned long)todos.count] footer:nil items:todoRows]];
}

@end

#pragma mark - 6. WGPBackupPageViewController

@implementation WGPBackupPageViewController

- (instancetype)init {
    return [super initWithPageTitle:@"主题快照与云同步" rightTitle:nil showSearchBar:NO];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self rebuildUI];
}

- (void)rebuildUI {
    [self clearContentStack];
    __weak WGPBackupPageViewController *weakSelf = self;

    NSArray<WGPGlassRowItem *> *rows = @[
        [WGPGlassRowItem navItemWithIcon:@"camera.filters"
                                   title:@"保存当前整套配置为命名快照"
                                subtitle:@"含 WCGlass 外观 + WCGlassPlus 气泡/极光/动效配置"
                                  detail:[NSString stringWithFormat:@"已存 %lu 套", (unsigned long)[WGPBackupManager shared].savedPresetNames.count]
                                keywords:nil
                                   onTap:^{ [weakSelf showSavePresetDialog]; }],
        [WGPGlassRowItem navItemWithIcon:@"square.stack.3d.up"
                                   title:@"切换 / 管理已存主题快照"
                                subtitle:@"一键应用整套主题，或删除旧快照"
                                  detail:@"换肤"
                                keywords:nil
                                   onTap:^{ [weakSelf showManagePresetsSheet]; }],
        [WGPGlassRowItem switchItemWithIcon:@"circle.lefthalf.filled"
                                      title:@"跟随系统浅色 / 深色自动切快照"
                                   subtitle:@"日落夜间自动切暗黑玻璃主题，白天自动切清透浅色"
                                       isOn:[WGPCommon boolForKey:kWGPPrefAutoThemeSwitchEnabled defaultValue:NO]
                                   keywords:nil
                                   onChange:^(BOOL isOn) {
            [[NSUserDefaults standardUserDefaults] setBool:isOn forKey:kWGPPrefAutoThemeSwitchEnabled];
            [[NSUserDefaults standardUserDefaults] synchronize];
        }],
        [WGPGlassRowItem navItemWithIcon:@"sun.max"
                                   title:@"绑定日间 / 夜间预设"
                                subtitle:[NSString stringWithFormat:@"日间：%@  /  夜间：%@",
                                          [WGPCommon stringForKey:kWGPPrefLightPresetName defaultValue:@"未设"],
                                          [WGPCommon stringForKey:kWGPPrefDarkPresetName defaultValue:@"未设"]]
                                  detail:@"绑定"
                                keywords:nil
                                   onTap:^{ [weakSelf showBindDayNightSheet]; }],
        [WGPGlassRowItem navItemWithIcon:@"doc.badge.arrow.up"
                                   title:@"本地导出 / 导入 .wgpbackup"
                                subtitle:@"导出至文件 App / iCloud Drive 或跨设备恢复"
                                  detail:@"文件"
                                keywords:nil
                                   onTap:^{ [weakSelf showLocalBackupSheet]; }],
        [WGPGlassRowItem navItemWithIcon:@"icloud.and.arrow.up"
                                   title:@"WebDAV 云端配置同步"
                                subtitle:@"支持坚果云 / Alist / Nextcloud / 群晖一键推拉"
                                  detail:([WGPCommon stringForKey:kWGPPrefWebDAVURL defaultValue:@""].length > 0 ? @"已配" : @"未设")
                                keywords:nil
                                   onTap:^{ [weakSelf showWebDAVSheet]; }],
    ];
    [self addCardGroup:[[WGPGlassCardGroup alloc] initWithTitle:@"快照与备份管理" footer:nil items:rows]];
}

- (void)showSavePresetDialog {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"保存主题快照" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"快照名称（如：日间冰透 / 暗黑极光）"; }];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *n = [ac.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (n.length > 0 && [[WGPBackupManager shared] saveCurrentAsPresetNamed:n]) {
            [self rebuildUI];
            [WGPCommon showToast:[NSString stringWithFormat:@"已保存预设「%@」", n]];
        }
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)showManagePresetsSheet {
    NSArray<NSString *> *names = [[WGPBackupManager shared] savedPresetNames];
    if (names.count == 0) { [WGPCommon showToast:@"请先保存至少一套快照"]; return; }
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"切换或删除快照" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *n in names) {
        [ac addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"应用「%@」", n] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            if ([[WGPBackupManager shared] applyPresetNamed:n]) {
                [[WGPBubbleEngine shared] refreshVisibleChatBubbles];
                [[WGPBackdropEngine shared] refreshActiveBackdrop];
                [WGPCommon showToast:[NSString stringWithFormat:@"已应用「%@」", n]];
            }
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"删除某个快照..." style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
        UIAlertController *del = [UIAlertController alertControllerWithTitle:@"选择要删除的快照" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
        for (NSString *n in names) {
            [del addAction:[UIAlertAction actionWithTitle:n style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *da) {
                [[WGPBackupManager shared] deletePresetNamed:n];
                [self rebuildUI];
            }]];
        }
        [del addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [self presentControllerSafely:del];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentControllerSafely:ac];
}

- (void)showBindDayNightSheet {
    NSArray<NSString *> *names = [[WGPBackupManager shared] savedPresetNames];
    if (names.count == 0) { [WGPCommon showToast:@"请先保存至少一套快照"]; return; }
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"绑定昼夜自动快照" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [ac addAction:[UIAlertAction actionWithTitle:@"设置日间（浅色）预设" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [self pickPresetForKey:kWGPPrefLightPresetName title:@"选择浅色预设"];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"设置夜间（深色）预设" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [self pickPresetForKey:kWGPPrefDarkPresetName title:@"选择深色预设"];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentControllerSafely:ac];
}

- (void)pickPresetForKey:(NSString *)key title:(NSString *)title {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *n in [[WGPBackupManager shared] savedPresetNames]) {
        [ac addAction:[UIAlertAction actionWithTitle:n style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            [[NSUserDefaults standardUserDefaults] setObject:n forKey:key];
            [self rebuildUI];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentControllerSafely:ac];
}

- (void)showLocalBackupSheet {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"本地 .wgpbackup 备份" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [ac addAction:[UIAlertAction actionWithTitle:@"导出备份到文件 App / 分享" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSURL *u = [[WGPBackupManager shared] exportBackupFileToTemp];
        if (!u) return;
        UIActivityViewController *sh = [[UIActivityViewController alloc] initWithActivityItems:@[u] applicationActivities:nil];
        [self presentControllerSafely:sh];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"从文件 App 导入恢复" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        UIDocumentPickerViewController *dp = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeItem]];
        dp.delegate = self;
        [self presentViewController:dp animated:YES completion:nil];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentControllerSafely:ac];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *u = urls.firstObject;
    if (!u) return;
    NSError *err = nil;
    if ([[WGPBackupManager shared] importBackupFromURL:u error:&err]) {
        [[WGPBubbleEngine shared] refreshVisibleChatBubbles];
        [[WGPBackdropEngine shared] refreshActiveBackdrop];
        [WGPCommon showToast:@"配置导入成功"];
    } else {
        [self presentAlertWithTitle:@"导入失败" message:err.localizedDescription ?: @"格式无效"];
    }
}

- (void)showWebDAVSheet {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"WebDAV 云端同步" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [ac addAction:[UIAlertAction actionWithTitle:@"配置服务器地址与账号" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        UIAlertController *dlg = [UIAlertController alertControllerWithTitle:@"WebDAV 配置" message:nil preferredStyle:UIAlertControllerStyleAlert];
        [dlg addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"URL (如 https://dav.jianguoyun.com/dav/WCGlass/)"; tf.text = [WGPCommon stringForKey:kWGPPrefWebDAVURL defaultValue:@""]; }];
        [dlg addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"账号 / 邮箱"; tf.text = [WGPCommon stringForKey:kWGPPrefWebDAVUser defaultValue:@""]; }];
        [dlg addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"应用专用密码"; tf.text = [WGPCommon stringForKey:kWGPPrefWebDAVPass defaultValue:@""]; tf.secureTextEntry = YES; }];
        [dlg addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [dlg addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *ba) {
            NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
            [ud setObject:(dlg.textFields[0].text ?: @"") forKey:kWGPPrefWebDAVURL];
            [ud setObject:(dlg.textFields[1].text ?: @"") forKey:kWGPPrefWebDAVUser];
            [ud setObject:(dlg.textFields[2].text ?: @"") forKey:kWGPPrefWebDAVPass];
            [ud synchronize];
            [self rebuildUI];
        }]];
        [self presentViewController:dlg animated:YES completion:nil];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"立即推送到云端" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [WGPCommon showToast:@"正在上传..."];
        [[WGPBackupManager shared] uploadBackupToWebDAVWithCompletion:^(BOOL ok, NSString *msg) {
            dispatch_async(dispatch_get_main_queue(), ^{ [self presentAlertWithTitle:(ok ? @"上传成功" : @"上传失败") message:msg]; });
        }];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"从云端拉取还原" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [WGPCommon showToast:@"正在拉取..."];
        [[WGPBackupManager shared] restoreBackupFromWebDAVWithCompletion:^(BOOL ok, NSString *msg) {
            dispatch_async(dispatch_get_main_queue(), ^{ [self presentAlertWithTitle:(ok ? @"还原成功" : @"还原失败") message:msg]; });
        }];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentControllerSafely:ac];
}

@end

#pragma mark - 7. WGPSystemToolsPageViewController

@interface WGPSystemToolsPageViewController ()
@property (nonatomic, strong, nullable) WGPCacheBreakdown *lastScan;
@end

@implementation WGPSystemToolsPageViewController

- (instancetype)init {
    return [super initWithPageTitle:@"证书、缓存与冲突雷达" rightTitle:@"扫描" showSearchBar:NO];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self rebuildUI];
    [self onNavRightTapped];
}

- (void)onNavRightTapped {
    __weak WGPSystemToolsPageViewController *weakSelf = self;
    [WGPSystemTools scanCleanableCachesWithCompletion:^(WGPCacheBreakdown *result) {
        weakSelf.lastScan = result;
        [weakSelf rebuildUI];
    }];
}

- (void)rebuildUI {
    [self clearContentStack];
    __weak WGPSystemToolsPageViewController *weakSelf = self;

    // 1. Certificate Countdown card
    WGPCertificateInfo *c = [WGPSystemTools inspectEmbeddedCertificate];
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"yyyy-MM-dd HH:mm";
    NSString *expStr = c.expirationDate ? [df stringFromDate:c.expirationDate] : @"-";
    NSString *remain = !c.found ? @"永久 / 无描述文件" : (c.isExpired ? @"已过期" : [NSString stringWithFormat:@"%ld 天 %ld 小时", (long)c.remainingDays, (long)c.remainingHours]);

    WGPGlassRowItem *certRow = [WGPGlassRowItem navItemWithIcon:@"checkmark.seal.fill"
                                                          title:[NSString stringWithFormat:@"自签证书：%@", c.teamName]
                                                       subtitle:[NSString stringWithFormat:@"描述文件：%@  |  到期：%@", c.profileName, expStr]
                                                         detail:remain
                                                       keywords:nil
                                                          onTap:^{
        NSString *detail = [NSString stringWithFormat:@"描述文件：%@\n团队名称：%@\nTeam ID：%@\n签发时间：%@\n到期时间：%@\n剩余有效期：%@",
                            c.profileName, c.teamName, c.teamID,
                            c.creationDate ? [df stringFromDate:c.creationDate] : @"-",
                            expStr, remain];
        [weakSelf presentAlertWithTitle:@"embedded.mobileprovision 详情" message:detail];
    }];
    if (c.isExpired || c.isExpiringSoon) certRow.iconTintColor = [UIColor systemOrangeColor];
    else if (c.found) certRow.iconTintColor = [UIColor systemGreenColor];
    [self addCardGroup:[[WGPGlassCardGroup alloc] initWithTitle:@"LCsign 自签证书倒计时" footer:@"临近到期前 3 天内每次冷启动自动弹出续签提醒。" items:@[certRow]]];

    // 2. Safe Sandbox Cache Cleaner
    NSString *totalStr = self.lastScan ? [WGPSystemTools formatByteCount:self.lastScan.totalCleanableBytes] : @"正在统计...";
    NSString *subStr = self.lastScan
        ? [NSString stringWithFormat:@"tmp %@ · Caches %@ · WebKit %@",
           [WGPSystemTools formatByteCount:self.lastScan.tmpBytes],
           [WGPSystemTools formatByteCount:self.lastScan.cachesBytes],
           [WGPSystemTools formatByteCount:self.lastScan.webKitBytes]]
        : @"严格白名单跳过 Documents 聊天记录与数据库";

    WGPGlassRowItem *cleanRow = [WGPGlassRowItem navItemWithIcon:@"trash.circle.fill"
                                                           title:@"一键安全清理临时缓存垃圾"
                                                        subtitle:subStr
                                                          detail:totalStr
                                                        keywords:nil
                                                           onTap:^{
        [WGPCommon showToast:@"正在安全释放缓存..."];
        [WGPSystemTools cleanSafeCachesWithCompletion:^(unsigned long long freedBytes) {
            [WGPCommon hapticMedium];
            [WGPCommon showToast:[NSString stringWithFormat:@"已安全释放 %@（聊天记录零影响）", [WGPSystemTools formatByteCount:freedBytes]]];
            [weakSelf onNavRightTapped];
        }];
    }];
    [self addCardGroup:[[WGPGlassCardGroup alloc] initWithTitle:@"沙盒垃圾精准大扫除（不碰聊天记录）" footer:nil items:@[cleanRow]]];

    // 3. Multi-Plugin Conflict Radar
    NSArray<NSString *> *risks = [WGPSystemTools analyzeMultiPluginConflictRisks];
    NSMutableArray<WGPGlassRowItem *> *radarRows = [NSMutableArray array];
    for (NSString *r in risks) {
        BOOL ok = [r containsString:@"状态良好"];
        WGPGlassRowItem *it = [WGPGlassRowItem navItemWithIcon:(ok ? @"checkmark.shield.fill" : @"exclamationmark.triangle.fill")
                                                         title:(ok ? @"未检测到高危冲突" : @"发现潜在插件冲突")
                                                      subtitle:r
                                                        detail:nil
                                                      keywords:nil
                                                         onTap:^{
            [weakSelf presentAlertWithTitle:@"冲突雷达详情" message:r];
        }];
        it.iconTintColor = ok ? [UIColor systemGreenColor] : [UIColor systemOrangeColor];
        [radarRows addObject:it];
    }
    [radarRows addObject:[WGPGlassRowItem navItemWithIcon:@"doc.text.magnifyingglass"
                                                    title:@"查看并复制完整多插件与 Hook 诊断报告"
                                                 subtitle:[NSString stringWithFormat:@"当前进程共检出 %lu 个第三方插件", (unsigned long)[WGPDiagnostics loadedThirdPartyDylibs].count]
                                                   detail:@"报告"
                                                 keywords:nil
                                                    onTap:^{
        NSString *rep = [WGPDiagnostics generateFullDiagnosticReport];
        [UIPasteboard generalPasteboard].string = rep;
        [weakSelf presentAlertWithTitle:@"诊断报告（已自动复制到剪贴板）" message:rep];
    }]];
    [self addCardGroup:[[WGPGlassCardGroup alloc] initWithTitle:@"多插件高危冲突雷达" footer:nil items:radarRows]];
}

@end

#pragma mark - 8. WGPGeneralPageViewController

@implementation WGPGeneralPageViewController

- (instancetype)init {
    return [super initWithPageTitle:@"呼出入口与稳定守护" rightTitle:nil showSearchBar:NO];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self rebuildUI];
}

- (void)rebuildUI {
    [self clearContentStack];
    __weak WGPGeneralPageViewController *weakSelf = self;

    NSArray<WGPGlassRowItem *> *rows = @[
        [WGPGlassRowItem switchItemWithIcon:@"capsule.portrait"
                                      title:@"聊天页 AI+ 液态悬浮胶囊"
                                   subtitle:@"短按呼出 AI / 导出 / 脱敏截图菜单，长按直达控制台"
                                       isOn:[WGPCommon boolForKey:kWGPPrefFloatingPillEnabled defaultValue:YES]
                                   keywords:nil
                                   onChange:^(BOOL isOn) {
            [[NSUserDefaults standardUserDefaults] setBool:isOn forKey:kWGPPrefFloatingPillEnabled];
            [[NSUserDefaults standardUserDefaults] synchronize];
            [[NSNotificationCenter defaultCenter] postNotificationName:@"WGPPreferencesDidChange" object:nil];
        }],
        [WGPGlassRowItem switchItemWithIcon:@"hand.point.up.left"
                                      title:@"全局三指双击呼出控制台"
                                   subtitle:@"在微信任意页面用三根手指连续轻点两下即可打开"
                                       isOn:[WGPCommon boolForKey:kWGPPrefGestureEnabled defaultValue:YES]
                                   keywords:nil
                                   onChange:^(BOOL isOn) {
            [[NSUserDefaults standardUserDefaults] setBool:isOn forKey:kWGPPrefGestureEnabled];
            [[NSUserDefaults standardUserDefaults] synchronize];
        }],
        [WGPGlassRowItem switchItemWithIcon:@"thermometer.medium"
                                      title:@"后台内存瘦身与发热降帧守护"
                                   subtitle:@"发热或低电量时自动冻结极光动画并释放渲染缓存"
                                       isOn:[WGPCommon boolForKey:kWGPPrefThermalGuardEnabled defaultValue:YES]
                                   keywords:nil
                                   onChange:^(BOOL isOn) {
            [[NSUserDefaults standardUserDefaults] setBool:isOn forKey:kWGPPrefThermalGuardEnabled];
            [[NSUserDefaults standardUserDefaults] synchronize];
        }],
        [WGPGlassRowItem switchItemWithIcon:@"shield.lefthalf.filled"
                                      title:@"启动崩溃安全模式看门狗"
                                   subtitle:[NSString stringWithFormat:@"连续异常启动达到 2 次自动触发安全保护（当前计数 %ld）", (long)[WGPDiagnostics consecutiveCrashCount]]
                                       isOn:[WGPCommon boolForKey:kWGPPrefSafeModeEnabled defaultValue:YES]
                                   keywords:nil
                                   onChange:^(BOOL isOn) {
            [[NSUserDefaults standardUserDefaults] setBool:isOn forKey:kWGPPrefSafeModeEnabled];
            [[NSUserDefaults standardUserDefaults] synchronize];
        }],
        [WGPGlassRowItem navItemWithIcon:@"arrow.counterclockwise"
                                   title:@"清零崩溃计数器"
                                subtitle:@"手动重置启动看门狗状态"
                                  detail:@"重置"
                                keywords:nil
                                   onTap:^{
            [WGPDiagnostics resetCrashCounter];
            [WGPCommon showToast:@"崩溃计数器已清零"];
            [weakSelf rebuildUI];
        }],
    ];
    [self addCardGroup:[[WGPGlassCardGroup alloc] initWithTitle:@"交互入口与守护" footer:@"纯原生 UIKit + Objective-C Runtime 实现，零 Substrate 依赖，全架构兼容 LCsign 自签与越狱。" items:rows]];
}

@end
