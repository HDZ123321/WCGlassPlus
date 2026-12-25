#pragma once

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, WGPBubbleRoleMode) {
    WGPBubbleRoleModeJellyDot = 0, // Built-in 25-color vector Liquid Glass
    WGPBubbleRoleModeCustom   = 1, // User-imported PNG/JPG from Photos or Files
    WGPBubbleRoleModeNative   = 2, // Keep WeChat native bubble
};

typedef NS_ENUM(NSInteger, WGPBubbleCustomFitMode) {
    WGPBubbleCustomFitModeNinePatch  = 0, // Smart 9-patch stretch
    WGPBubbleCustomFitModeAspectFill = 1, // Rounded aspect-fill crop
};

typedef NS_ENUM(NSInteger, WGPBubbleTextColorMode) {
    WGPBubbleTextColorModeWeChatDefault = 0,
    WGPBubbleTextColorModeAutoContrast  = 1,
    WGPBubbleTextColorModeForceDark     = 2,
    WGPBubbleTextColorModeForceLight    = 3,
};

typedef struct {
    NSInteger index;
    const char *name;
    uint32_t topRGB;
    uint32_t midRGB;
    uint32_t botRGB;
} WGPJellyDotColorSpec;

@interface WGPBubbleEngine : NSObject

+ (instancetype)shared;

// Install pure ObjC Runtime hooks on WeChat chat message cells (idempotent, zero Substrate)
- (void)installHooks;

// Palette access (25 JellyDot colors)
+ (NSInteger)paletteCount;
+ (WGPJellyDotColorSpec)colorSpecAtIndex:(NSInteger)index;
+ (NSString *)colorNameAtIndex:(NSInteger)index;
+ (BOOL)isPastelColorAtIndex:(NSInteger)index;

// Vector & Custom bubble rendering (always exact target size -> zero highlight distortion)
- (UIImage *)renderBubbleForSize:(CGSize)size
                        isSender:(BOOL)isSender
                          isDark:(BOOL)isDark
                   isHighlighted:(BOOL)isHighlighted;

- (UIImage *)renderJellyDotPreviewWithColorIndex:(NSInteger)colorIndex
                                            size:(CGSize)size
                                          isDark:(BOOL)isDark;

// Local custom PNG import / management (stored in Documents/WCGlassPlus_Bubbles/)
- (NSString *)bubblesDirectory;
- (BOOL)hasCustomImageForSender:(BOOL)isSender;
- (nullable UIImage *)customImageForSender:(BOOL)isSender;
- (BOOL)saveCustomImage:(UIImage *)image forSender:(BOOL)isSender error:(NSError * _Nullable * _Nullable)error;
- (BOOL)importCustomImageFromURL:(NSURL *)fileURL forSender:(BOOL)isSender error:(NSError * _Nullable * _Nullable)error;
- (void)removeCustomImageForSender:(BOOL)isSender;

// Cache & live refresh (no WeChat restart required)
- (void)invalidateCachesAndBumpGeneration;
- (void)refreshVisibleChatBubbles;

// Conflict detection with WCGlass built-in bubble store
+ (BOOL)isWCGlassNativeBubbleEnabled;
+ (void)disableWCGlassNativeBubble;

// Summary text for Control Center cell
- (NSString *)briefStatusSummary;

// Per-chat theme overrides (v2.0.0)
- (void)setActiveChatID:(nullable NSString *)chatID;
- (nullable NSString *)activeChatID;
- (nullable NSDictionary<NSString *, id> *)themeOverrideForChatID:(nullable NSString *)chatID;
- (void)setThemeOverride:(NSDictionary<NSString *, id> *)overrideDict forChatID:(NSString *)chatID;
- (void)removeThemeOverrideForChatID:(NSString *)chatID;
- (NSDictionary<NSString *, NSDictionary<NSString *, id> *> *)allPerChatThemes;
- (UIColor *)currentPrimaryAccentColor;

@end

NS_ASSUME_NONNULL_END
