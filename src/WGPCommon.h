#pragma once

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const kWGPVersion;

// Preference keys
FOUNDATION_EXPORT NSString * const kWGPPrefFloatingPillEnabled;
FOUNDATION_EXPORT NSString * const kWGPPrefGestureEnabled;
FOUNDATION_EXPORT NSString * const kWGPPrefThermalGuardEnabled;
FOUNDATION_EXPORT NSString * const kWGPPrefSafeModeEnabled;
FOUNDATION_EXPORT NSString * const kWGPPrefStealthModeActive;
FOUNDATION_EXPORT NSString * const kWGPPrefAutoThemeSwitchEnabled;
FOUNDATION_EXPORT NSString * const kWGPPrefLightPresetName;
FOUNDATION_EXPORT NSString * const kWGPPrefDarkPresetName;

// AI Config keys
FOUNDATION_EXPORT NSString * const kWGPPrefAIBaseURL;
FOUNDATION_EXPORT NSString * const kWGPPrefAIAPIKey;
FOUNDATION_EXPORT NSString * const kWGPPrefAIModel;
FOUNDATION_EXPORT NSString * const kWGPPrefAISystemPrompt;
FOUNDATION_EXPORT NSString * const kWGPPrefAISummaryCount;
FOUNDATION_EXPORT NSString * const kWGPPrefAIStreamEnabled;
FOUNDATION_EXPORT NSString * const kWGPPrefAICachedModels;
FOUNDATION_EXPORT NSString * const kWGPPrefAICustomPersonas;

// WebDAV keys
FOUNDATION_EXPORT NSString * const kWGPPrefWebDAVURL;
FOUNDATION_EXPORT NSString * const kWGPPrefWebDAVUser;
FOUNDATION_EXPORT NSString * const kWGPPrefWebDAVPass;

// Liquid Glass Bubble Studio keys (v1.1.0)
FOUNDATION_EXPORT NSString * const kWGPPrefBubbleEnabled;
FOUNDATION_EXPORT NSString * const kWGPPrefBubbleSenderMode;
FOUNDATION_EXPORT NSString * const kWGPPrefBubbleReceiverMode;
FOUNDATION_EXPORT NSString * const kWGPPrefBubbleSenderColorIdx;
FOUNDATION_EXPORT NSString * const kWGPPrefBubbleReceiverColorIdx;
FOUNDATION_EXPORT NSString * const kWGPPrefBubbleOpacity;
FOUNDATION_EXPORT NSString * const kWGPPrefBubbleGloss;
FOUNDATION_EXPORT NSString * const kWGPPrefBubbleCornerRadius;
FOUNDATION_EXPORT NSString * const kWGPPrefBubbleShowJellyDot;
FOUNDATION_EXPORT NSString * const kWGPPrefBubbleDarkAdapt;
FOUNDATION_EXPORT NSString * const kWGPPrefBubbleCustomGlassOverlay;
FOUNDATION_EXPORT NSString * const kWGPPrefBubbleSenderFlipX;
FOUNDATION_EXPORT NSString * const kWGPPrefBubbleReceiverFlipX;
FOUNDATION_EXPORT NSString * const kWGPPrefBubbleCustomCapRatio;
FOUNDATION_EXPORT NSString * const kWGPPrefBubbleCustomFitMode;
FOUNDATION_EXPORT NSString * const kWGPPrefBubbleTextMode;
FOUNDATION_EXPORT NSString * const kWGPPrefPerChatThemes;

// Aurora Dynamic Backdrop keys (v2.0.0)
FOUNDATION_EXPORT NSString * const kWGPPrefBackdropEnabled;
FOUNDATION_EXPORT NSString * const kWGPPrefBackdropPresetIdx;
FOUNDATION_EXPORT NSString * const kWGPPrefBackdropAnimate;
FOUNDATION_EXPORT NSString * const kWGPPrefBackdropBlur;
FOUNDATION_EXPORT NSString * const kWGPPrefBackdropDim;

// Motion & Haptics keys (v2.0.0)
FOUNDATION_EXPORT NSString * const kWGPPrefMotionBubblePop;
FOUNDATION_EXPORT NSString * const kWGPPrefMotionPopStrength;
FOUNDATION_EXPORT NSString * const kWGPPrefHapticsTabSwitch;
FOUNDATION_EXPORT NSString * const kWGPPrefHapticsSendMsg;
FOUNDATION_EXPORT NSString * const kWGPPrefHapticsStyle;
FOUNDATION_EXPORT NSString * const kWGPPrefInputBarGlow;

// Privacy & Anti-Mis-send Guard keys (v2.0.0)
FOUNDATION_EXPORT NSString * const kWGPPrefGuardSendConfirmChats;
FOUNDATION_EXPORT NSString * const kWGPPrefGuardFaceIDChats;
FOUNDATION_EXPORT NSString * const kWGPPrefPrivacyBlurNicknames;

// Local Todos & Cert Alert keys (v2.0.0)
FOUNDATION_EXPORT NSString * const kWGPPrefSavedTodos;
FOUNDATION_EXPORT NSString * const kWGPPrefCertExpiryWarnDays;

@interface WGPCommon : NSObject

+ (nullable UIWindow *)activeKeyWindow;
+ (nullable UIViewController *)topMostViewController;
+ (void)presentViewControllerSafely:(UIViewController *)vc;

+ (void)showToast:(NSString *)message;
+ (void)showToast:(NSString *)message duration:(NSTimeInterval)duration;
+ (void)hapticLight;
+ (void)hapticMedium;

// Device & Process metrics
+ (double)currentMemoryFootprintMB;
+ (NSString *)thermalStateLabel;
+ (NSProcessInfoThermalState)currentThermalState;
+ (BOOL)isLowPowerMode;

// Liquid Glass UI helpers
+ (UIVisualEffectView *)makeGlassCardWithCornerRadius:(CGFloat)radius;
+ (UIButton *)makeGlassPillButtonWithTitle:(NSString *)title filled:(BOOL)filled;

// Default values bootstrap
+ (void)registerDefaultPreferences;
+ (BOOL)boolForKey:(NSString *)key defaultValue:(BOOL)defVal;
+ (NSString *)stringForKey:(NSString *)key defaultValue:(NSString *)defVal;
+ (NSInteger)integerForKey:(NSString *)key defaultValue:(NSInteger)defVal;
+ (double)doubleForKey:(NSString *)key defaultValue:(double)defVal;

@end

NS_ASSUME_NONNULL_END
