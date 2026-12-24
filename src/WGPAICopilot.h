#pragma once

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^WGPAICompletion)(NSString * _Nullable reply, NSError * _Nullable error);

@interface WGPAICopilot : NSObject

+ (instancetype)shared;

// Low-level OpenAI-compatible chat completion
- (void)sendMessages:(NSArray<NSDictionary<NSString *, NSString *> *> *)messages
          completion:(WGPAICompletion)completion;

// Quick connectivity test
- (void)testConnectionWithCompletion:(WGPAICompletion)completion;

// User-facing actions (present Liquid Glass sheet with Copy / Fill Input / Follow-up)
- (void)presentChatActionSheetForChatVC:(nullable UIViewController *)chatVC;
- (void)summarizeCurrentChat:(UIViewController *)chatVC messageLimit:(NSInteger)limit;
- (void)polishOrTranslateDraftInChatVC:(nullable UIViewController *)chatVC mode:(NSString *)modeInstruction title:(NSString *)title;
- (void)suggestReplyForChatVC:(UIViewController *)chatVC tone:(NSString *)tone;
- (void)analyzeClipboardWithInstruction:(NSString *)instruction title:(NSString *)title;

@end

NS_ASSUME_NONNULL_END
