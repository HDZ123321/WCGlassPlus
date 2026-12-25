#pragma once

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^WGPAICompletion)(NSString * _Nullable reply, NSError * _Nullable error);
typedef void (^WGPAIStreamDeltaHandler)(NSString *deltaText, BOOL isReasoning);
typedef void (^WGPModelFetchCompletion)(NSArray<NSString *> * _Nullable models, NSError * _Nullable error);

@interface WGPAICopilot : NSObject

+ (instancetype)shared;

// OpenAI-compatible non-streaming & SSE streaming completion (supports multimodal content arrays)
- (void)sendMessages:(NSArray<NSDictionary<NSString *, id> *> *)messages
          completion:(WGPAICompletion)completion;

- (nullable NSURLSessionDataTask *)streamMessages:(NSArray<NSDictionary<NSString *, id> *> *)messages
                                          onDelta:(WGPAIStreamDeltaHandler)onDelta
                                       completion:(WGPAICompletion)completion;

// One-tap fetch available models from /models (OpenAI / DeepSeek / Gemini / SiliconFlow / OpenRouter / Ollama /api/tags)
- (void)fetchAvailableModelsWithCompletion:(WGPModelFetchCompletion)completion;
- (NSArray<NSString *> *)cachedModelList;
- (void)presentModelPickerFromViewController:(UIViewController *)hostVC
                                  onSelected:(nullable void (^)(NSString *modelID))onSelected;

// Personas management
- (NSArray<NSDictionary<NSString *, NSString *> *> *)allPersonas;
- (void)addCustomPersonaName:(NSString *)name prompt:(NSString *)prompt;
- (void)removeCustomPersonaAtCustomIndex:(NSInteger)customIdx;

// Connectivity test
- (void)testConnectionWithCompletion:(WGPAICompletion)completion;

// User-facing actions
- (void)presentChatActionSheetForChatVC:(nullable UIViewController *)chatVC;
- (void)summarizeCurrentChat:(UIViewController *)chatVC messageLimit:(NSInteger)limit;
- (void)polishOrTranslateDraftInChatVC:(nullable UIViewController *)chatVC mode:(NSString *)modeInstruction title:(NSString *)title;
- (void)suggestReplyForChatVC:(UIViewController *)chatVC tone:(NSString *)tone;
- (void)suggestThreeCandidatesForChatVC:(UIViewController *)chatVC personaName:(NSString *)personaName personaPrompt:(NSString *)personaPrompt;
- (void)analyzeClipboardWithInstruction:(NSString *)instruction title:(NSString *)title;
- (void)presentVisionAnalysisMenuForChatVC:(nullable UIViewController *)chatVC;

@end

NS_ASSUME_NONNULL_END
