#pragma once

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Native GPU-composited Liquid Mesh Aurora Backdrop + Custom Wallpaper Blur/Dim Engine
// Automatically freezes animation under Low Power Mode or Serious/Critical thermal states.

@interface WGPBackdropEngine : NSObject

+ (instancetype)shared;

+ (NSArray<NSString *> *)presetNames;
+ (UIView *)createAuroraPreviewViewWithPresetIndex:(NSInteger)presetIdx
                                            isDark:(BOOL)isDark
                                           animate:(BOOL)animate
                                              blur:(CGFloat)blurAlpha
                                               dim:(CGFloat)dimAlpha;

- (void)attachToChatViewController:(nullable UIViewController *)chatVC;
- (void)detachFromChatViewController:(nullable UIViewController *)chatVC;
- (void)refreshActiveBackdrop;
- (void)updateThermalOrPowerState;

// Custom wallpaper storage (Documents/WCGlassPlus_Backdrop/wallpaper.jpg)
- (BOOL)hasCustomWallpaper;
- (nullable UIImage *)customWallpaperImage;
- (BOOL)saveCustomWallpaper:(UIImage *)image error:(NSError * _Nullable * _Nullable)error;
- (BOOL)importCustomWallpaperFromURL:(NSURL *)fileURL error:(NSError * _Nullable * _Nullable)error;
- (void)removeCustomWallpaper;

- (NSString *)briefStatusSummary;

@end

NS_ASSUME_NONNULL_END
