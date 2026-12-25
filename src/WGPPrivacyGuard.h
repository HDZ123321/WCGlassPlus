#pragma once

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Privacy & Anti-Mis-send Guard (v2.0.0):
// 1. High-risk group/chat send confirmation lock (prevents sending wrong messages to work groups)
// 2. One-tap anonymized privacy screenshot (blurs avatars & masks titles/nicknames automatically)
// 3. Per-chat Face ID / Passcode biometric privacy veil

@interface WGPPrivacyGuard : NSObject

+ (instancetype)shared;

- (void)installHooks;

// 1. Anti-mis-send confirmation list
- (NSDictionary<NSString *, NSString *> *)allSendConfirmChats; // chatID -> title
- (BOOL)isSendConfirmEnabledForChatID:(nullable NSString *)chatID;
- (void)setSendConfirm:(BOOL)enabled forChatID:(NSString *)chatID title:(NSString *)title;

// 2. Face ID per-chat lock list
- (NSDictionary<NSString *, NSString *> *)allFaceIDLockedChats; // chatID -> title
- (BOOL)isFaceIDLockedForChatID:(nullable NSString *)chatID;
- (void)setFaceIDLocked:(BOOL)locked forChatID:(NSString *)chatID title:(NSString *)title;
- (void)applyLockOverlayIfNeededForChatVC:(nullable UIViewController *)chatVC;
- (void)relockAllSessions;

// 3. One-tap anonymized screenshot
- (void)captureAnonymizedScreenshotFromChatVC:(nullable UIViewController *)chatVC;

- (NSString *)briefStatusSummary;

@end

NS_ASSUME_NONNULL_END
