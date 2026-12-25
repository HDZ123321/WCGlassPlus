#pragma once

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Self-sign Certificate Countdown + Safe Sandbox Cache Cleaner + Multi-Plugin Conflict Radar (v2.0.0)

@interface WGPCertificateInfo : NSObject
@property (nonatomic, assign) BOOL found;
@property (nonatomic, copy) NSString *profileName;
@property (nonatomic, copy) NSString *teamName;
@property (nonatomic, copy) NSString *teamID;
@property (nonatomic, strong, nullable) NSDate *creationDate;
@property (nonatomic, strong, nullable) NSDate *expirationDate;
@property (nonatomic, assign) NSInteger remainingDays;
@property (nonatomic, assign) NSInteger remainingHours;
@property (nonatomic, assign) BOOL isExpiringSoon;
@property (nonatomic, assign) BOOL isExpired;
@end

@interface WGPCacheBreakdown : NSObject
@property (nonatomic, assign) unsigned long long tmpBytes;
@property (nonatomic, assign) unsigned long long cachesBytes;
@property (nonatomic, assign) unsigned long long webKitBytes;
@property (nonatomic, assign) unsigned long long totalCleanableBytes;
@end

@interface WGPSystemTools : NSObject

+ (WGPCertificateInfo *)inspectEmbeddedCertificate;
+ (NSString *)certificateShortBadgeText;
+ (void)checkAndAlertExpiringCertificateOnLaunch;

+ (void)scanCleanableCachesWithCompletion:(void (^)(WGPCacheBreakdown *result))completion;
+ (void)cleanSafeCachesWithCompletion:(void (^)(unsigned long long freedBytes))completion;
+ (NSString *)formatByteCount:(unsigned long long)bytes;

+ (NSArray<NSString *> *)analyzeMultiPluginConflictRisks;

@end

NS_ASSUME_NONNULL_END
