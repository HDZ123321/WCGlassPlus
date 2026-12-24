#pragma once

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Registered as a standalone ViewController so both WCPluginsMgr (push) and global gesture (present) work seamlessly.
@interface WGPControlCenterViewController : UITableViewController <UIDocumentPickerDelegate>

+ (void)presentControlCenter;

@end

NS_ASSUME_NONNULL_END
