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

// WebDAV keys
FOUNDATION_EXPORT NSString * const kWGPPrefWebDAVURL;
FOUNDATION_EXPORT NSString * const kWGPPrefWebDAVUser;
FOUNDATION_EXPORT NSString * const kWGPPrefWebDAVPass;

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

@end

NS_ASSUME_NONNULL_END
