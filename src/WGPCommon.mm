#import "WGPCommon.h"
#import <mach/mach.h>

NSString * const kWGPVersion                    = @"2.0.0";

NSString * const kWGPPrefFloatingPillEnabled    = @"wgp_floating_pill_enabled";
NSString * const kWGPPrefGestureEnabled         = @"wgp_gesture_enabled";
NSString * const kWGPPrefThermalGuardEnabled    = @"wgp_thermal_guard_enabled";
NSString * const kWGPPrefSafeModeEnabled        = @"wgp_safe_mode_enabled";
NSString * const kWGPPrefStealthModeActive      = @"wgp_stealth_mode_active";
NSString * const kWGPPrefAutoThemeSwitchEnabled = @"wgp_auto_theme_switch_enabled";
NSString * const kWGPPrefLightPresetName        = @"wgp_light_preset_name";
NSString * const kWGPPrefDarkPresetName         = @"wgp_dark_preset_name";

NSString * const kWGPPrefAIBaseURL              = @"wgp_ai_base_url";
NSString * const kWGPPrefAIAPIKey               = @"wgp_ai_api_key";
NSString * const kWGPPrefAIModel                = @"wgp_ai_model";
NSString * const kWGPPrefAISystemPrompt         = @"wgp_ai_system_prompt";
NSString * const kWGPPrefAISummaryCount         = @"wgp_ai_summary_count";
NSString * const kWGPPrefAIStreamEnabled        = @"wgp_ai_stream_enabled";
NSString * const kWGPPrefAICachedModels         = @"wgp_ai_cached_models";
NSString * const kWGPPrefAICustomPersonas       = @"wgp_ai_custom_personas";

NSString * const kWGPPrefWebDAVURL              = @"wgp_webdav_url";
NSString * const kWGPPrefWebDAVUser             = @"wgp_webdav_user";
NSString * const kWGPPrefWebDAVPass             = @"wgp_webdav_pass";

NSString * const kWGPPrefBubbleEnabled            = @"wgp_bubble_enabled";
NSString * const kWGPPrefBubbleSenderMode         = @"wgp_bubble_sender_mode";
NSString * const kWGPPrefBubbleReceiverMode       = @"wgp_bubble_receiver_mode";
NSString * const kWGPPrefBubbleSenderColorIdx     = @"wgp_bubble_sender_color_idx";
NSString * const kWGPPrefBubbleReceiverColorIdx   = @"wgp_bubble_receiver_color_idx";
NSString * const kWGPPrefBubbleOpacity            = @"wgp_bubble_opacity";
NSString * const kWGPPrefBubbleGloss              = @"wgp_bubble_gloss";
NSString * const kWGPPrefBubbleCornerRadius       = @"wgp_bubble_corner_radius";
NSString * const kWGPPrefBubbleShowJellyDot       = @"wgp_bubble_show_jellydot";
NSString * const kWGPPrefBubbleDarkAdapt          = @"wgp_bubble_dark_adapt";
NSString * const kWGPPrefBubbleCustomGlassOverlay = @"wgp_bubble_custom_glass_overlay";
NSString * const kWGPPrefBubbleSenderFlipX        = @"wgp_bubble_sender_flip_x";
NSString * const kWGPPrefBubbleReceiverFlipX      = @"wgp_bubble_receiver_flip_x";
NSString * const kWGPPrefBubbleCustomCapRatio     = @"wgp_bubble_custom_cap_ratio";
NSString * const kWGPPrefBubbleCustomFitMode      = @"wgp_bubble_custom_fit_mode";
NSString * const kWGPPrefBubbleTextMode           = @"wgp_bubble_text_mode";
NSString * const kWGPPrefPerChatThemes            = @"wgp_per_chat_themes";

NSString * const kWGPPrefBackdropEnabled          = @"wgp_backdrop_enabled";
NSString * const kWGPPrefBackdropPresetIdx        = @"wgp_backdrop_preset_idx";
NSString * const kWGPPrefBackdropAnimate          = @"wgp_backdrop_animate";
NSString * const kWGPPrefBackdropBlur             = @"wgp_backdrop_blur";
NSString * const kWGPPrefBackdropDim              = @"wgp_backdrop_dim";

NSString * const kWGPPrefMotionBubblePop          = @"wgp_motion_bubble_pop";
NSString * const kWGPPrefMotionPopStrength        = @"wgp_motion_pop_strength";
NSString * const kWGPPrefHapticsTabSwitch         = @"wgp_haptics_tab_switch";
NSString * const kWGPPrefHapticsSendMsg           = @"wgp_haptics_send_msg";
NSString * const kWGPPrefHapticsStyle             = @"wgp_haptics_style";
NSString * const kWGPPrefInputBarGlow             = @"wgp_input_bar_glow";

NSString * const kWGPPrefGuardSendConfirmChats    = @"wgp_guard_send_confirm_chats";
NSString * const kWGPPrefGuardFaceIDChats         = @"wgp_guard_faceid_chats";
NSString * const kWGPPrefPrivacyBlurNicknames     = @"wgp_privacy_blur_nicknames";

NSString * const kWGPPrefSavedTodos               = @"wgp_saved_todos";
NSString * const kWGPPrefCertExpiryWarnDays       = @"wgp_cert_expiry_warn_days";

@implementation WGPCommon

+ (void)registerDefaultPreferences {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSDictionary *defaults = @{
        kWGPPrefFloatingPillEnabled: @YES,
        kWGPPrefGestureEnabled: @YES,
        kWGPPrefThermalGuardEnabled: @YES,
        kWGPPrefSafeModeEnabled: @YES,
        kWGPPrefStealthModeActive: @NO,
        kWGPPrefAutoThemeSwitchEnabled: @NO,
        kWGPPrefAIBaseURL: @"https://api.deepseek.com/v1",
        kWGPPrefAIModel: @"deepseek-chat",
        kWGPPrefAISystemPrompt: @"你是集成在微信中的高效中文助手，回答简洁、结构清晰、直击重点。",
        kWGPPrefAISummaryCount: @(60),
        kWGPPrefAIStreamEnabled: @YES,
        kWGPPrefBubbleEnabled: @NO,
        kWGPPrefBubbleSenderMode: @(0),
        kWGPPrefBubbleReceiverMode: @(0),
        kWGPPrefBubbleSenderColorIdx: @(23),
        kWGPPrefBubbleReceiverColorIdx: @(13),
        kWGPPrefBubbleOpacity: @(0.78),
        kWGPPrefBubbleGloss: @(1.0),
        kWGPPrefBubbleCornerRadius: @(18.0),
        kWGPPrefBubbleShowJellyDot: @YES,
        kWGPPrefBubbleDarkAdapt: @YES,
        kWGPPrefBubbleCustomGlassOverlay: @NO,
        kWGPPrefBubbleSenderFlipX: @NO,
        kWGPPrefBubbleReceiverFlipX: @NO,
        kWGPPrefBubbleCustomCapRatio: @(0.42),
        kWGPPrefBubbleCustomFitMode: @(0),
        kWGPPrefBubbleTextMode: @(0),
        kWGPPrefBackdropEnabled: @NO,
        kWGPPrefBackdropPresetIdx: @(0),
        kWGPPrefBackdropAnimate: @YES,
        kWGPPrefBackdropBlur: @(0.25),
        kWGPPrefBackdropDim: @(0.12),
        kWGPPrefMotionBubblePop: @NO,
        kWGPPrefMotionPopStrength: @(1),
        kWGPPrefHapticsTabSwitch: @NO,
        kWGPPrefHapticsSendMsg: @NO,
        kWGPPrefHapticsStyle: @(0),
        kWGPPrefInputBarGlow: @NO,
        kWGPPrefPrivacyBlurNicknames: @YES,
        kWGPPrefCertExpiryWarnDays: @(3),
    };
    [ud registerDefaults:defaults];
}

+ (BOOL)boolForKey:(NSString *)key defaultValue:(BOOL)defVal {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if ([ud objectForKey:key] == nil) return defVal;
    return [ud boolForKey:key];
}

+ (NSString *)stringForKey:(NSString *)key defaultValue:(NSString *)defVal {
    NSString *v = [[NSUserDefaults standardUserDefaults] stringForKey:key];
    return v.length > 0 ? v : defVal;
}

+ (NSInteger)integerForKey:(NSString *)key defaultValue:(NSInteger)defVal {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if ([ud objectForKey:key] == nil) return defVal;
    return [ud integerForKey:key];
}

+ (double)doubleForKey:(NSString *)key defaultValue:(double)defVal {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if ([ud objectForKey:key] == nil) return defVal;
    return [ud doubleForKey:key];
}

+ (nullable UIWindow *)activeKeyWindow {
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (scene.activationState != UISceneActivationStateForegroundActive) continue;
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *ws = (UIWindowScene *)scene;
        for (UIWindow *w in ws.windows) {
            if (w.isKeyWindow && !w.isHidden && w.alpha > 0.01) {
                return w;
            }
        }
        for (UIWindow *w in ws.windows) {
            if (!w.isHidden && w.alpha > 0.01 && w.windowLevel == UIWindowLevelNormal) {
                return w;
            }
        }
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return [UIApplication sharedApplication].keyWindow;
#pragma clang diagnostic pop
}

+ (nullable UIViewController *)topMostViewController {
    UIWindow *win = [self activeKeyWindow];
    UIViewController *vc = win.rootViewController;
    while (vc) {
        if (vc.presentedViewController && !vc.presentedViewController.isBeingDismissed) {
            vc = vc.presentedViewController;
        } else if ([vc isKindOfClass:[UINavigationController class]]) {
            vc = ((UINavigationController *)vc).visibleViewController ?: ((UINavigationController *)vc).topViewController;
        } else if ([vc isKindOfClass:[UITabBarController class]]) {
            vc = ((UITabBarController *)vc).selectedViewController;
        } else {
            break;
        }
    }
    return vc;
}

+ (void)presentViewControllerSafely:(UIViewController *)vc {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = [self topMostViewController];
        if (!top) return;
        if (vc.popoverPresentationController && !vc.popoverPresentationController.sourceView && !vc.popoverPresentationController.barButtonItem) {
            vc.popoverPresentationController.sourceView = top.view;
            vc.popoverPresentationController.sourceRect = CGRectMake(top.view.bounds.size.width * 0.5, top.view.bounds.size.height * 0.5, 1, 1);
            vc.popoverPresentationController.permittedArrowDirections = 0;
        }
        [top presentViewController:vc animated:YES completion:nil];
    });
}

+ (void)showToast:(NSString *)message {
    [self showToast:message duration:2.2];
}

+ (void)showToast:(NSString *)message duration:(NSTimeInterval)duration {
    if (message.length == 0) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = [self activeKeyWindow];
        if (!win) return;

        static NSInteger const kToastTag = 0x57475054;
        UIView *old = [win viewWithTag:kToastTag];
        if (old) [old removeFromSuperview];

        UIVisualEffectView *pill = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark]];
        pill.tag = kToastTag;
        pill.layer.cornerRadius = 18.0;
        pill.clipsToBounds = YES;
        pill.layer.borderWidth = 0.6;
        pill.layer.borderColor = [[UIColor colorWithWhite:1.0 alpha:0.22] CGColor];
        pill.translatesAutoresizingMaskIntoConstraints = NO;
        pill.alpha = 0.0;

        UILabel *lbl = [[UILabel alloc] init];
        lbl.text = message;
        lbl.textColor = [UIColor whiteColor];
        lbl.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
        lbl.numberOfLines = 3;
        lbl.textAlignment = NSTextAlignmentCenter;
        lbl.translatesAutoresizingMaskIntoConstraints = NO;

        [pill.contentView addSubview:lbl];
        [win addSubview:pill];

        [NSLayoutConstraint activateConstraints:@[
            [lbl.topAnchor constraintEqualToAnchor:pill.contentView.topAnchor constant:10],
            [lbl.bottomAnchor constraintEqualToAnchor:pill.contentView.bottomAnchor constant:-10],
            [lbl.leadingAnchor constraintEqualToAnchor:pill.contentView.leadingAnchor constant:16],
            [lbl.trailingAnchor constraintEqualToAnchor:pill.contentView.trailingAnchor constant:-16],

            [pill.centerXAnchor constraintEqualToAnchor:win.centerXAnchor],
            [pill.widthAnchor constraintLessThanOrEqualToAnchor:win.widthAnchor multiplier:0.84],
            [pill.bottomAnchor constraintEqualToAnchor:win.safeAreaLayoutGuide.bottomAnchor constant:-64],
        ]];

        pill.transform = CGAffineTransformMakeTranslation(0, 12);
        [UIView animateWithDuration:0.25 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0.6 options:0 animations:^{
            pill.alpha = 1.0;
            pill.transform = CGAffineTransformIdentity;
        } completion:^(BOOL finished) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(duration * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [UIView animateWithDuration:0.25 animations:^{
                    pill.alpha = 0.0;
                    pill.transform = CGAffineTransformMakeTranslation(0, 8);
                } completion:^(BOOL f) {
                    [pill removeFromSuperview];
                }];
            });
        }];
    });
}

+ (void)hapticLight {
    UIImpactFeedbackGenerator *gen = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [gen impactOccurred];
}

+ (void)hapticMedium {
    UIImpactFeedbackGenerator *gen = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [gen impactOccurred];
}

+ (double)currentMemoryFootprintMB {
    task_vm_info_data_t vmInfo;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    kern_return_t kr = task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&vmInfo, &count);
    if (kr == KERN_SUCCESS) {
        return (double)vmInfo.phys_footprint / (1024.0 * 1024.0);
    }
    return 0.0;
}

+ (NSProcessInfoThermalState)currentThermalState {
    return [NSProcessInfo processInfo].thermalState;
}

+ (NSString *)thermalStateLabel {
    switch ([self currentThermalState]) {
        case NSProcessInfoThermalStateNominal:  return @"正常";
        case NSProcessInfoThermalStateFair:     return @"微热";
        case NSProcessInfoThermalStateSerious:  return @"较热";
        case NSProcessInfoThermalStateCritical: return @"严重发热";
    }
    return @"未知";
}

+ (BOOL)isLowPowerMode {
    return [NSProcessInfo processInfo].isLowPowerModeEnabled;
}

+ (UIVisualEffectView *)makeGlassCardWithCornerRadius:(CGFloat)radius {
    UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial];
    UIVisualEffectView *v = [[UIVisualEffectView alloc] initWithEffect:blur];
    v.layer.cornerRadius = radius;
    v.clipsToBounds = YES;
    v.layer.borderWidth = 0.7;
    v.layer.borderColor = [[UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [UIColor colorWithWhite:1.0 alpha:0.16]
            : [UIColor colorWithWhite:0.0 alpha:0.08];
    }] CGColor];
    return v;
}

+ (UIButton *)makeGlassPillButtonWithTitle:(NSString *)title filled:(BOOL)filled {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    [btn setTitle:title forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    btn.layer.cornerRadius = 16.0;
    btn.clipsToBounds = YES;
    if (filled) {
        btn.backgroundColor = [UIColor labelColor];
        [btn setTitleColor:[UIColor systemBackgroundColor] forState:UIControlStateNormal];
    } else {
        btn.backgroundColor = [UIColor secondarySystemFillColor];
        [btn setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    btn.contentEdgeInsets = UIEdgeInsetsMake(8, 14, 8, 14);
#pragma clang diagnostic pop
    return btn;
}

@end
