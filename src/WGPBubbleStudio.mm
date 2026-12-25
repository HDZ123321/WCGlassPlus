#import "WGPBubbleStudio.h"
#import "WGPBubbleEngine.h"
#import "WGPBackdropEngine.h"
#import "WGPWeChatBridge.h"
#import "WGPCommon.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

@interface WGPBubbleStudioViewController ()
// Live preview stage
@property (nonatomic, strong) UIView *previewStage;
@property (nonatomic, strong) CAGradientLayer *previewBgLayer;
@property (nonatomic, strong) UIButton *previewDarkBtn;
@property (nonatomic, assign) BOOL previewDarkMode;

@property (nonatomic, strong) UIImageView *recvBubbleView;
@property (nonatomic, strong) UILabel *recvTextLabel;
@property (nonatomic, strong) UIImageView *sendBubbleView;
@property (nonatomic, strong) UILabel *sendTextLabel;

// Conflict banner
@property (nonatomic, strong) UIView *conflictBanner;

// Controls
@property (nonatomic, strong) UISwitch *enableSwitch;
@property (nonatomic, strong) UISegmentedControl *roleSegment; // 0 = Sender (Right), 1 = Receiver (Left)
@property (nonatomic, strong) UISegmentedControl *modeSegment; // 0 = JellyDot, 1 = Custom PNG, 2 = Native
@property (nonatomic, strong) UILabel *selectedColorLabel;
@property (nonatomic, strong) NSMutableArray<UIButton *> *swatchButtons;
@property (nonatomic, strong) UILabel *customStatusLabel;
@property (nonatomic, strong) UIImageView *customThumbView;
@property (nonatomic, strong) UISwitch *flipXSwitch;
@property (nonatomic, strong) UISwitch *glassOverlaySwitch;
@property (nonatomic, strong) UISegmentedControl *fitModeSegment;
@property (nonatomic, strong) UISlider *capSlider;
@property (nonatomic, strong) UILabel *capValueLabel;

@property (nonatomic, strong) UISlider *opacitySlider;
@property (nonatomic, strong) UILabel *opacityValueLabel;
@property (nonatomic, strong) UISlider *glossSlider;
@property (nonatomic, strong) UILabel *glossValueLabel;
@property (nonatomic, strong) UISlider *radiusSlider;
@property (nonatomic, strong) UILabel *radiusValueLabel;
@property (nonatomic, strong) UISwitch *jellyDotSwitch;
@property (nonatomic, strong) UISwitch *darkAdaptSwitch;
@property (nonatomic, strong) UISegmentedControl *textModeSegment;
@end

@implementation WGPBubbleStudioViewController

- (instancetype)init {
    return [super initWithPageTitle:@"液态玻璃气泡" rightTitle:@"生效" showSearchBar:NO];
}

- (BOOL)editingSender {
    return self.roleSegment.selectedSegmentIndex == 0;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.previewDarkMode = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    self.swatchButtons = [NSMutableArray array];

    [self buildPreviewStage];
    [self buildConflictBanner];
    [self buildPerChatBindingCard];
    [self buildMasterAndRoleCard];
    [self buildCuratedPairsCard];
    [self buildPaletteGridCard];
    [self buildCustomImportCard];
    [self buildFineTuneCard];

    [self syncControlsFromPrefs];
    [self refreshLivePreview];
}

- (void)onNavRightTapped {
    [self onApplyAndRefresh];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.previewBgLayer.frame = self.previewStage.bounds;
}

#pragma mark - Layout Helpers

- (void)buildPerChatBindingCard {
    UIStackView *st = nil;
    UIView *card = [self makeCardContainerWithStack:&st];
    [st addArrangedSubview:[self makeSectionHeader:@"按人 / 按群专属气泡绑定（独立不串戏）"]];

    UIViewController *curChat = [WGPWeChatBridge currentChatViewController];
    NSString *curID = curChat ? [WGPWeChatBridge chatIDForViewController:curChat] : nil;
    NSString *curTitle = curChat ? [WGPWeChatBridge chatTitleForViewController:curChat] : nil;

    UILabel *info = [[UILabel alloc] init];
    NSUInteger count = [[WGPBubbleEngine shared] allPerChatThemes].count;
    info.text = curID.length > 0
        ? [NSString stringWithFormat:@"当前会话：「%@」 · 已绑定 %lu 个专属会话", curTitle, (unsigned long)count]
        : [NSString stringWithFormat:@"进入任意聊天后打开本页即可一键绑定专属配色（当前已存 %lu 个）", (unsigned long)count];
    info.font = [UIFont systemFontOfSize:12.5];
    info.textColor = [UIColor secondaryLabelColor];
    info.numberOfLines = 2;
    [st addArrangedSubview:info];

    UIStackView *row = [[UIStackView alloc] init];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.distribution = UIStackViewDistributionFillEqually;
    row.spacing = 8.0;

    if (curID.length > 0) {
        UIButton *bindBtn = [WGPCommon makeGlassPillButtonWithTitle:@"绑定当前配色给TA" filled:YES];
        bindBtn.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
        [bindBtn addTarget:self action:@selector(onBindCurrentChatTheme) forControlEvents:UIControlEventTouchUpInside];
        [row addArrangedSubview:bindBtn];

        UIButton *nativeBtn = [WGPCommon makeGlassPillButtonWithTitle:@"此群保持原生" filled:NO];
        nativeBtn.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
        [nativeBtn addTarget:self action:@selector(onBindCurrentChatNative) forControlEvents:UIControlEventTouchUpInside];
        [row addArrangedSubview:nativeBtn];
    }

    UIButton *mgrBtn = [WGPCommon makeGlassPillButtonWithTitle:@"管理专属名单" filled:NO];
    mgrBtn.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
    [mgrBtn addTarget:self action:@selector(onManagePerChatThemes) forControlEvents:UIControlEventTouchUpInside];
    [row addArrangedSubview:mgrBtn];

    [st addArrangedSubview:row];
    [self.contentStack addArrangedSubview:card];
}

- (void)onBindCurrentChatTheme {
    UIViewController *cur = [WGPWeChatBridge currentChatViewController];
    NSString *cid = cur ? [WGPWeChatBridge chatIDForViewController:cur] : nil;
    NSString *title = cur ? [WGPWeChatBridge chatTitleForViewController:cur] : nil;
    if (cid.length == 0) { [WGPCommon showToast:@"请先进入任意聊天页面"]; return; }
    NSInteger sIdx = [WGPCommon integerForKey:kWGPPrefBubbleSenderColorIdx defaultValue:23];
    NSInteger rIdx = [WGPCommon integerForKey:kWGPPrefBubbleReceiverColorIdx defaultValue:13];
    NSInteger bgIdx = [WGPCommon boolForKey:kWGPPrefBackdropEnabled defaultValue:NO]
        ? [WGPCommon integerForKey:kWGPPrefBackdropPresetIdx defaultValue:0] : -1;
    [[WGPBubbleEngine shared] setThemeOverride:@{
        @"title": title ?: cid,
        @"senderColorIdx": @(sIdx),
        @"receiverColorIdx": @(rIdx),
        @"backdropPresetIdx": @(bgIdx),
        @"forceNative": @NO
    } forChatID:cid];
    [[WGPBackdropEngine shared] refreshActiveBackdrop];
    [WGPCommon hapticMedium];
    [WGPCommon showToast:[NSString stringWithFormat:@"已为「%@」绑定专属气泡配色", title ?: cid]];
}

- (void)onBindCurrentChatNative {
    UIViewController *cur = [WGPWeChatBridge currentChatViewController];
    NSString *cid = cur ? [WGPWeChatBridge chatIDForViewController:cur] : nil;
    NSString *title = cur ? [WGPWeChatBridge chatTitleForViewController:cur] : nil;
    if (cid.length == 0) { [WGPCommon showToast:@"请先进入任意聊天页面"]; return; }
    [[WGPBubbleEngine shared] setThemeOverride:@{
        @"title": title ?: cid,
        @"forceNative": @YES
    } forChatID:cid];
    [[WGPBackdropEngine shared] refreshActiveBackdrop];
    [WGPCommon hapticMedium];
    [WGPCommon showToast:[NSString stringWithFormat:@"「%@」已设为保持微信原生风格", title ?: cid]];
}

- (void)onManagePerChatThemes {
    NSDictionary<NSString *, NSDictionary<NSString *, id> *> *all = [[WGPBubbleEngine shared] allPerChatThemes];
    if (all.count == 0) {
        [WGPCommon showToast:@"还没有按人绑定的专属规则"];
        return;
    }
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"管理按人专属气泡规则" message:@"点击任意项解除绑定恢复跟随全局" preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *cid in all.allKeys) {
        NSDictionary *d = all[cid];
        NSString *t = d[@"title"] ?: cid;
        NSString *desc = [d[@"forceNative"] boolValue]
            ? [NSString stringWithFormat:@"移除「%@」（原生模式）", t]
            : [NSString stringWithFormat:@"移除「%@」（%@ / %@）", t,
               [WGPBubbleEngine colorNameAtIndex:[d[@"senderColorIdx"] integerValue]],
               [WGPBubbleEngine colorNameAtIndex:[d[@"receiverColorIdx"] integerValue]]];
        [ac addAction:[UIAlertAction actionWithTitle:desc style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
            [[WGPBubbleEngine shared] removeThemeOverrideForChatID:cid];
            [[WGPBackdropEngine shared] refreshActiveBackdrop];
            [WGPCommon showToast:[NSString stringWithFormat:@"已移除「%@」的专属绑定", t]];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentControllerSafely:ac];
}

- (UIView *)makeCardContainerWithStack:(UIStackView * _Nullable * _Nullable)outStack {
    UIView *card = [[UIView alloc] init];
    card.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    card.layer.cornerRadius = 18.0;
    card.layer.masksToBounds = YES;

    UIStackView *st = [[UIStackView alloc] init];
    st.axis = UILayoutConstraintAxisVertical;
    st.spacing = 12.0;
    st.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:st];

    [NSLayoutConstraint activateConstraints:@[
        [st.topAnchor constraintEqualToAnchor:card.topAnchor constant:14],
        [st.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-14],
        [st.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14],
        [st.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14],
    ]];

    if (outStack) *outStack = st;
    return card;
}

- (UILabel *)makeSectionHeader:(NSString *)text {
    UILabel *lbl = [[UILabel alloc] init];
    lbl.text = text;
    lbl.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightBold];
    lbl.textColor = [UIColor labelColor];
    return lbl;
}

- (UIView *)makeSwitchRowTitle:(NSString *)title subtitle:(nullable NSString *)sub outSwitch:(UISwitch * _Nonnull * _Nonnull)outSw action:(SEL)action {
    UIView *row = [[UIView alloc] init];
    UILabel *t = [[UILabel alloc] init];
    t.text = title;
    t.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightMedium];
    t.translatesAutoresizingMaskIntoConstraints = NO;

    UISwitch *sw = [[UISwitch alloc] init];
    sw.translatesAutoresizingMaskIntoConstraints = NO;
    [sw addTarget:self action:action forControlEvents:UIControlEventValueChanged];

    [row addSubview:t];
    [row addSubview:sw];

    NSMutableArray<NSLayoutConstraint *> *cs = [NSMutableArray arrayWithArray:@[
        [sw.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
        [sw.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [t.leadingAnchor constraintEqualToAnchor:row.leadingAnchor],
        [t.trailingAnchor constraintLessThanOrEqualToAnchor:sw.leadingAnchor constant:-10],
    ]];

    if (sub.length > 0) {
        UILabel *s = [[UILabel alloc] init];
        s.text = sub;
        s.font = [UIFont systemFontOfSize:12.0];
        s.textColor = [UIColor secondaryLabelColor];
        s.numberOfLines = 2;
        s.translatesAutoresizingMaskIntoConstraints = NO;
        [row addSubview:s];
        [cs addObjectsFromArray:@[
            [t.topAnchor constraintEqualToAnchor:row.topAnchor constant:2],
            [s.topAnchor constraintEqualToAnchor:t.bottomAnchor constant:2],
            [s.leadingAnchor constraintEqualToAnchor:row.leadingAnchor],
            [s.trailingAnchor constraintLessThanOrEqualToAnchor:sw.leadingAnchor constant:-10],
            [s.bottomAnchor constraintEqualToAnchor:row.bottomAnchor constant:-2],
        ]];
    } else {
        [cs addObjectsFromArray:@[
            [t.topAnchor constraintEqualToAnchor:row.topAnchor constant:6],
            [t.bottomAnchor constraintEqualToAnchor:row.bottomAnchor constant:-6],
        ]];
    }
    [NSLayoutConstraint activateConstraints:cs];
    *outSw = sw;
    return row;
}

- (UIView *)makeSliderRowTitle:(NSString *)title
                           min:(float)minV
                           max:(float)maxV
                     outSlider:(UISlider * _Nonnull * _Nonnull)outSl
                      outLabel:(UILabel * _Nonnull * _Nonnull)outLbl
                        action:(SEL)action {
    UIStackView *col = [[UIStackView alloc] init];
    col.axis = UILayoutConstraintAxisVertical;
    col.spacing = 4.0;

    UIStackView *top = [[UIStackView alloc] init];
    top.axis = UILayoutConstraintAxisHorizontal;
    UILabel *t = [[UILabel alloc] init];
    t.text = title;
    t.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
    UILabel *val = [[UILabel alloc] init];
    val.font = [UIFont monospacedDigitSystemFontOfSize:13.0 weight:UIFontWeightSemibold];
    val.textColor = [UIColor secondaryLabelColor];
    val.textAlignment = NSTextAlignmentRight;
    [top addArrangedSubview:t];
    [top addArrangedSubview:val];

    UISlider *sl = [[UISlider alloc] init];
    sl.minimumValue = minV;
    sl.maximumValue = maxV;
    [sl addTarget:self action:action forControlEvents:UIControlEventValueChanged];
    [sl addTarget:self action:@selector(onSliderFinished:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];

    [col addArrangedSubview:top];
    [col addArrangedSubview:sl];
    *outSl = sl;
    *outLbl = val;
    return col;
}

#pragma mark - 1. Live Dual-Bubble Preview Stage

- (void)buildPreviewStage {
    UIView *stage = [[UIView alloc] init];
    stage.layer.cornerRadius = 20.0;
    stage.layer.masksToBounds = YES;
    stage.translatesAutoresizingMaskIntoConstraints = NO;
    [stage.heightAnchor constraintEqualToConstant:176.0].active = YES;

    CAGradientLayer *bg = [CAGradientLayer layer];
    bg.startPoint = CGPointMake(0.0, 0.0);
    bg.endPoint = CGPointMake(1.0, 1.0);
    [stage.layer insertSublayer:bg atIndex:0];
    self.previewBgLayer = bg;
    self.previewStage = stage;

    // Decorative soft bokeh orbs behind bubbles so glass transparency is unmistakably visible
    UIView *orb1 = [[UIView alloc] init];
    orb1.backgroundColor = [UIColor colorWithRed:0.55 green:0.78 blue:1.0 alpha:0.35];
    orb1.layer.cornerRadius = 56.0;
    orb1.translatesAutoresizingMaskIntoConstraints = NO;
    [stage addSubview:orb1];

    UIView *orb2 = [[UIView alloc] init];
    orb2.backgroundColor = [UIColor colorWithRed:1.0 green:0.68 blue:0.84 alpha:0.32];
    orb2.layer.cornerRadius = 48.0;
    orb2.translatesAutoresizingMaskIntoConstraints = NO;
    [stage addSubview:orb2];

    UILabel *badge = [[UILabel alloc] init];
    badge.text = @"实时双气泡预览（矢量不拉伸）";
    badge.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
    badge.textColor = [UIColor colorWithWhite:1.0 alpha:0.88];
    badge.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.25];
    badge.layer.cornerRadius = 9.0;
    badge.clipsToBounds = YES;
    badge.textAlignment = NSTextAlignmentCenter;
    badge.translatesAutoresizingMaskIntoConstraints = NO;
    [stage addSubview:badge];

    UIButton *darkBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    darkBtn.titleLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
    [darkBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    darkBtn.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.28];
    darkBtn.layer.cornerRadius = 11.0;
    darkBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [darkBtn addTarget:self action:@selector(onTogglePreviewBackdrop) forControlEvents:UIControlEventTouchUpInside];
    [stage addSubview:darkBtn];
    self.previewDarkBtn = darkBtn;

    // Receiver bubble (left, short + wide 2-line preview)
    UIImageView *recvIV = [[UIImageView alloc] init];
    recvIV.translatesAutoresizingMaskIntoConstraints = NO;
    recvIV.contentMode = UIViewContentModeScaleToFill;
    [stage addSubview:recvIV];
    self.recvBubbleView = recvIV;

    UILabel *recvLbl = [[UILabel alloc] init];
    recvLbl.text = @"对方气泡：左上角果冻高光点永不变形";
    recvLbl.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightRegular];
    recvLbl.numberOfLines = 2;
    recvLbl.translatesAutoresizingMaskIntoConstraints = NO;
    [recvIV addSubview:recvLbl];
    self.recvTextLabel = recvLbl;

    // Sender bubble (right, multi-line liquid glass preview)
    UIImageView *sendIV = [[UIImageView alloc] init];
    sendIV.translatesAutoresizingMaskIntoConstraints = NO;
    sendIV.contentMode = UIViewContentModeScaleToFill;
    [stage addSubview:sendIV];
    self.sendBubbleView = sendIV;

    UILabel *sendLbl = [[UILabel alloc] init];
    sendLbl.text = @"我方气泡：原生液态玻璃折射，支持 25 色与本地 PNG 自由导入";
    sendLbl.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightRegular];
    sendLbl.numberOfLines = 2;
    sendLbl.translatesAutoresizingMaskIntoConstraints = NO;
    [sendIV addSubview:sendLbl];
    self.sendTextLabel = sendLbl;

    [NSLayoutConstraint activateConstraints:@[
        [orb1.widthAnchor constraintEqualToConstant:112],
        [orb1.heightAnchor constraintEqualToConstant:112],
        [orb1.leadingAnchor constraintEqualToAnchor:stage.leadingAnchor constant:24],
        [orb1.topAnchor constraintEqualToAnchor:stage.topAnchor constant:24],

        [orb2.widthAnchor constraintEqualToConstant:96],
        [orb2.heightAnchor constraintEqualToConstant:96],
        [orb2.trailingAnchor constraintEqualToAnchor:stage.trailingAnchor constant:-20],
        [orb2.bottomAnchor constraintEqualToAnchor:stage.bottomAnchor constant:-10],

        [badge.topAnchor constraintEqualToAnchor:stage.topAnchor constant:10],
        [badge.leadingAnchor constraintEqualToAnchor:stage.leadingAnchor constant:12],
        [badge.heightAnchor constraintEqualToConstant:22],
        [badge.widthAnchor constraintEqualToConstant:184],

        [darkBtn.topAnchor constraintEqualToAnchor:stage.topAnchor constant:10],
        [darkBtn.trailingAnchor constraintEqualToAnchor:stage.trailingAnchor constant:-12],
        [darkBtn.heightAnchor constraintEqualToConstant:22],
        [darkBtn.widthAnchor constraintEqualToConstant:78],

        [recvIV.topAnchor constraintEqualToAnchor:badge.bottomAnchor constant:12],
        [recvIV.leadingAnchor constraintEqualToAnchor:stage.leadingAnchor constant:14],
        [recvIV.widthAnchor constraintEqualToConstant:226],
        [recvIV.heightAnchor constraintEqualToConstant:52],

        [recvLbl.topAnchor constraintEqualToAnchor:recvIV.topAnchor constant:8],
        [recvLbl.bottomAnchor constraintEqualToAnchor:recvIV.bottomAnchor constant:-8],
        [recvLbl.leadingAnchor constraintEqualToAnchor:recvIV.leadingAnchor constant:14],
        [recvLbl.trailingAnchor constraintEqualToAnchor:recvIV.trailingAnchor constant:-14],

        [sendIV.topAnchor constraintEqualToAnchor:recvIV.bottomAnchor constant:10],
        [sendIV.trailingAnchor constraintEqualToAnchor:stage.trailingAnchor constant:-14],
        [sendIV.widthAnchor constraintEqualToConstant:248],
        [sendIV.heightAnchor constraintEqualToConstant:56],

        [sendLbl.topAnchor constraintEqualToAnchor:sendIV.topAnchor constant:8],
        [sendLbl.bottomAnchor constraintEqualToAnchor:sendIV.bottomAnchor constant:-8],
        [sendLbl.leadingAnchor constraintEqualToAnchor:sendIV.leadingAnchor constant:14],
        [sendLbl.trailingAnchor constraintEqualToAnchor:sendIV.trailingAnchor constant:-14],
    ]];

    [self.contentStack addArrangedSubview:stage];
}

#pragma mark - 2. Conflict Banner

- (void)buildConflictBanner {
    UIStackView *st = nil;
    UIView *card = [self makeCardContainerWithStack:&st];
    card.backgroundColor = [[UIColor systemOrangeColor] colorWithAlphaComponent:0.14];

    UILabel *lbl = [[UILabel alloc] init];
    lbl.text = @"检测到 WCGlass 自带气泡开关目前处于开启状态，建议一键关闭以避免两个气泡引擎互相覆盖。";
    lbl.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
    lbl.textColor = [UIColor systemOrangeColor];
    lbl.numberOfLines = 0;

    UIButton *btn = [WGPCommon makeGlassPillButtonWithTitle:@"一键关闭 WCGlass 原气泡防冲突" filled:YES];
    [btn addTarget:self action:@selector(onDisableWCGlassBubble) forControlEvents:UIControlEventTouchUpInside];

    [st addArrangedSubview:lbl];
    [st addArrangedSubview:btn];
    self.conflictBanner = card;
    card.hidden = ![WGPBubbleEngine isWCGlassNativeBubbleEnabled];
    [self.contentStack addArrangedSubview:card];
}

#pragma mark - 3. Master Switch & Role Selector

- (void)buildMasterAndRoleCard {
    UIStackView *st = nil;
    UIView *card = [self makeCardContainerWithStack:&st];

    UISwitch *enSw = nil;
    UIView *enRow = [self makeSwitchRowTitle:@"启用独立液态玻璃气泡引擎"
                                    subtitle:@"独立接管聊天气泡，绕开气泡商店限制，纯净伪装模式下自动休眠"
                                   outSwitch:&enSw
                                      action:@selector(onEnableChanged:)];
    self.enableSwitch = enSw;
    [st addArrangedSubview:enRow];

    UISegmentedControl *roleSeg = [[UISegmentedControl alloc] initWithItems:@[@"正在编辑：我方气泡 (右)", @"正在编辑：对方气泡 (左)"]];
    roleSeg.selectedSegmentIndex = 0;
    [roleSeg addTarget:self action:@selector(onRoleSegmentChanged:) forControlEvents:UIControlEventValueChanged];
    self.roleSegment = roleSeg;
    [st addArrangedSubview:roleSeg];

    UISegmentedControl *modeSeg = [[UISegmentedControl alloc] initWithItems:@[@"25色 液态果冻", @"自定义本地 PNG", @"保持微信原生"]];
    [modeSeg addTarget:self action:@selector(onModeSegmentChanged:) forControlEvents:UIControlEventValueChanged];
    self.modeSegment = modeSeg;
    [st addArrangedSubview:modeSeg];

    [self.contentStack addArrangedSubview:card];
}

#pragma mark - 4. Curated Dual-Color Pairs

- (void)buildCuratedPairsCard {
    UIStackView *st = nil;
    UIView *card = [self makeCardContainerWithStack:&st];
    [st addArrangedSubview:[self makeSectionHeader:@"一键神仙双色搭配（同时配好我方与对方）"]];

    UIScrollView *hsv = [[UIScrollView alloc] init];
    hsv.showsHorizontalScrollIndicator = NO;
    hsv.translatesAutoresizingMaskIntoConstraints = NO;
    [hsv.heightAnchor constraintEqualToConstant:36.0].active = YES;

    UIStackView *row = [[UIStackView alloc] init];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 8.0;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [hsv addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [row.topAnchor constraintEqualToAnchor:hsv.contentLayoutGuide.topAnchor],
        [row.bottomAnchor constraintEqualToAnchor:hsv.contentLayoutGuide.bottomAnchor],
        [row.leadingAnchor constraintEqualToAnchor:hsv.contentLayoutGuide.leadingAnchor],
        [row.trailingAnchor constraintEqualToAnchor:hsv.contentLayoutGuide.trailingAnchor],
        [row.heightAnchor constraintEqualToAnchor:hsv.frameLayoutGuide.heightAnchor],
    ]];

    NSArray<NSDictionary *> *pairs = @[
        @{@"t": @"海盐 × 草莓", @"s": @(23), @"r": @(22)},
        @{@"t": @"深海蓝 × 丁香", @"s": @(1),  @"r": @(13)},
        @{@"t": @"松石 × 青提", @"s": @(7),  @"r": @(18)},
        @{@"t": @"黑曜 × 曜石", @"s": @(15), @"r": @(0)},
        @{@"t": @"莓粉 × 樱花", @"s": @(5),  @"r": @(12)},
        @{@"t": @"葡萄紫 × 香芋", @"s": @(4),  @"r": @(17)},
        @{@"t": @"晴空 × 杏桃", @"s": @(19), @"r": @(16)},
    ];

    for (NSInteger i = 0; i < (NSInteger)pairs.count; i++) {
        NSDictionary *p = pairs[i];
        UIButton *b = [WGPCommon makeGlassPillButtonWithTitle:p[@"t"] filled:NO];
        b.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
        b.tag = ([p[@"s"] integerValue] << 8) | [p[@"r"] integerValue];
        [b addTarget:self action:@selector(onCuratedPairTapped:) forControlEvents:UIControlEventTouchUpInside];
        [row addArrangedSubview:b];
    }

    [st addArrangedSubview:hsv];
    [self.contentStack addArrangedSubview:card];
}

#pragma mark - 5. 25-Color JellyDot Liquid Glass Grid (5x5)

- (void)buildPaletteGridCard {
    UIStackView *st = nil;
    UIView *card = [self makeCardContainerWithStack:&st];

    UIStackView *hdr = [[UIStackView alloc] init];
    hdr.axis = UILayoutConstraintAxisHorizontal;
    [hdr addArrangedSubview:[self makeSectionHeader:@"JellyDot 25 色液态玻璃色板"]];
    UILabel *selLbl = [[UILabel alloc] init];
    selLbl.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
    selLbl.textColor = [UIColor systemBlueColor];
    selLbl.textAlignment = NSTextAlignmentRight;
    self.selectedColorLabel = selLbl;
    [hdr addArrangedSubview:selLbl];
    [st addArrangedSubview:hdr];

    UIStackView *grid = [[UIStackView alloc] init];
    grid.axis = UILayoutConstraintAxisVertical;
    grid.spacing = 10.0;

    for (NSInteger r = 0; r < 5; r++) {
        UIStackView *row = [[UIStackView alloc] init];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.distribution = UIStackViewDistributionFillEqually;
        row.spacing = 8.0;

        for (NSInteger c = 0; c < 5; c++) {
            NSInteger idx = r * 5 + c;
            UIStackView *cellCol = [[UIStackView alloc] init];
            cellCol.axis = UILayoutConstraintAxisVertical;
            cellCol.spacing = 3.0;
            cellCol.alignment = UIStackViewAlignmentFill;

            UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
            btn.tag = idx;
            btn.layer.cornerRadius = 11.0;
            btn.clipsToBounds = YES;
            btn.imageView.contentMode = UIViewContentModeScaleToFill;
            [btn.heightAnchor constraintEqualToConstant:40.0].active = YES;
            [btn addTarget:self action:@selector(onSwatchTapped:) forControlEvents:UIControlEventTouchUpInside];
            [self.swatchButtons addObject:btn];

            UILabel *nm = [[UILabel alloc] init];
            NSString *fullName = [WGPBubbleEngine colorNameAtIndex:idx];
            NSArray<NSString *> *parts = [fullName componentsSeparatedByString:@" "];
            nm.text = parts.count > 1 ? parts[1] : fullName;
            nm.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightMedium];
            nm.textColor = [UIColor secondaryLabelColor];
            nm.textAlignment = NSTextAlignmentCenter;

            [cellCol addArrangedSubview:btn];
            [cellCol addArrangedSubview:nm];
            [row addArrangedSubview:cellCol];
        }
        [grid addArrangedSubview:row];
    }

    [st addArrangedSubview:grid];
    [self.contentStack addArrangedSubview:card];
    [self reloadSwatchImages];
}

- (void)reloadSwatchImages {
    BOOL isDark = self.previewDarkMode;
    for (UIButton *btn in self.swatchButtons) {
        UIImage *img = [[WGPBubbleEngine shared] renderJellyDotPreviewWithColorIndex:btn.tag
                                                                                size:CGSizeMake(62, 42)
                                                                              isDark:isDark];
        [btn setBackgroundImage:img forState:UIControlStateNormal];
    }
}

#pragma mark - 6. Custom Local PNG Import Card

- (void)buildCustomImportCard {
    UIStackView *st = nil;
    UIView *card = [self makeCardContainerWithStack:&st];

    [st addArrangedSubview:[self makeSectionHeader:@"自由导入本地气泡图（支持透明 PNG / JPG）"]];

    UIStackView *infoRow = [[UIStackView alloc] init];
    infoRow.axis = UILayoutConstraintAxisHorizontal;
    infoRow.spacing = 12.0;
    infoRow.alignment = UIStackViewAlignmentCenter;

    UIImageView *thumb = [[UIImageView alloc] init];
    thumb.contentMode = UIViewContentModeScaleAspectFit;
    thumb.backgroundColor = [UIColor tertiarySystemFillColor];
    thumb.layer.cornerRadius = 10.0;
    thumb.clipsToBounds = YES;
    thumb.translatesAutoresizingMaskIntoConstraints = NO;
    [thumb.widthAnchor constraintEqualToConstant:64].active = YES;
    [thumb.heightAnchor constraintEqualToConstant:44].active = YES;
    self.customThumbView = thumb;

    UILabel *status = [[UILabel alloc] init];
    status.font = [UIFont systemFontOfSize:12.5];
    status.textColor = [UIColor secondaryLabelColor];
    status.numberOfLines = 2;
    self.customStatusLabel = status;

    [infoRow addArrangedSubview:thumb];
    [infoRow addArrangedSubview:status];
    [st addArrangedSubview:infoRow];

    UIStackView *btnRow = [[UIStackView alloc] init];
    btnRow.axis = UILayoutConstraintAxisHorizontal;
    btnRow.distribution = UIStackViewDistributionFillEqually;
    btnRow.spacing = 8.0;

    UIButton *photoBtn = [WGPCommon makeGlassPillButtonWithTitle:@"相册选图" filled:YES];
    [photoBtn addTarget:self action:@selector(onImportFromPhotos) forControlEvents:UIControlEventTouchUpInside];

    UIButton *fileBtn = [WGPCommon makeGlassPillButtonWithTitle:@"文件 App 选 PNG" filled:NO];
    [fileBtn addTarget:self action:@selector(onImportFromFiles) forControlEvents:UIControlEventTouchUpInside];

    UIButton *clearBtn = [WGPCommon makeGlassPillButtonWithTitle:@"清除" filled:NO];
    [clearBtn setTitleColor:[UIColor systemRedColor] forState:UIControlStateNormal];
    [clearBtn addTarget:self action:@selector(onClearCustomImage) forControlEvents:UIControlEventTouchUpInside];

    [btnRow addArrangedSubview:photoBtn];
    [btnRow addArrangedSubview:fileBtn];
    [btnRow addArrangedSubview:clearBtn];
    [st addArrangedSubview:btnRow];

    UISegmentedControl *fitSeg = [[UISegmentedControl alloc] initWithItems:@[@"九宫格拉伸（保边角）", @"圆角裁剪铺满"]];
    [fitSeg addTarget:self action:@selector(onFitModeChanged:) forControlEvents:UIControlEventValueChanged];
    self.fitModeSegment = fitSeg;
    [st addArrangedSubview:fitSeg];

    UISlider *capSl = nil; UILabel *capLbl = nil;
    [st addArrangedSubview:[self makeSliderRowTitle:@"九宫格保护边距比例" min:0.15 max:0.47 outSlider:&capSl outLabel:&capLbl action:@selector(onSliderChanged:)]];
    self.capSlider = capSl;
    self.capValueLabel = capLbl;

    UISwitch *flipSw = nil;
    [st addArrangedSubview:[self makeSwitchRowTitle:@"水平镜像翻转当前侧自选图"
                                           subtitle:@"将左侧带尾巴素材一键左右翻转给右侧使用"
                                          outSwitch:&flipSw
                                             action:@selector(onFlipXChanged:)]];
    self.flipXSwitch = flipSw;

    UISwitch *glassSw = nil;
    [st addArrangedSubview:[self makeSwitchRowTitle:@"为自选 PNG 叠加液态玻璃高光膜"
                                           subtitle:@"自动加上不拉伸的菲涅尔玻璃亮边与果冻水滴高光"
                                          outSwitch:&glassSw
                                             action:@selector(onGlassOverlayChanged:)]];
    self.glassOverlaySwitch = glassSw;

    [self.contentStack addArrangedSubview:card];
}

#pragma mark - 7. Fine-Tune Sliders & Text Contrast

- (void)buildFineTuneCard {
    UIStackView *st = nil;
    UIView *card = [self makeCardContainerWithStack:&st];
    [st addArrangedSubview:[self makeSectionHeader:@"液态玻璃质感与文字对比度精调"]];

    UISlider *opSl = nil; UILabel *opLbl = nil;
    [st addArrangedSubview:[self makeSliderRowTitle:@"玻璃通透度 (Alpha)" min:0.45 max:0.98 outSlider:&opSl outLabel:&opLbl action:@selector(onSliderChanged:)]];
    self.opacitySlider = opSl; self.opacityValueLabel = opLbl;

    UISlider *glSl = nil; UILabel *glLbl = nil;
    [st addArrangedSubview:[self makeSliderRowTitle:@"菲涅尔高光与焦散强度" min:0.0 max:1.5 outSlider:&glSl outLabel:&glLbl action:@selector(onSliderChanged:)]];
    self.glossSlider = glSl; self.glossValueLabel = glLbl;

    UISlider *rdSl = nil; UILabel *rdLbl = nil;
    [st addArrangedSubview:[self makeSliderRowTitle:@"气泡圆角弧度 (pt)" min:10.0 max:24.0 outSlider:&rdSl outLabel:&rdLbl action:@selector(onSliderChanged:)]];
    self.radiusSlider = rdSl; self.radiusValueLabel = rdLbl;

    UISwitch *dotSw = nil;
    [st addArrangedSubview:[self makeSwitchRowTitle:@"显示左上角 JellyDot 果冻高光水滴"
                                           subtitle:@"关闭可获得纯净无点 Apple 液态玻璃质感"
                                          outSwitch:&dotSw
                                             action:@selector(onJellyDotChanged:)]];
    self.jellyDotSwitch = dotSw;

    UISwitch *darkSw = nil;
    [st addArrangedSubview:[self makeSwitchRowTitle:@"深色模式柔和护眼调色"
                                           subtitle:@"夜间自动压低浅色系刺眼亮度，保持通透层次"
                                          outSwitch:&darkSw
                                             action:@selector(onDarkAdaptChanged:)]];
    self.darkAdaptSwitch = darkSw;

    UILabel *txtHdr = [[UILabel alloc] init];
    txtHdr.text = @"气泡文字颜色策略（深色气泡建议选智能反色）";
    txtHdr.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
    txtHdr.textColor = [UIColor secondaryLabelColor];
    [st addArrangedSubview:txtHdr];

    UISegmentedControl *txtSeg = [[UISegmentedControl alloc] initWithItems:@[@"微信默认", @"智能反色", @"深墨黑", @"纯净白"]];
    [txtSeg addTarget:self action:@selector(onTextModeChanged:) forControlEvents:UIControlEventValueChanged];
    self.textModeSegment = txtSeg;
    [st addArrangedSubview:txtSeg];

    UIButton *applyBtn = [WGPCommon makeGlassPillButtonWithTitle:@"应用并立即刷新当前聊天页气泡" filled:YES];
    [applyBtn addTarget:self action:@selector(onApplyAndRefresh) forControlEvents:UIControlEventTouchUpInside];
    [st addArrangedSubview:applyBtn];

    [self.contentStack addArrangedSubview:card];
}

#pragma mark - State Sync & Preview

- (void)syncControlsFromPrefs {
    BOOL sender = [self editingSender];
    self.enableSwitch.on = [WGPCommon boolForKey:kWGPPrefBubbleEnabled defaultValue:NO];

    NSInteger roleMode = [WGPCommon integerForKey:(sender ? kWGPPrefBubbleSenderMode : kWGPPrefBubbleReceiverMode) defaultValue:0];
    self.modeSegment.selectedSegmentIndex = MAX(0, MIN(2, roleMode));

    NSInteger colorIdx = [WGPCommon integerForKey:(sender ? kWGPPrefBubbleSenderColorIdx : kWGPPrefBubbleReceiverColorIdx)
                                     defaultValue:(sender ? 23 : 13)];
    self.selectedColorLabel.text = [WGPBubbleEngine colorNameAtIndex:colorIdx];

    for (UIButton *b in self.swatchButtons) {
        BOOL selected = (b.tag == colorIdx && roleMode == WGPBubbleRoleModeJellyDot);
        b.layer.borderWidth = selected ? 2.8 : 0.6;
        b.layer.borderColor = selected
            ? [UIColor systemBlueColor].CGColor
            : [UIColor colorWithWhite:0.5 alpha:0.25].CGColor;
        b.transform = selected ? CGAffineTransformMakeScale(1.05, 1.05) : CGAffineTransformIdentity;
    }

    UIImage *customImg = [[WGPBubbleEngine shared] customImageForSender:sender];
    self.customThumbView.image = customImg;
    self.customStatusLabel.text = customImg
        ? [NSString stringWithFormat:@"已导入%@气泡图（%.0f×%.0f px）\n保存在 Documents/WCGlassPlus_Bubbles",
           sender ? @"我方" : @"对方", customImg.size.width * customImg.scale, customImg.size.height * customImg.scale]
        : [NSString stringWithFormat:@"当前%@侧尚未导入本地 PNG，支持相册原图或文件 App 直接导入", sender ? @"我方" : @"对方"];

    self.flipXSwitch.on = [WGPCommon boolForKey:(sender ? kWGPPrefBubbleSenderFlipX : kWGPPrefBubbleReceiverFlipX) defaultValue:NO];
    self.glassOverlaySwitch.on = [WGPCommon boolForKey:kWGPPrefBubbleCustomGlassOverlay defaultValue:NO];
    self.fitModeSegment.selectedSegmentIndex = MAX(0, MIN(1, [WGPCommon integerForKey:kWGPPrefBubbleCustomFitMode defaultValue:0]));

    float cap = (float)[WGPCommon doubleForKey:kWGPPrefBubbleCustomCapRatio defaultValue:0.42];
    self.capSlider.value = cap;
    self.capValueLabel.text = [NSString stringWithFormat:@"%.0f%%", cap * 100.0];

    float op = (float)[WGPCommon doubleForKey:kWGPPrefBubbleOpacity defaultValue:0.78];
    self.opacitySlider.value = op;
    self.opacityValueLabel.text = [NSString stringWithFormat:@"%.0f%%", op * 100.0];

    float gl = (float)[WGPCommon doubleForKey:kWGPPrefBubbleGloss defaultValue:1.0];
    self.glossSlider.value = gl;
    self.glossValueLabel.text = [NSString stringWithFormat:@"%.0f%%", gl * 100.0];

    float rd = (float)[WGPCommon doubleForKey:kWGPPrefBubbleCornerRadius defaultValue:18.0];
    self.radiusSlider.value = rd;
    self.radiusValueLabel.text = [NSString stringWithFormat:@"%.0f pt", rd];

    self.jellyDotSwitch.on = [WGPCommon boolForKey:kWGPPrefBubbleShowJellyDot defaultValue:YES];
    self.darkAdaptSwitch.on = [WGPCommon boolForKey:kWGPPrefBubbleDarkAdapt defaultValue:YES];
    self.textModeSegment.selectedSegmentIndex = MAX(0, MIN(3, [WGPCommon integerForKey:kWGPPrefBubbleTextMode defaultValue:0]));
    self.conflictBanner.hidden = ![WGPBubbleEngine isWCGlassNativeBubbleEnabled];
}

- (UIColor *)previewTextColorForSender:(BOOL)isSender {
    NSInteger tm = [WGPCommon integerForKey:kWGPPrefBubbleTextMode defaultValue:0];
    if (tm == WGPBubbleTextColorModeForceDark) return [UIColor colorWithRed:0.09 green:0.10 blue:0.12 alpha:0.96];
    if (tm == WGPBubbleTextColorModeForceLight) return [UIColor colorWithWhite:1.0 alpha:0.96];
    if (tm == WGPBubbleTextColorModeAutoContrast) {
        NSInteger mode = [WGPCommon integerForKey:(isSender ? kWGPPrefBubbleSenderMode : kWGPPrefBubbleReceiverMode) defaultValue:0];
        if (mode == WGPBubbleRoleModeJellyDot) {
            NSInteger idx = [WGPCommon integerForKey:(isSender ? kWGPPrefBubbleSenderColorIdx : kWGPPrefBubbleReceiverColorIdx)
                                        defaultValue:(isSender ? 23 : 13)];
            return [WGPBubbleEngine isPastelColorAtIndex:idx]
                ? [UIColor colorWithRed:0.09 green:0.10 blue:0.13 alpha:0.96]
                : [UIColor colorWithWhite:1.0 alpha:0.96];
        }
    }
    return self.previewDarkMode ? [UIColor colorWithWhite:0.96 alpha:0.95] : [UIColor colorWithWhite:0.10 alpha:0.94];
}

- (void)refreshLivePreview {
    if (self.previewDarkMode) {
        self.previewBgLayer.colors = @[
            (id)[UIColor colorWithRed:0.08 green:0.10 blue:0.17 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.14 green:0.12 blue:0.24 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.07 green:0.15 blue:0.22 alpha:1.0].CGColor,
        ];
        [self.previewDarkBtn setTitle:@"暗黑壁纸" forState:UIControlStateNormal];
    } else {
        self.previewBgLayer.colors = @[
            (id)[UIColor colorWithRed:0.89 green:0.93 blue:0.98 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.95 green:0.91 blue:0.97 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.86 green:0.95 blue:0.95 alpha:1.0].CGColor,
        ];
        [self.previewDarkBtn setTitle:@"浅色壁纸" forState:UIControlStateNormal];
    }

    WGPBubbleEngine *eng = [WGPBubbleEngine shared];
    [eng invalidateCachesAndBumpGeneration];

    NSInteger recvMode = [WGPCommon integerForKey:kWGPPrefBubbleReceiverMode defaultValue:0];
    NSInteger sendMode = [WGPCommon integerForKey:kWGPPrefBubbleSenderMode defaultValue:0];

    if (recvMode == WGPBubbleRoleModeNative) {
        self.recvBubbleView.image = nil;
        self.recvBubbleView.backgroundColor = self.previewDarkMode ? [UIColor colorWithWhite:0.20 alpha:0.95] : [UIColor whiteColor];
        self.recvBubbleView.layer.cornerRadius = 10.0;
    } else {
        self.recvBubbleView.backgroundColor = [UIColor clearColor];
        self.recvBubbleView.layer.cornerRadius = 0.0;
        self.recvBubbleView.image = [eng renderBubbleForSize:CGSizeMake(226, 52)
                                                    isSender:NO
                                                      isDark:self.previewDarkMode
                                               isHighlighted:NO];
    }

    if (sendMode == WGPBubbleRoleModeNative) {
        self.sendBubbleView.image = nil;
        self.sendBubbleView.backgroundColor = [UIColor colorWithRed:0.58 green:0.92 blue:0.42 alpha:1.0];
        self.sendBubbleView.layer.cornerRadius = 10.0;
    } else {
        self.sendBubbleView.backgroundColor = [UIColor clearColor];
        self.sendBubbleView.layer.cornerRadius = 0.0;
        self.sendBubbleView.image = [eng renderBubbleForSize:CGSizeMake(248, 56)
                                                    isSender:YES
                                                      isDark:self.previewDarkMode
                                               isHighlighted:NO];
    }

    self.recvTextLabel.textColor = [self previewTextColorForSender:NO];
    self.sendTextLabel.textColor = [self previewTextColorForSender:YES];
}

#pragma mark - Actions

- (void)commitPrefChangeAndRefresh {
    [[NSUserDefaults standardUserDefaults] synchronize];
    [self syncControlsFromPrefs];
    [self refreshLivePreview];
    [[WGPBubbleEngine shared] refreshVisibleChatBubbles];
    [[NSNotificationCenter defaultCenter] postNotificationName:@"WGPPreferencesDidChange" object:nil];
}

- (void)onTogglePreviewBackdrop {
    self.previewDarkMode = !self.previewDarkMode;
    [WGPCommon hapticLight];
    [self reloadSwatchImages];
    [self refreshLivePreview];
}

- (void)onDisableWCGlassBubble {
    [WGPBubbleEngine disableWCGlassNativeBubble];
    [WGPCommon hapticMedium];
    self.conflictBanner.hidden = YES;
    [WGPCommon showToast:@"已关闭 WCGlass 自带气泡开关，零冲突就绪"];
}

- (void)onEnableChanged:(UISwitch *)sw {
    [[NSUserDefaults standardUserDefaults] setBool:sw.isOn forKey:kWGPPrefBubbleEnabled];
    [WGPCommon hapticLight];
    [self commitPrefChangeAndRefresh];
}

- (void)onRoleSegmentChanged:(__unused UISegmentedControl *)seg {
    [WGPCommon hapticLight];
    [self syncControlsFromPrefs];
}

- (void)onModeSegmentChanged:(UISegmentedControl *)seg {
    BOOL sender = [self editingSender];
    [[NSUserDefaults standardUserDefaults] setInteger:seg.selectedSegmentIndex
                                               forKey:(sender ? kWGPPrefBubbleSenderMode : kWGPPrefBubbleReceiverMode)];
    [[NSUserDefaults standardUserDefaults] setBool:YES forKey:kWGPPrefBubbleEnabled];
    [WGPCommon hapticLight];
    [self commitPrefChangeAndRefresh];
}

- (void)onCuratedPairTapped:(UIButton *)btn {
    NSInteger sIdx = (btn.tag >> 8) & 0xFF;
    NSInteger rIdx = btn.tag & 0xFF;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setBool:YES forKey:kWGPPrefBubbleEnabled];
    [ud setInteger:WGPBubbleRoleModeJellyDot forKey:kWGPPrefBubbleSenderMode];
    [ud setInteger:WGPBubbleRoleModeJellyDot forKey:kWGPPrefBubbleReceiverMode];
    [ud setInteger:sIdx forKey:kWGPPrefBubbleSenderColorIdx];
    [ud setInteger:rIdx forKey:kWGPPrefBubbleReceiverColorIdx];
    [WGPCommon hapticMedium];
    [self commitPrefChangeAndRefresh];
    [WGPCommon showToast:[NSString stringWithFormat:@"已套用双色搭配：%@", btn.currentTitle ?: @""]];
}

- (void)onSwatchTapped:(UIButton *)btn {
    BOOL sender = [self editingSender];
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setBool:YES forKey:kWGPPrefBubbleEnabled];
    [ud setInteger:WGPBubbleRoleModeJellyDot forKey:(sender ? kWGPPrefBubbleSenderMode : kWGPPrefBubbleReceiverMode)];
    [ud setInteger:btn.tag forKey:(sender ? kWGPPrefBubbleSenderColorIdx : kWGPPrefBubbleReceiverColorIdx)];
    [WGPCommon hapticLight];
    [self commitPrefChangeAndRefresh];
}

- (void)onSliderChanged:(UISlider *)sl {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if (sl == self.opacitySlider) {
        [ud setDouble:sl.value forKey:kWGPPrefBubbleOpacity];
        self.opacityValueLabel.text = [NSString stringWithFormat:@"%.0f%%", sl.value * 100.0];
    } else if (sl == self.glossSlider) {
        [ud setDouble:sl.value forKey:kWGPPrefBubbleGloss];
        self.glossValueLabel.text = [NSString stringWithFormat:@"%.0f%%", sl.value * 100.0];
    } else if (sl == self.radiusSlider) {
        [ud setDouble:sl.value forKey:kWGPPrefBubbleCornerRadius];
        self.radiusValueLabel.text = [NSString stringWithFormat:@"%.0f pt", sl.value];
    } else if (sl == self.capSlider) {
        [ud setDouble:sl.value forKey:kWGPPrefBubbleCustomCapRatio];
        self.capValueLabel.text = [NSString stringWithFormat:@"%.0f%%", sl.value * 100.0];
    }
    [self refreshLivePreview];
}

- (void)onSliderFinished:(__unused UISlider *)sl {
    [[NSUserDefaults standardUserDefaults] synchronize];
    [self reloadSwatchImages];
    [[WGPBubbleEngine shared] refreshVisibleChatBubbles];
}

- (void)onFitModeChanged:(UISegmentedControl *)seg {
    [[NSUserDefaults standardUserDefaults] setInteger:seg.selectedSegmentIndex forKey:kWGPPrefBubbleCustomFitMode];
    [WGPCommon hapticLight];
    [self commitPrefChangeAndRefresh];
}

- (void)onFlipXChanged:(UISwitch *)sw {
    BOOL sender = [self editingSender];
    [[NSUserDefaults standardUserDefaults] setBool:sw.isOn forKey:(sender ? kWGPPrefBubbleSenderFlipX : kWGPPrefBubbleReceiverFlipX)];
    [WGPCommon hapticLight];
    [self commitPrefChangeAndRefresh];
}

- (void)onGlassOverlayChanged:(UISwitch *)sw {
    [[NSUserDefaults standardUserDefaults] setBool:sw.isOn forKey:kWGPPrefBubbleCustomGlassOverlay];
    [WGPCommon hapticLight];
    [self commitPrefChangeAndRefresh];
}

- (void)onJellyDotChanged:(UISwitch *)sw {
    [[NSUserDefaults standardUserDefaults] setBool:sw.isOn forKey:kWGPPrefBubbleShowJellyDot];
    [WGPCommon hapticLight];
    [self reloadSwatchImages];
    [self commitPrefChangeAndRefresh];
}

- (void)onDarkAdaptChanged:(UISwitch *)sw {
    [[NSUserDefaults standardUserDefaults] setBool:sw.isOn forKey:kWGPPrefBubbleDarkAdapt];
    [WGPCommon hapticLight];
    [self reloadSwatchImages];
    [self commitPrefChangeAndRefresh];
}

- (void)onTextModeChanged:(UISegmentedControl *)seg {
    [[NSUserDefaults standardUserDefaults] setInteger:seg.selectedSegmentIndex forKey:kWGPPrefBubbleTextMode];
    [WGPCommon hapticLight];
    [self commitPrefChangeAndRefresh];
}

- (void)onApplyAndRefresh {
    [[NSUserDefaults standardUserDefaults] synchronize];
    [WGPCommon hapticMedium];
    [[WGPBubbleEngine shared] refreshVisibleChatBubbles];
    [[NSNotificationCenter defaultCenter] postNotificationName:@"WGPPreferencesDidChange" object:nil];
    [WGPCommon showToast:@"液态玻璃气泡已生效，返回聊天页即可看到效果"];
}

#pragma mark - Local PNG / Photos Import

- (void)onImportFromPhotos {
    PHPickerConfiguration *cfg = [[PHPickerConfiguration alloc] init];
    cfg.filter = [PHPickerFilter imagesFilter];
    cfg.selectionLimit = 1;
    PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:cfg];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    PHPickerResult *res = results.firstObject;
    if (!res) return;

    BOOL isSender = [self editingSender];
    NSItemProvider *provider = res.itemProvider;
    __weak WGPBubbleStudioViewController *weakSelf = self;

    // Prefer raw PNG/image data representation to preserve 32-bit alpha transparency
    if ([provider hasItemConformingToTypeIdentifier:UTTypeImage.identifier]) {
        [provider loadDataRepresentationForTypeIdentifier:UTTypeImage.identifier completionHandler:^(NSData * _Nullable data, NSError * _Nullable error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                WGPBubbleStudioViewController *strongSelf = weakSelf;
                if (!strongSelf) return;
                if (data.length > 0) {
                    UIImage *img = [UIImage imageWithData:data];
                    NSError *saveErr = nil;
                    if (img && [[WGPBubbleEngine shared] saveCustomImage:img forSender:isSender error:&saveErr]) {
                        [strongSelf commitPrefChangeAndRefresh];
                        [WGPCommon showToast:[NSString stringWithFormat:@"已导入%@透明气泡图并生效", isSender ? @"我方" : @"对方"]];
                        return;
                    }
                }
                [WGPCommon showToast:@"相册图片读取失败，可改用「文件 App 选 PNG」"];
            });
        }];
    }
}

- (void)onImportFromFiles {
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeImage, UTTypePNG, UTTypeJPEG]];
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *u = urls.firstObject;
    if (!u) return;
    BOOL isSender = [self editingSender];
    NSError *err = nil;
    if ([[WGPBubbleEngine shared] importCustomImageFromURL:u forSender:isSender error:&err]) {
        [self commitPrefChangeAndRefresh];
        [WGPCommon showToast:[NSString stringWithFormat:@"已导入 %@ 为%@气泡", u.lastPathComponent ?: @"本地图片", isSender ? @"我方" : @"对方"]];
    } else {
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"导入失败"
                                                                  message:err.localizedDescription ?: @"无法读取所选图片"
                                                           preferredStyle:UIAlertControllerStyleAlert];
        [ac addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:ac animated:YES completion:nil];
    }
}

- (void)onClearCustomImage {
    BOOL isSender = [self editingSender];
    [[WGPBubbleEngine shared] removeCustomImageForSender:isSender];
    [WGPCommon hapticLight];
    [self commitPrefChangeAndRefresh];
    [WGPCommon showToast:[NSString stringWithFormat:@"已清除%@自选图片，恢复为 25 色液态玻璃", isSender ? @"我方" : @"对方"]];
}

@end
