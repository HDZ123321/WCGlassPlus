#import "WGPMotionHaptics.h"
#import "WGPCommon.h"
#import "WGPBubbleEngine.h"
#import "WGPBackupManager.h"
#import "WGPWeChatBridge.h"
#import <objc/runtime.h>
#import <objc/message.h>

static const void *kWGPLastAnimTsKey = &kWGPLastAnimTsKey;
static NSInteger const kWGPInputGlowTag = 0x57475047;

@interface WGPMotionHaptics ()
@property (nonatomic, assign) BOOL hooksInstalled;
@property (nonatomic, assign) CFTimeInterval chatEnterTimestamp;
@property (nonatomic, weak, nullable) UIViewController *lastChatVC;
@end

@implementation WGPMotionHaptics

+ (instancetype)shared {
    static WGPMotionHaptics *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[WGPMotionHaptics alloc] init];
    });
    return inst;
}

- (void)triggerConfiguredHaptic {
    NSInteger style = [WGPCommon integerForKey:kWGPPrefHapticsStyle defaultValue:0];
    UIImpactFeedbackStyle s = UIImpactFeedbackStyleSoft;
    if (style == 1) s = UIImpactFeedbackStyleLight;
    else if (style == 2) s = UIImpactFeedbackStyleMedium;
    UIImpactFeedbackGenerator *gen = [[UIImpactFeedbackGenerator alloc] initWithStyle:s];
    [gen prepare];
    [gen impactOccurred];
}

- (void)installHooks {
    if (self.hooksInstalled) return;
    self.hooksInstalled = YES;

    // 1. Hook UITabBarController setSelectedIndex: for crisp Taptic Engine feedback on bottom tab switches
    Class tabCls = [UITabBarController class];
    SEL origSel = @selector(setSelectedIndex:);
    Method origM = class_getInstanceMethod(tabCls, origSel);
    if (origM) {
        IMP origIMP = method_getImplementation(origM);
        const char *types = method_getTypeEncoding(origM);
        IMP newIMP = imp_implementationWithBlock(^(UITabBarController *selfObj, NSUInteger idx) {
            NSUInteger prev = selfObj.selectedIndex;
            ((void (*)(id, SEL, NSUInteger))origIMP)(selfObj, origSel, idx);
            if (prev != idx && [WGPCommon boolForKey:kWGPPrefHapticsTabSwitch defaultValue:NO]) {
                [[WGPMotionHaptics shared] triggerConfiguredHaptic];
            }
        });
        if (!class_addMethod(tabCls, origSel, newIMP, types)) {
            method_setImplementation(origM, newIMP);
        }
    }
}

- (void)animateMessageCellIfNeeded:(UIView *)cell {
    if (!cell || !cell.window) return;
    if (![WGPCommon boolForKey:kWGPPrefMotionBubblePop defaultValue:NO]) return;
    if ([[WGPBackupManager shared] isStealthModeActive]) return;
    if ([WGPCommon isLowPowerMode]) return;

    // Avoid jittering rapidly reused cells during fast fling scrolling
    CFTimeInterval now = CACurrentMediaTime();
    NSNumber *lastTs = objc_getAssociatedObject(cell, kWGPLastAnimTsKey);
    if (lastTs && (now - lastTs.doubleValue) < 0.35) return;
    objc_setAssociatedObject(cell, kWGPLastAnimTsKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    NSInteger strength = [WGPCommon integerForKey:kWGPPrefMotionPopStrength defaultValue:1];
    CGFloat scale = (strength == 0) ? 0.96 : (strength == 2 ? 0.89 : 0.93);
    CGFloat damping = (strength == 2) ? 0.68 : 0.80;
    NSTimeInterval dur = (strength == 0) ? 0.22 : (strength == 2 ? 0.38 : 0.30);

    cell.transform = CGAffineTransformMakeScale(scale, scale);
    cell.alpha = 0.65;
    [UIView animateWithDuration:dur
                          delay:0.0
         usingSpringWithDamping:damping
          initialSpringVelocity:0.6
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        cell.transform = CGAffineTransformIdentity;
        cell.alpha = 1.0;
    } completion:nil];
}

#pragma mark - Input Bar Liquid Glow

- (void)applyInputBarGlowForChatVC:(nullable UIViewController *)chatVC {
    if (!chatVC || !chatVC.isViewLoaded) return;
    self.lastChatVC = chatVC;
    self.chatEnterTimestamp = CACurrentMediaTime();

    BOOL enabled = [WGPCommon boolForKey:kWGPPrefInputBarGlow defaultValue:NO]
                && ![[WGPBackupManager shared] isStealthModeActive];
    UITextView *tv = [WGPWeChatBridge activeChatInputTextViewInVC:chatVC];
    if (!tv) return;

    UIView *target = tv.superview ?: tv;
    UIView *oldGlow = [target viewWithTag:kWGPInputGlowTag];
    if (!enabled) {
        if (oldGlow) [oldGlow removeFromSuperview];
        return;
    }

    UIColor *accent = [[WGPBubbleEngine shared] currentPrimaryAccentColor];
    UIView *glow = oldGlow;
    if (!glow) {
        glow = [[UIView alloc] initWithFrame:target.bounds];
        glow.tag = kWGPInputGlowTag;
        glow.userInteractionEnabled = NO;
        glow.backgroundColor = [UIColor clearColor];
        glow.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [target addSubview:glow];
    }
    glow.frame = target.bounds;
    glow.layer.cornerRadius = MAX(10.0, target.layer.cornerRadius > 2.0 ? target.layer.cornerRadius : 16.0);
    glow.layer.borderWidth = 1.35;
    glow.layer.borderColor = [accent colorWithAlphaComponent:0.78].CGColor;
    glow.layer.shadowColor = accent.CGColor;
    glow.layer.shadowOpacity = 0.42;
    glow.layer.shadowRadius = 6.0;
    glow.layer.shadowOffset = CGSizeZero;

    [glow.layer removeAnimationForKey:@"wgp_breathe"];
    if (![WGPCommon isLowPowerMode]) {
        CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
        pulse.fromValue = @0.58;
        pulse.toValue = @1.0;
        pulse.duration = 2.4;
        pulse.autoreverses = YES;
        pulse.repeatCount = HUGE_VALF;
        pulse.removedOnCompletion = NO;
        [glow.layer addAnimation:pulse forKey:@"wgp_breathe"];
    }
}

- (void)refreshInputBarGlow {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *vc = self.lastChatVC ?: [WGPWeChatBridge currentChatViewController];
        if (vc) [self applyInputBarGlowForChatVC:vc];
    });
}

- (NSString *)briefStatusSummary {
    NSInteger onCount = 0;
    if ([WGPCommon boolForKey:kWGPPrefMotionBubblePop defaultValue:NO]) onCount++;
    if ([WGPCommon boolForKey:kWGPPrefHapticsTabSwitch defaultValue:NO]) onCount++;
    if ([WGPCommon boolForKey:kWGPPrefHapticsSendMsg defaultValue:NO]) onCount++;
    if ([WGPCommon boolForKey:kWGPPrefInputBarGlow defaultValue:NO]) onCount++;
    return onCount > 0 ? [NSString stringWithFormat:@"已开 %ld 项", (long)onCount] : @"未开启";
}

@end
