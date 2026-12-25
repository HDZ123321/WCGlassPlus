#pragma once

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Motion & Haptics Lab (v2.0.0):
// - Spring pop-in animation for incoming/outgoing chat message bubbles
// - Global Taptic Engine feedback on Tab switches & message sends
// - Liquid Glass glowing border for WeChat bottom input bar matched to bubble accent color

@interface WGPMotionHaptics : NSObject

+ (instancetype)shared;

- (void)installHooks;
- (void)triggerConfiguredHaptic;
- (void)animateMessageCellIfNeeded:(UIView *)cell;
- (void)applyInputBarGlowForChatVC:(nullable UIViewController *)chatVC;
- (void)refreshInputBarGlow;
- (NSString *)briefStatusSummary;

@end

NS_ASSUME_NONNULL_END
