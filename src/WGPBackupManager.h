#pragma once

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^WGPBackupCompletion)(BOOL success, NSString *message);

@interface WGPBackupManager : NSObject

+ (instancetype)shared;

// Extract & apply WCGlass + WCGlassPlus settings dictionary (JSON-safe)
- (NSDictionary<NSString *, id> *)captureCurrentWCGlassSnapshot;
- (NSInteger)applyWCGlassSnapshot:(NSDictionary<NSString *, id> *)snapshot;

// Named Scene Presets
- (NSArray<NSString *> *)savedPresetNames;
- (BOOL)saveCurrentAsPresetNamed:(NSString *)name;
- (BOOL)applyPresetNamed:(NSString *)name;
- (BOOL)deletePresetNamed:(NSString *)name;

// Auto Day / Night preset switching
- (void)handleInterfaceStyleChange:(UIUserInterfaceStyle)style;

// One-tap Stealth / Clean Mode (anti-awkward mode)
- (BOOL)isStealthModeActive;
- (void)toggleStealthMode;

// Safe Mode partial recovery (disable heavy visual styles while keeping backup)
- (void)applySafeModeFallback;

// Local .wgpbackup Export & Import
- (nullable NSURL *)exportBackupFileToTemp;
- (BOOL)importBackupFromURL:(NSURL *)fileURL error:(NSError * _Nullable * _Nullable)error;

// WebDAV Sync (PUT / GET JSON backup)
- (void)uploadBackupToWebDAVWithCompletion:(WGPBackupCompletion)completion;
- (void)restoreBackupFromWebDAVWithCompletion:(WGPBackupCompletion)completion;

@end

NS_ASSUME_NONNULL_END
