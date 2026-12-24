#pragma once

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface WGPInjectedPluginInfo : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *path;
@property (nonatomic, assign) BOOL isWCGlassCore;
@property (nonatomic, assign) BOOL isWCGlassXiuTu;
@end

@interface WGPHookAuditItem : NSObject
@property (nonatomic, copy) NSString *targetClass;
@property (nonatomic, copy) NSString *selectorName;
@property (nonatomic, copy) NSString *ownerImage;
@property (nonatomic, assign) BOOL isHookedByThirdParty;
@end

@interface WGPDiagnostics : NSObject

// Safe Mode Watchdog
+ (void)beginLaunchWatchdog;
+ (void)markLaunchStable;
+ (BOOL)didTriggerSafeModeThisLaunch;
+ (NSInteger)consecutiveCrashCount;
+ (void)resetCrashCounter;

// Runtime inspection
+ (NSArray<WGPInjectedPluginInfo *> *)loadedThirdPartyDylibs;
+ (BOOL)isWCGlassLoaded;
+ (BOOL)isWCGlassXiuTuPresentOnDiskOrLoaded;
+ (NSArray<WGPHookAuditItem *> *)auditCriticalWeChatHooks;
+ (NSString *)generateFullDiagnosticReport;

@end

NS_ASSUME_NONNULL_END
