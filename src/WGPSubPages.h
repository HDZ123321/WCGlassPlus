#pragma once

#import "WGPGlassUI.h"
#import <PhotosUI/PhotosUI.h>

NS_ASSUME_NONNULL_BEGIN

// 1. Aurora Dynamic Backdrop & Custom Wallpaper Studio
@interface WGPBackdropStudioViewController : WGPGlassPageViewController <PHPickerViewControllerDelegate, UIDocumentPickerDelegate>
@end

// 2. AI Copilot 2.0 Settings (Provider Templates + One-Tap Fetch Models + Stream + Personas + Vision)
@interface WGPAIPageViewController : WGPGlassPageViewController
@end

// 3. Privacy & Anti-Mis-send Guard (Send Confirm Chats + Face ID Locked Chats + Anonymized Screenshot)
@interface WGPPrivacyPageViewController : WGPGlassPageViewController
@end

// 4. Motion & Haptics Lab (Bubble Pop-In + Taptic Engine + Input Bar Glow)
@interface WGPMotionPageViewController : WGPGlassPageViewController
@end

// 5. Chat Export & AI Todos / Calendar
@interface WGPExportTodoPageViewController : WGPGlassPageViewController
@end

// 6. Theme Presets, Day/Night Auto Switch, Local & WebDAV Backup
@interface WGPBackupPageViewController : WGPGlassPageViewController <UIDocumentPickerDelegate>
@end

// 7. Certificate Countdown, Safe Sandbox Cache Cleaner & Conflict Radar
@interface WGPSystemToolsPageViewController : WGPGlassPageViewController
@end

// 8. General Entry Points & Watchdog Settings
@interface WGPGeneralPageViewController : WGPGlassPageViewController
@end

NS_ASSUME_NONNULL_END
