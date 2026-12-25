#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "WGPCommon.h"
#import "WGPWeChatBridge.h"
#import "WGPAICopilot.h"
#import "WGPDiagnostics.h"
#import "WGPBackupManager.h"
#import "WGPBubbleEngine.h"
#import "WGPBackdropEngine.h"
#import "WGPMotionHaptics.h"
#import "WGPPrivacyGuard.h"
#import "WGPSystemTools.h"
#import "WGPControlCenter.h"

static NSInteger const kWGPFloatingPillTag = 0x57475041;
static NSString * const kWGPPillPosYKey    = @"wgp_floating_pill_y";

@interface WGPBootstrapManager : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, strong, nullable) UIVisualEffectView *floatingPill;
@property (nonatomic, weak, nullable) UIWindow *attachedWindow;
@property (nonatomic, assign) BOOL inChatPage;
@end

@implementation WGPBootstrapManager

+ (instancetype)shared {
    static WGPBootstrapManager *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[WGPBootstrapManager alloc] init];
    });
    return inst;
}

- (void)start {
    [WGPCommon registerDefaultPreferences];
    [WGPDiagnostics beginLaunchWatchdog];
    [self installLifecycleObservers];
    [self swizzleChatViewControllerHooks];

    // Delay UI attachment, Bubble/Motion/Privacy hooks & WCPluginsMgr registration until UIApplication finishes booting
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [[WGPBubbleEngine shared] installHooks];
        [[WGPMotionHaptics shared] installHooks];
        [[WGPPrivacyGuard shared] installHooks];
    });

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [WGPWeChatBridge tryRegisterWithWCPluginsMgrTitle:@"WCGlass Plus"
                                                  version:kWGPVersion
                                      controllerClassName:@"WGPControlCenterViewController"];
        [self ensureGlobalGestureAndPill];
        [self checkSafeModePromptIfNeeded];
        [WGPSystemTools checkAndAlertExpiringCertificateOnLaunch];
    });
}

- (void)installLifecycleObservers {
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];

    [nc addObserver:self selector:@selector(onDidBecomeActive)
               name:UIApplicationDidBecomeActiveNotification object:nil];
    [nc addObserver:self selector:@selector(onDidEnterBackground)
               name:UIApplicationDidEnterBackgroundNotification object:nil];
    [nc addObserver:self selector:@selector(onThermalStateChanged)
               name:NSProcessInfoThermalStateDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(onThermalStateChanged)
               name:NSProcessInfoPowerStateDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(onPrefsChanged)
               name:@"WGPPreferencesDidChange" object:nil];
}

- (void)onDidBecomeActive {
    [self ensureGlobalGestureAndPill];
    UIWindow *win = [WGPCommon activeKeyWindow];
    if (win) {
        [[WGPBackupManager shared] handleInterfaceStyleChange:win.traitCollection.userInterfaceStyle];
    }
}

- (void)onDidEnterBackground {
    // Re-lock Face ID protected sessions whenever app leaves foreground
    [[WGPPrivacyGuard shared] relockAllSessions];
    if (![WGPCommon boolForKey:kWGPPrefThermalGuardEnabled defaultValue:YES]) return;
    double mem = [WGPCommon currentMemoryFootprintMB];
    if (mem > 380.0) {
        [[NSURLCache sharedURLCache] removeAllCachedResponses];
        [[WGPBubbleEngine shared] invalidateCachesAndBumpGeneration];
    }
}

- (void)onThermalStateChanged {
    [[WGPBackdropEngine shared] updateThermalOrPowerState];
    if (![WGPCommon boolForKey:kWGPPrefThermalGuardEnabled defaultValue:YES]) return;
    NSProcessInfoThermalState state = [WGPCommon currentThermalState];
    if (state == NSProcessInfoThermalStateSerious || state == NSProcessInfoThermalStateCritical) {
        [[NSURLCache sharedURLCache] removeAllCachedResponses];
        [WGPCommon showToast:[NSString stringWithFormat:@"检测到设备%@，已自动降帧并释放缓存减负", [WGPCommon thermalStateLabel]]];
    }
}

- (void)onPrefsChanged {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self updateFloatingPillVisibility];
        [[WGPBubbleEngine shared] refreshVisibleChatBubbles];
        [[WGPBackdropEngine shared] refreshActiveBackdrop];
        [[WGPMotionHaptics shared] refreshInputBarGlow];
    });
}

- (void)checkSafeModePromptIfNeeded {
    if (![WGPDiagnostics didTriggerSafeModeThisLaunch]) return;
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"WCGlass Plus 安全模式守护"
                                                              message:@"检测到微信连续异常重启。是否先备份当前配置，并暂时关闭高负载动态样式以恢复稳定？"
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"忽略并重置计数" style:UIAlertActionStyleCancel handler:^(__unused UIAlertAction *a) {
        [WGPDiagnostics resetCrashCounter];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"备份并启用安全回退" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
        [[WGPBackupManager shared] applySafeModeFallback];
        [WGPDiagnostics resetCrashCounter];
        [WGPCommon showToast:@"已保存「崩溃前自动保护快照」并回退高负载样式"];
    }]];
    [WGPCommon presentViewControllerSafely:ac];
}

#pragma mark - Global Gesture & Floating AI Pill

- (void)ensureGlobalGestureAndPill {
    UIWindow *win = [WGPCommon activeKeyWindow];
    if (!win) return;

    if (self.attachedWindow != win) {
        self.attachedWindow = win;
        // Three-finger double tap anywhere -> open WCGlass Plus Control Center
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onGlobalTripleTap:)];
        tap.numberOfTouchesRequired = 3;
        tap.numberOfTapsRequired = 2;
        tap.cancelsTouchesInView = NO;
        tap.delegate = self;
        [win addGestureRecognizer:tap];
    }

    if (!self.floatingPill || self.floatingPill.superview != win) {
        UIView *old = [win viewWithTag:kWGPFloatingPillTag];
        if (old) [old removeFromSuperview];

        UIVisualEffectView *pill = [WGPCommon makeGlassCardWithCornerRadius:18.0];
        pill.tag = kWGPFloatingPillTag;
        CGFloat savedY = [[NSUserDefaults standardUserDefaults] doubleForKey:kWGPPillPosYKey];
        if (savedY < 100.0 || savedY > win.bounds.size.height - 160.0) {
            savedY = win.bounds.size.height * 0.42;
        }
        pill.frame = CGRectMake(win.bounds.size.width - 54.0, savedY, 46.0, 36.0);
        pill.alpha = 0.88;

        UILabel *lbl = [[UILabel alloc] initWithFrame:pill.bounds];
        lbl.text = @"AI+";
        lbl.textAlignment = NSTextAlignmentCenter;
        lbl.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
        lbl.textColor = [UIColor labelColor];
        lbl.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [pill.contentView addSubview:lbl];

        UITapGestureRecognizer *pillTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onPillTapped)];
        [pill addGestureRecognizer:pillTap];

        UILongPressGestureRecognizer *pillLong = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(onPillLongPressed:)];
        pillLong.minimumPressDuration = 0.45;
        [pill addGestureRecognizer:pillLong];

        UIPanGestureRecognizer *pillPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onPillDragged:)];
        [pill addGestureRecognizer:pillPan];

        [win addSubview:pill];
        self.floatingPill = pill;
    }

    [self updateFloatingPillVisibility];
}

- (void)updateFloatingPillVisibility {
    if (!self.floatingPill) return;
    BOOL enabled = [WGPCommon boolForKey:kWGPPrefFloatingPillEnabled defaultValue:YES];
    BOOL stealth = [[WGPBackupManager shared] isStealthModeActive];
    BOOL show = enabled && !stealth && self.inChatPage;
    self.floatingPill.hidden = !show;
    if (show && self.floatingPill.superview) {
        [self.floatingPill.superview bringSubviewToFront:self.floatingPill];
    }
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    return YES;
}

- (void)onGlobalTripleTap:(UITapGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateEnded) return;
    if (![WGPCommon boolForKey:kWGPPrefGestureEnabled defaultValue:YES]) return;
    [WGPCommon hapticMedium];
    [WGPControlCenterViewController presentControlCenter];
}

- (void)onPillTapped {
    [WGPCommon hapticLight];
    [[WGPAICopilot shared] presentChatActionSheetForChatVC:[WGPWeChatBridge currentChatViewController]];
}

- (void)onPillLongPressed:(UILongPressGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateBegan) return;
    [WGPCommon hapticMedium];
    [WGPControlCenterViewController presentControlCenter];
}

- (void)onPillDragged:(UIPanGestureRecognizer *)pan {
    UIView *v = self.floatingPill;
    UIView *sup = v.superview;
    if (!v || !sup) return;
    CGPoint trans = [pan translationInView:sup];
    v.center = CGPointMake(v.center.x + trans.x, v.center.y + trans.y);
    [pan setTranslation:CGPointZero inView:sup];

    if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        CGFloat minY = sup.safeAreaInsets.top + 60.0;
        CGFloat maxY = sup.bounds.size.height - sup.safeAreaInsets.bottom - 100.0;
        CGFloat targetY = MAX(minY, MIN(maxY, v.frame.origin.y));
        CGFloat targetX = (v.center.x < sup.bounds.size.width * 0.5) ? 8.0 : (sup.bounds.size.width - v.bounds.size.width - 8.0);
        [[NSUserDefaults standardUserDefaults] setDouble:targetY forKey:kWGPPillPosYKey];
        [UIView animateWithDuration:0.28 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0.5 options:0 animations:^{
            v.frame = CGRectMake(targetX, targetY, v.bounds.size.width, v.bounds.size.height);
        } completion:nil];
    }
}

#pragma mark - Pure ObjC Runtime Swizzling (Zero Substrate Dependency)

- (void)swizzleChatViewControllerHooks {
    Class vcCls = [UIViewController class];

    // Hook viewDidAppear: to track chat entry cleanly
    SEL origAppearSel = @selector(viewDidAppear:);
    SEL swizAppearSel = NSSelectorFromString(@"wgp_viewDidAppear:");
    Method origAppear = class_getInstanceMethod(vcCls, origAppearSel);
    IMP newAppearIMP = imp_implementationWithBlock(^(UIViewController *selfVC, BOOL animated) {
        ((void (*)(id, SEL, BOOL))objc_msgSend)(selfVC, swizAppearSel, animated);
        if ([WGPWeChatBridge isChatViewController:selfVC]) {
            WGPBootstrapManager *mgr = [WGPBootstrapManager shared];
            mgr.inChatPage = YES;
            NSString *cid = [WGPWeChatBridge chatIDForViewController:selfVC];
            [[WGPBubbleEngine shared] setActiveChatID:cid];
            [[WGPBackdropEngine shared] attachToChatViewController:selfVC];
            [[WGPMotionHaptics shared] applyInputBarGlowForChatVC:selfVC];
            [[WGPPrivacyGuard shared] applyLockOverlayIfNeededForChatVC:selfVC];
            [mgr ensureGlobalGestureAndPill];
        }
    });
    if (origAppear && class_addMethod(vcCls, swizAppearSel, newAppearIMP, method_getTypeEncoding(origAppear))) {
        Method swizAppear = class_getInstanceMethod(vcCls, swizAppearSel);
        method_exchangeImplementations(origAppear, swizAppear);
    }

    // Hook viewWillDisappear: to auto-hide chat AI pill when leaving chat
    SEL origDisSel = @selector(viewWillDisappear:);
    SEL swizDisSel = NSSelectorFromString(@"wgp_viewWillDisappear:");
    Method origDis = class_getInstanceMethod(vcCls, origDisSel);
    IMP newDisIMP = imp_implementationWithBlock(^(UIViewController *selfVC, BOOL animated) {
        ((void (*)(id, SEL, BOOL))objc_msgSend)(selfVC, swizDisSel, animated);
        if ([WGPWeChatBridge isChatViewController:selfVC]) {
            WGPBootstrapManager *mgr = [WGPBootstrapManager shared];
            mgr.inChatPage = NO;
            [[WGPBackdropEngine shared] detachFromChatViewController:selfVC];
            [mgr updateFloatingPillVisibility];
        }
    });
    if (origDis && class_addMethod(vcCls, swizDisSel, newDisIMP, method_getTypeEncoding(origDis))) {
        Method swizDis = class_getInstanceMethod(vcCls, swizDisSel);
        method_exchangeImplementations(origDis, swizDis);
    }

    // Hook traitCollectionDidChange: on UIWindow for automatic Day/Night preset switching
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    Class winCls = [UIWindow class];
    SEL origTraitSel = @selector(traitCollectionDidChange:);
    SEL swizTraitSel = NSSelectorFromString(@"wgp_traitCollectionDidChange:");
    Method origTrait = class_getInstanceMethod(winCls, origTraitSel);
    IMP newTraitIMP = imp_implementationWithBlock(^(UIWindow *selfWin, UITraitCollection *prev) {
        ((void (*)(id, SEL, id))objc_msgSend)(selfWin, swizTraitSel, prev);
        if (prev && selfWin.traitCollection.userInterfaceStyle != prev.userInterfaceStyle) {
            [[WGPBackupManager shared] handleInterfaceStyleChange:selfWin.traitCollection.userInterfaceStyle];
        }
    });
    if (origTrait && class_addMethod(winCls, swizTraitSel, newTraitIMP, method_getTypeEncoding(origTrait))) {
        Method swizTrait = class_getInstanceMethod(winCls, swizTraitSel);
        method_exchangeImplementations(origTrait, swizTrait);
    }
#pragma clang diagnostic pop
}

@end

__attribute__((constructor))
static void wgp_entry(void) {
    @autoreleasepool {
        [[WGPBootstrapManager shared] start];
    }
}
