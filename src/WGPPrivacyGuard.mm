#import "WGPPrivacyGuard.h"
#import "WGPCommon.h"
#import "WGPWeChatBridge.h"
#import "WGPMotionHaptics.h"
#import <LocalAuthentication/LocalAuthentication.h>
#import <objc/runtime.h>
#import <objc/message.h>

static NSInteger const kWGPPrivacyLockTag = 0x5747504C;
static NSInteger const kWGPMaskTempTag    = 0x5747504D;

@interface WGPPrivacyGuard ()
@property (nonatomic, assign) BOOL hooksInstalled;
@property (nonatomic, assign) BOOL bypassNextSendGuard;
@property (nonatomic, strong) NSMutableSet<NSString *> *unlockedChatIDs;
@end

@implementation WGPPrivacyGuard

+ (instancetype)shared {
    static WGPPrivacyGuard *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[WGPPrivacyGuard alloc] init];
    });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _unlockedChatIDs = [NSMutableSet set];
    }
    return self;
}

#pragma mark - Protected Chat Lists

- (NSDictionary<NSString *, NSString *> *)allSendConfirmChats {
    NSDictionary *d = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kWGPPrefGuardSendConfirmChats];
    return [d isKindOfClass:[NSDictionary class]] ? d : @{};
}

- (BOOL)isSendConfirmEnabledForChatID:(nullable NSString *)chatID {
    if (chatID.length == 0) return NO;
    return [self allSendConfirmChats][chatID] != nil;
}

- (void)setSendConfirm:(BOOL)enabled forChatID:(NSString *)chatID title:(NSString *)title {
    if (chatID.length == 0) return;
    NSMutableDictionary *d = [[self allSendConfirmChats] mutableCopy];
    if (enabled) d[chatID] = (title.length > 0 ? title : chatID);
    else [d removeObjectForKey:chatID];
    [[NSUserDefaults standardUserDefaults] setObject:d forKey:kWGPPrefGuardSendConfirmChats];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (NSDictionary<NSString *, NSString *> *)allFaceIDLockedChats {
    NSDictionary *d = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kWGPPrefGuardFaceIDChats];
    return [d isKindOfClass:[NSDictionary class]] ? d : @{};
}

- (BOOL)isFaceIDLockedForChatID:(nullable NSString *)chatID {
    if (chatID.length == 0) return NO;
    return [self allFaceIDLockedChats][chatID] != nil;
}

- (void)setFaceIDLocked:(BOOL)locked forChatID:(NSString *)chatID title:(NSString *)title {
    if (chatID.length == 0) return;
    NSMutableDictionary *d = [[self allFaceIDLockedChats] mutableCopy];
    if (locked) {
        d[chatID] = (title.length > 0 ? title : chatID);
    } else {
        [d removeObjectForKey:chatID];
        [self.unlockedChatIDs removeObject:chatID];
    }
    [[NSUserDefaults standardUserDefaults] setObject:d forKey:kWGPPrefGuardFaceIDChats];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (void)relockAllSessions {
    [self.unlockedChatIDs removeAllObjects];
}

#pragma mark - 1. Anti-Mis-send Hook

- (void)hookSendSelector:(SEL)sel onClass:(Class)cls {
    Method origM = class_getInstanceMethod(cls, sel);
    if (!origM) return;
    IMP origIMP = method_getImplementation(origM);
    const char *types = method_getTypeEncoding(origM);

    IMP newIMP = imp_implementationWithBlock(^(id selfObj, id arg1) {
        WGPPrivacyGuard *guard = [WGPPrivacyGuard shared];

        if ([WGPCommon boolForKey:kWGPPrefHapticsSendMsg defaultValue:NO]) {
            [[WGPMotionHaptics shared] triggerConfiguredHaptic];
        }

        if (guard.bypassNextSendGuard) {
            guard.bypassNextSendGuard = NO;
            ((void (*)(id, SEL, id))origIMP)(selfObj, sel, arg1);
            return;
        }

        UIViewController *chatVC = [selfObj isKindOfClass:[UIViewController class]]
            ? (UIViewController *)selfObj
            : [WGPWeChatBridge currentChatViewController];
        NSString *chatID = chatVC ? [WGPWeChatBridge chatIDForViewController:chatVC] : nil;

        if (![guard isSendConfirmEnabledForChatID:chatID]) {
            ((void (*)(id, SEL, id))origIMP)(selfObj, sel, arg1);
            return;
        }

        NSString *chatTitle = chatVC ? [WGPWeChatBridge chatTitleForViewController:chatVC] : (chatID ?: @"当前会话");
        NSString *preview = [arg1 isKindOfClass:[NSString class]] ? (NSString *)arg1 : @"（媒体/消息内容）";
        if (preview.length > 60) preview = [[preview substringToIndex:60] stringByAppendingString:@"..."];

        [WGPCommon hapticMedium];
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"防发错群二次确认"
                                                                  message:[NSString stringWithFormat:@"即将发送到受保护会话「%@」：\n\n%@", chatTitle, preview]
                                                           preferredStyle:UIAlertControllerStyleAlert];
        [ac addAction:[UIAlertAction actionWithTitle:@"取消发送" style:UIAlertActionStyleCancel handler:nil]];
        [ac addAction:[UIAlertAction actionWithTitle:@"确认发送" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
            guard.bypassNextSendGuard = YES;
            ((void (*)(id, SEL, id))origIMP)(selfObj, sel, arg1);
        }]];
        [WGPCommon presentViewControllerSafely:ac];
    });

    if (!class_addMethod(cls, sel, newIMP, types)) {
        method_setImplementation(origM, newIMP);
    }
}

- (void)installHooks {
    if (self.hooksInstalled) return;
    self.hooksInstalled = YES;

    Class chatCls = NSClassFromString(@"BaseMsgContentViewController");
    if (chatCls) {
        [self hookSendSelector:NSSelectorFromString(@"AsyncSendMessage:") onClass:chatCls];
        [self hookSendSelector:NSSelectorFromString(@"SendTextMessage:") onClass:chatCls];
    }
}

#pragma mark - 2. Per-Chat Face ID Privacy Lock

- (void)applyLockOverlayIfNeededForChatVC:(nullable UIViewController *)chatVC {
    if (!chatVC || !chatVC.isViewLoaded) return;
    NSString *chatID = [WGPWeChatBridge chatIDForViewController:chatVC];
    UIView *existing = [chatVC.view viewWithTag:kWGPPrivacyLockTag];

    if (![self isFaceIDLockedForChatID:chatID] || [self.unlockedChatIDs containsObject:chatID]) {
        if (existing) [existing removeFromSuperview];
        return;
    }

    if (existing) {
        [chatVC.view bringSubviewToFront:existing];
        return;
    }

    UIVisualEffectView *veil = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial]];
    veil.tag = kWGPPrivacyLockTag;
    veil.frame = chatVC.view.bounds;
    veil.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

    UIStackView *center = [[UIStackView alloc] init];
    center.axis = UILayoutConstraintAxisVertical;
    center.spacing = 14.0;
    center.alignment = UIStackViewAlignmentCenter;
    center.translatesAutoresizingMaskIntoConstraints = NO;

    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:40 weight:UIImageSymbolWeightMedium];
    UIImageView *lockIV = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"lock.shield.fill" withConfiguration:cfg]];
    lockIV.tintColor = [UIColor labelColor];

    UILabel *tLbl = [[UILabel alloc] init];
    tLbl.text = @"私密会话已锁定";
    tLbl.font = [UIFont systemFontOfSize:19 weight:UIFontWeightBold];

    UILabel *sLbl = [[UILabel alloc] init];
    sLbl.text = @"通过面容 ID 或设备锁屏密码验证后查看";
    sLbl.font = [UIFont systemFontOfSize:13.5];
    sLbl.textColor = [UIColor secondaryLabelColor];

    UIButton *unlockBtn = [WGPCommon makeGlassPillButtonWithTitle:@"面容 ID / 密码解锁" filled:YES];
    [unlockBtn addTarget:self action:@selector(onUnlockActiveChatTapped) forControlEvents:UIControlEventTouchUpInside];

    [center addArrangedSubview:lockIV];
    [center addArrangedSubview:tLbl];
    [center addArrangedSubview:sLbl];
    [center addArrangedSubview:unlockBtn];
    [veil.contentView addSubview:center];

    [NSLayoutConstraint activateConstraints:@[
        [center.centerXAnchor constraintEqualToAnchor:veil.contentView.centerXAnchor],
        [center.centerYAnchor constraintEqualToAnchor:veil.contentView.centerYAnchor constant:-20],
        [center.leadingAnchor constraintGreaterThanOrEqualToAnchor:veil.contentView.leadingAnchor constant:24],
        [center.trailingAnchor constraintLessThanOrEqualToAnchor:veil.contentView.trailingAnchor constant:-24],
    ]];

    [chatVC.view addSubview:veil];
    [self authenticateAndUnlockChatVC:chatVC chatID:chatID];
}

- (void)onUnlockActiveChatTapped {
    UIViewController *vc = [WGPWeChatBridge currentChatViewController];
    if (!vc) return;
    NSString *chatID = [WGPWeChatBridge chatIDForViewController:vc];
    if (chatID.length > 0) {
        [self authenticateAndUnlockChatVC:vc chatID:chatID];
    }
}

- (void)authenticateAndUnlockChatVC:(UIViewController *)chatVC chatID:(NSString *)chatID {
    LAContext *ctx = [[LAContext alloc] init];
    NSError *err = nil;
    LAPolicy policy = LAPolicyDeviceOwnerAuthentication; // Supports Face ID + passcode fallback automatically
    if (![ctx canEvaluatePolicy:policy error:&err]) {
        // Device has no passcode/biometrics set: unlock smoothly so user is never permanently locked out
        [self.unlockedChatIDs addObject:chatID];
        UIView *v = [chatVC.view viewWithTag:kWGPPrivacyLockTag];
        [v removeFromSuperview];
        [WGPCommon showToast:@"设备未开启锁屏密码，已自动解锁"];
        return;
    }

    __weak UIViewController *weakVC = chatVC;
    __weak WGPPrivacyGuard *weakSelf = self;
    [ctx evaluatePolicy:policy localizedReason:@"验证身份以解锁微信私密会话" reply:^(BOOL success, NSError * _Nullable authErr) {
        dispatch_async(dispatch_get_main_queue(), ^{
            UIViewController *strongVC = weakVC;
            WGPPrivacyGuard *strongSelf = weakSelf;
            if (!strongVC || !strongSelf) return;
            if (success) {
                [strongSelf.unlockedChatIDs addObject:chatID];
                UIView *veil = [strongVC.view viewWithTag:kWGPPrivacyLockTag];
                if (veil) {
                    [UIView animateWithDuration:0.25 animations:^{
                        veil.alpha = 0.0;
                    } completion:^(__unused BOOL f) {
                        [veil removeFromSuperview];
                    }];
                }
                [WGPCommon hapticLight];
            } else if (authErr.code != LAErrorUserCancel) {
                [WGPCommon showToast:@"验证未通过，可点击按钮重试"];
            }
        });
    }];
}

#pragma mark - 3. One-Tap Anonymized Privacy Screenshot

static void wgpCollectPrivacyTargets(UIView *root,
                                     NSMutableArray<UIView *> *avatarViews,
                                     NSMutableArray<UILabel *> *nameLabels,
                                     BOOL maskNicknames) {
    if (!root || root.hidden || root.alpha < 0.02) return;
    NSString *cls = NSStringFromClass([root class]);

    // Detect WeChat avatar views (MMHeadImageView / square ~36..52pt head containers)
    if ([cls containsString:@"HeadImage"] || [cls containsString:@"Avatar"]) {
        if (root.bounds.size.width >= 26.0 && root.bounds.size.width <= 68.0) {
            [avatarViews addObject:root];
            return;
        }
    }

    // Detect top navigation title & small group nickname labels
    if (maskNicknames && [root isKindOfClass:[UILabel class]]) {
        UILabel *lbl = (UILabel *)root;
        NSString *txt = lbl.text;
        if (txt.length > 0 && txt.length <= 24) {
            CGRect inWin = [lbl convertRect:lbl.bounds toView:lbl.window];
            BOOL isNavTitle = (inWin.origin.y < 115.0 && lbl.font.pointSize >= 15.0);
            BOOL isGroupNick = (lbl.font.pointSize <= 13.0 && lbl.font.pointSize >= 10.0 && ![txt containsString:@":"] && inWin.origin.y > 100.0);
            if (isNavTitle || isGroupNick) {
                [nameLabels addObject:lbl];
            }
        }
    }

    for (UIView *sub in root.subviews) {
        wgpCollectPrivacyTargets(sub, avatarViews, nameLabels, maskNicknames);
    }
}

- (void)captureAnonymizedScreenshotFromChatVC:(nullable UIViewController *)chatVC {
    UIWindow *win = [WGPCommon activeKeyWindow];
    if (!win) {
        [WGPCommon showToast:@"未找到可截取的活动窗口"];
        return;
    }

    BOOL maskNicks = [WGPCommon boolForKey:kWGPPrefPrivacyBlurNicknames defaultValue:YES];
    NSMutableArray<UIView *> *avatars = [NSMutableArray array];
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    wgpCollectPrivacyTargets(win, avatars, labels, maskNicks);

    // Temporarily mask avatars with frosted monochrome circles and mask titles/nicknames
    NSMutableArray<UIView *> *addedMasks = [NSMutableArray array];
    NSMutableArray<NSString *> *origTexts = [NSMutableArray array];

    NSArray<UIColor *> *badgePalette = @[
        [UIColor colorWithRed:0.42 green:0.56 blue:0.70 alpha:1.0],
        [UIColor colorWithRed:0.65 green:0.55 blue:0.72 alpha:1.0],
        [UIColor colorWithRed:0.42 green:0.63 blue:0.58 alpha:1.0],
        [UIColor colorWithRed:0.72 green:0.52 blue:0.58 alpha:1.0],
    ];

    NSUInteger idx = 0;
    for (UIView *av in avatars) {
        UIView *mask = [[UIView alloc] initWithFrame:av.bounds];
        mask.tag = kWGPMaskTempTag;
        mask.backgroundColor = badgePalette[idx % badgePalette.count];
        mask.layer.cornerRadius = av.layer.cornerRadius > 1.0 ? av.layer.cornerRadius : 6.0;
        mask.clipsToBounds = YES;

        UILabel *ic = [[UILabel alloc] initWithFrame:mask.bounds];
        ic.text = @"•";
        ic.textColor = [UIColor colorWithWhite:1.0 alpha:0.9];
        ic.font = [UIFont systemFontOfSize:20 weight:UIFontWeightBold];
        ic.textAlignment = NSTextAlignmentCenter;
        [mask addSubview:ic];

        [av addSubview:mask];
        [addedMasks addObject:mask];
        idx++;
    }

    for (NSUInteger i = 0; i < labels.count; i++) {
        UILabel *lbl = labels[i];
        [origTexts addObject:lbl.text ?: @""];
        CGRect inWin = [lbl convertRect:lbl.bounds toView:win];
        lbl.text = (inWin.origin.y < 115.0) ? @"私密会话" : [NSString stringWithFormat:@"联系人 %c", (char)('A' + (i % 26))];
    }

    // Hide our own floating AI+ pill during capture
    UIView *pill = [win viewWithTag:0x57475041];
    BOOL prevPillHidden = pill ? pill.hidden : YES;
    if (pill) pill.hidden = YES;

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = [UIScreen mainScreen].scale;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:win.bounds.size format:fmt];
    UIImage *shot = [renderer imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
        [win drawViewHierarchyInRect:win.bounds afterScreenUpdates:YES];
    }];

    // Instantly restore every masked view
    for (UIView *m in addedMasks) [m removeFromSuperview];
    for (NSUInteger i = 0; i < labels.count; i++) labels[i].text = origTexts[i];
    if (pill) pill.hidden = prevPillHidden;

    if (!shot) {
        [WGPCommon showToast:@"脱敏截图生成失败"];
        return;
    }

    [WGPCommon hapticMedium];
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[shot] applicationActivities:nil];
    [WGPCommon presentViewControllerSafely:share];
    [WGPCommon showToast:[NSString stringWithFormat:@"已自动脱敏 %lu 处头像与 %lu 处昵称",
                          (unsigned long)avatars.count, (unsigned long)labels.count]];
    (void)chatVC;
}

- (NSString *)briefStatusSummary {
    NSUInteger c1 = [self allSendConfirmChats].count;
    NSUInteger c2 = [self allFaceIDLockedChats].count;
    if (c1 == 0 && c2 == 0) return @"脱敏截图 / 锁";
    return [NSString stringWithFormat:@"%lu 确认 · %lu 加密", (unsigned long)c1, (unsigned long)c2];
}

@end
