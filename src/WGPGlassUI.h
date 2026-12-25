#pragma once

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Exact WCGlass 5.0.0 Liquid Glass UI Kit:
// - Floating top triple-capsule bar: circular back/close + centered title pill + circular/pill right action
// - Grouped inset frosted cards with 22pt corners, 34pt minimalist SF Symbol badge, bold title + "/" subtitle
// - Floating bottom Liquid Glass search pill with live filtering

@interface WGPGlassNavBar : UIView
@property (nonatomic, strong, readonly) UIButton *leftButton;
@property (nonatomic, strong, readonly) UILabel *titleLabel;
@property (nonatomic, strong, readonly) UIButton *rightButton;
@property (nonatomic, strong, readonly) UIVisualEffectView *rightCapsule;

- (instancetype)initWithTitle:(NSString *)title
                      isModal:(BOOL)isModal
                   rightTitle:(nullable NSString *)rightTitle;
- (void)setRightTitle:(nullable NSString *)rightTitle;
@end

@interface WGPGlassSearchBar : UIView <UITextFieldDelegate>
@property (nonatomic, strong, readonly) UITextField *textField;
@property (nonatomic, copy, nullable) void (^onQueryChanged)(NSString *query);

- (instancetype)initWithPlaceholder:(NSString *)placeholder;
@end

@interface WGPGlassRowItem : NSObject
@property (nonatomic, copy) NSString *iconName;       // SF Symbol name
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy, nullable) NSString *subtitle;
@property (nonatomic, copy, nullable) NSString *detailText;
@property (nonatomic, copy, nullable) NSString *searchKeywords;
@property (nonatomic, strong, nullable) UIColor *titleColor;
@property (nonatomic, strong, nullable) UIColor *iconTintColor;
@property (nonatomic, assign) BOOL isSwitch;
@property (nonatomic, assign) BOOL switchOn;
@property (nonatomic, assign) BOOL showChevron;
@property (nonatomic, copy, nullable) void (^onTap)(void);
@property (nonatomic, copy, nullable) void (^onSwitchChanged)(BOOL isOn);

+ (instancetype)navItemWithIcon:(NSString *)icon
                          title:(NSString *)title
                       subtitle:(nullable NSString *)subtitle
                         detail:(nullable NSString *)detail
                       keywords:(nullable NSString *)keywords
                          onTap:(void (^)(void))onTap;

+ (instancetype)switchItemWithIcon:(NSString *)icon
                             title:(NSString *)title
                          subtitle:(nullable NSString *)subtitle
                              isOn:(BOOL)isOn
                          keywords:(nullable NSString *)keywords
                          onChange:(void (^)(BOOL isOn))onChange;
@end

@interface WGPGlassCardGroup : UIView
- (instancetype)initWithTitle:(nullable NSString *)sectionTitle
                       footer:(nullable NSString *)footerText
                        items:(NSArray<WGPGlassRowItem *> *)items;
@end

@interface WGPGlassPageViewController : UIViewController
@property (nonatomic, strong, readonly) WGPGlassNavBar *glassNavBar;
@property (nonatomic, strong, readonly) UIScrollView *scrollView;
@property (nonatomic, strong, readonly) UIStackView *contentStack;
@property (nonatomic, strong, readonly, nullable) WGPGlassSearchBar *bottomSearchBar;
@property (nonatomic, strong, readonly) NSLayoutConstraint *searchBarBottomConstraint;

- (instancetype)initWithPageTitle:(NSString *)title
                       rightTitle:(nullable NSString *)rightTitle
                   showSearchBar:(BOOL)showSearch;

- (void)onNavLeftTapped;
- (void)onNavRightTapped;
- (void)onSearchQueryChanged:(NSString *)query;
- (void)clearContentStack;
- (void)addCardGroup:(WGPGlassCardGroup *)group;
- (void)addCustomCardView:(UIView *)view;
- (void)presentAlertWithTitle:(NSString *)title message:(NSString *)message;
- (void)presentControllerSafely:(UIViewController *)vc;
@end

NS_ASSUME_NONNULL_END
