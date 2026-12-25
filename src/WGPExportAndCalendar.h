#pragma once

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Chat Export (Liquid Glass Long Card PNG / Markdown / TXT) & AI Schedule/Todo Extractor -> System Calendar / .ics

@interface WGPExportAndCalendar : NSObject

+ (instancetype)shared;

// 1. Export current chat as Markdown, TXT, or Liquid Glass Long Card PNG
- (void)presentExportMenuForChatVC:(nullable UIViewController *)chatVC;

// 2. AI extract todos & calendar events -> EventKit (if Info.plist declares permission) or zero-crash .ics import
- (void)extractTodosAndScheduleFromChatVC:(nullable UIViewController *)chatVC;

// 3. Persistent local todo cards
- (NSArray<NSDictionary<NSString *, id> *> *)savedTodos;
- (void)addLocalTodoTitle:(NSString *)title due:(nullable NSString *)due note:(nullable NSString *)note;
- (void)toggleTodoDoneAtIndex:(NSUInteger)idx;
- (void)deleteTodoAtIndex:(NSUInteger)idx;
- (void)exportEventToCalendarOrICSWithTitle:(NSString *)title
                                  startDate:(NSDate *)startDate
                                   location:(nullable NSString *)location
                                      notes:(nullable NSString *)notes;

@end

NS_ASSUME_NONNULL_END
