#pragma once

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface WGPChatMessageItem : NSObject
@property (nonatomic, copy) NSString *senderName;
@property (nonatomic, copy) NSString *content;
@property (nonatomic, assign) NSTimeInterval timestamp;
@property (nonatomic, assign) BOOL isFromSelf;
@end

@interface WGPWeChatBridge : NSObject

// Active chat VC detection
+ (nullable UIViewController *)currentChatViewController;
+ (BOOL)isChatViewController:(nullable UIViewController *)vc;

// Contact & chat identity
+ (nullable NSString *)chatIDForViewController:(UIViewController *)chatVC;
+ (NSString *)chatTitleForViewController:(UIViewController *)chatVC;
+ (NSString *)displayNameForWeChatUserName:(NSString *)usrName;

// Defensive multi-layer message extraction (MessageMgr -> NodeData -> View Hierarchy fallback)
+ (NSArray<WGPChatMessageItem *> *)recentMessagesInChatVC:(UIViewController *)chatVC limit:(NSInteger)limit;
+ (NSString *)formattedTranscriptForChatVC:(UIViewController *)chatVC limit:(NSInteger)limit;

// Input box access
+ (nullable UITextView *)activeChatInputTextViewInVC:(nullable UIViewController *)chatVC;
+ (nullable NSString *)currentInputDraftInVC:(nullable UIViewController *)chatVC;
+ (BOOL)fillInputDraft:(NSString *)text inChatVC:(nullable UIViewController *)chatVC;

// WCPluginsMgr optional integration
+ (BOOL)tryRegisterWithWCPluginsMgrTitle:(NSString *)title version:(NSString *)version controllerClassName:(NSString *)clsName;

// Trigger WCGlass atomic mirror refresh if loaded
+ (void)notifyWCGlassRefreshMirrors;

@end

NS_ASSUME_NONNULL_END
